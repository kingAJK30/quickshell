pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Which windows are visible, and a picture of each. Sway can take these even
// while something covers the windows. They have no display scaling, so they are
// only for small gaps; see ThemeReveal.
Singleton {
    id: root

    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell-snapshot"
    property int count: 0
    // { <output name>: [{ id, app, rect, picture, crop }] }, rect in the output's own
    // coordinates, crop as shares of the picture: some, like Firefox, have a wide and
    // changing empty margin.
    property var windows: ({})

    // Whether the pictures are there.
    property bool ready: false

    // How long the slowest app on an output takes, given milliseconds by app.
    function slowest(output, times) {
        return Math.max(0, ...(root.windows[output] ?? []).map(w => times[w.app.toLowerCase()] ?? 0))
    }

    // Not while switching: browsers then take twice as long to recolor.
    function take() {
        root.ready = false
        root.count++
        tree.pictures = true
        tree.running = true
    }

    // Only which windows there are, without pictures.
    function look() {
        root.ready = false
        tree.pictures = false
        tree.running = true
    }

    function discard() {
        root.ready = false
        root.windows = {}
        Quickshell.execDetached(["rm", "-rf", root.dir])
    }

    function collect(node, output, found) {
        if (node.foreign_toplevel_identifier && node.visible) {
            const inner = node.window_rect
            found.push({
                id: node.foreign_toplevel_identifier,
                app: node.app_id || node.window_properties?.class || "",
                rect: Qt.rect(node.rect.x - output.rect.x + inner.x, node.rect.y - output.rect.y + inner.y,
                    inner.width, inner.height),
                picture: `${root.dir}/${root.count}-${node.foreign_toplevel_identifier}.ppm`
            })
        }
        for (const child of node.nodes) root.collect(child, output, found)
        for (const child of node.floating_nodes) root.collect(child, output, found)
    }

    Process {
        id: tree
        property bool pictures: false
        command: ["swaymsg", "-r", "-t", "get_tree"]
        stdout: StdioCollector {
            onStreamFinished: {
                const windows = {}
                try {
                    for (const output of JSON.parse(text).nodes)
                        root.collect(output, output, windows[output.name] = [])
                } catch (e) {
                    console.warn("Snapshot: could not read sway's tree:", e)
                }
                root.windows = windows
                if (tree.pictures) grab.take()
            }
        }
    }

    Process {
        id: grab
        function take() {
            // Never two of the same window at once: sway can get stuck.
            if (running) return
            const args = []
            for (const name in root.windows)
                for (const w of root.windows[name]) args.push(w.id, w.picture)
            command = ["sh", "-c",
                `mkdir -p "$0"
                while [ $# -gt 0 ]; do
                    (timeout 1 grim -t ppm -T "$1" "$2"
                    size=$(LC_ALL=C sed -n "2{p;q}" "$2")
                    # The first pixel that isn't empty.
                    first=$(cmp -i $((\${#size} + 8)):0 "$2" /dev/zero | sed "s/.*byte \\([0-9]*\\).*/\\1/")
                    echo "$1 $size $first") &
                    shift 2
                done
                wait`,
                root.dir, ...args]
            running = true
        }


        function crop(w, line) {
            const [, width, height, first] = line.map(Number)
            if (!(width > w.rect.width || height > w.rect.height) || !(first > 0)) return Qt.vector4d(0, 0, 1, 1)
            const pixel = Math.floor((first - 1) / 3)
            const x = Math.min(pixel % width, width - w.rect.width)
            const y = Math.min(Math.floor(pixel / width), height - w.rect.height)
            return Qt.vector4d(x / width, y / height, w.rect.width / width, w.rect.height / height)
        }

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = {}
                for (const line of text.trim().split("\n")) lines[line.split(" ")[0]] = line.split(" ")
                for (const name in root.windows)
                    for (const w of root.windows[name]) w.crop = grab.crop(w, lines[w.id] ?? [])
                root.ready = true
            }
        }
    }
}
