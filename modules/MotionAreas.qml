import QtQuick

// Finds the whole of a video from the parts of it that happen to move: from
// there outward, until all along a side is one plain color, like the margin of
// a page. Reads the map motionfill.frag draws. The Canvas is only for getting at
// its pixels.
Canvas {
    id: root

    required property Item map
    // What a video can't reach out of: rects in map units.
    property var windows: []
    // The videos, as rects in map units.
    property var areas: []

    property var grabbed: null
    property bool busy: false

    function find() {
        if (root.busy) return
        root.busy = root.map.grabToImage(result => {
            root.grabbed = result // keeps the url alive
            root.loadImage(result.url)
            root.requestPaint() // it loads at once, without a signal
        })
    }

    onPaint: {
        if (!root.grabbed || !root.isImageLoaded(root.grabbed.url)) return
        const context = getContext("2d")
        context.drawImage(root.grabbed.url, 0, 0, width, height)
        const pixels = context.getImageData(0, 0, width, height)
        root.unloadImage(root.grabbed.url)
        root.grabbed = null
        root.busy = false
        root.areas = root.search(pixels.data, pixels.width, pixels.height)
    }

    function search(data, w, h) {
        const moves = (x, y) => data[(y * w + x) * 4 + 1] > 127
        const shade = (x, y) => data[(y * w + x) * 4 + 2]
        const seen = new Uint8Array(w * h)
        const found = []

        for (let start = 0; start < w * h; start++) {
            if (seen[start] || !moves(start % w, Math.floor(start / w))) continue
            // One group of moving blocks, with small gaps.
            let left = w, right = 0, top = h, bottom = 0, count = 0
            const queue = [start]
            seen[start] = 1
            while (queue.length) {
                const at = queue.pop()
                const x = at % w, y = Math.floor(at / w)
                count++
                left = Math.min(left, x); right = Math.max(right, x)
                top = Math.min(top, y); bottom = Math.max(bottom, y)
                for (let ny = Math.max(0, y - 3); ny <= Math.min(h - 1, y + 3); ny++)
                    for (let nx = Math.max(0, x - 3); nx <= Math.min(w - 1, x + 3); nx++)
                        if (!seen[ny * w + nx] && moves(nx, ny)) {
                            seen[ny * w + nx] = 1
                            queue.push(ny * w + nx)
                        }
            }
            // A cursor or a spinner stays by itself.
            if (count < 16 || right - left < 5 || bottom - top < 5) continue

            const middleX = (left + right) / 2, middleY = (top + bottom) / 2
            const inside = root.windows.find(r => middleX >= r.x && middleX < r.x + r.width
                && middleY >= r.y && middleY < r.y + r.height)
            if (!inside) continue // the bar, say
            const minX = Math.max(0, Math.floor(inside.x)), maxX = Math.min(w, Math.ceil(inside.x + inside.width)) - 1
            const minY = Math.max(0, Math.floor(inside.y)), maxY = Math.min(h, Math.ceil(inside.y + inside.height)) - 1
            // Whether a line of blocks is mostly one plain color.
            const margin = shades => {
                const counts = {}
                let most = 0
                for (const s of shades) if (s > 12) most = Math.max(most, counts[s] = (counts[s] ?? 0) + 1)
                return most >= shades.length * 0.6
            }
            const openX = x => !margin(Array.from({ length: bottom - top + 1 }, (_, i) => shade(x, top + i)))
            const openY = y => !margin(Array.from({ length: right - left + 1 }, (_, i) => shade(left + i, y)))
            for (let grew = true; grew;) {
                grew = false
                if (left > minX && openX(left - 1)) { left--; grew = true }
                if (right < maxX && openX(right + 1)) { right++; grew = true }
                if (top > minY && openY(top - 1)) { top--; grew = true }
                if (bottom < maxY && openY(bottom + 1)) { bottom++; grew = true }
            }
            found.push(Qt.rect(left, top, right - left + 1, bottom - top + 1))
        }
        return found
    }
}
