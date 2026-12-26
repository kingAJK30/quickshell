.pragma library

// Rates how well a search fits an app. Every word of the search has to match
// something; each counts by how good the match is and where it is.

// Words that name a kind of app, and the freedesktop category for it.
const kinds = {
    browser: "webbrowser", internet: "webbrowser", web: "webbrowser",
    terminal: "terminalemulator", console: "terminalemulator", shell: "terminalemulator",
    file: "filemanager", folder: "filemanager", explorer: "filemanager",
    game: "game", editor: "texteditor", note: "texteditor",
    code: "development", programming: "development",
    photo: "graphics", picture: "graphics", image: "graphics", drawing: "graphics",
    music: "audio", sound: "audio", video: "video", movie: "video", film: "video",
    settings: "settings", preferences: "settings", config: "settings", options: "settings",
    mail: "email", chat: "instantmessaging", calculator: "calculator"
}

// "WebBrowser" and "org.foo.Bar-baz" both have words in them.
function words(text) {
    return text.replace(/([a-z])([A-Z])/g, "$1 $2").toLowerCase().split(/[^a-z0-9À-￿]+/).filter(w => w)
}

// Single letters added, missing, wrong or swapped, up to limit.
function typos(a, b, limit) {
    if (Math.abs(a.length - b.length) > limit) return limit + 1
    let before = [], last = Array.from({ length: b.length + 1 }, (_, i) => i)
    for (let i = 1; i <= a.length; i++) {
        const row = [i]
        for (let j = 1; j <= b.length; j++) {
            row[j] = Math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1))
            if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1])
                row[j] = Math.min(row[j], before[j - 2] + 1)
        }
        before = last
        last = row
    }
    return last[b.length]
}

// 0 to 1, for one word of the search in one text.
function rate(word, text) {
    if (!text) return 0
    const lower = text.toLowerCase()
    if (lower === word) return 1
    if (lower.startsWith(word)) return 0.95
    const parts = words(text)
    if (parts.includes(word)) return 0.9
    if (parts.some(p => p.startsWith(word))) return 0.85
    if (word.length > 1 && parts.map(p => p[0]).join("").startsWith(word)) return 0.8
    if (word.length > 1 && lower.includes(word)) return 0.65

    // A slip while typing. Compared to the start of each word, since the rest
    // may not be typed yet.
    const limit = word.length >= 8 ? 2 : word.length >= 4 ? 1 : 0
    if (limit) {
        for (const p of parts) {
            for (const length of [word.length - 1, word.length, word.length + 1]) {
                if (p[0] === word[0] && typos(word, p.slice(0, length), limit) <= limit) return 0.55
            }
        }
    }
    return 0
}

// The letters in order with others in between, "lbwf" in "LibreWolf". Weak, so
// only for names, and only while it stays compact.
function skipping(word, text) {
    const lower = text.toLowerCase()
    if (word.length < 3 || lower[0] !== word[0]) return 0
    let at = 0
    for (const letter of word) {
        at = lower.indexOf(letter, at) + 1
        if (at === 0) return 0
    }
    return at <= word.length * 3 ? 0.3 + 0.2 * word.length / at : 0
}

// app: { name, genericName, keywords, categories, id, comment }. 0 is no match.
function score(query, app) {
    const search = query.toLowerCase().split(/\s+/).filter(w => w)
    if (!search.length) return 1
    let sum = 0
    for (const word of search) {
        const list = texts => texts.reduce((best, t) => Math.max(best, rate(word, t)), 0)
        let best = Math.max(
            rate(word, app.name),
            skipping(word, app.name),
            0.8 * rate(word, app.genericName),
            0.75 * list(app.keywords),
            0.7 * rate(word, app.id),
            0.6 * list(app.categories),
            0.35 * (word.length > 2 ? rate(word, app.comment) : 0))
        const kind = kinds[word] ?? kinds[word.replace(/s$/, "")]
        if (kind && app.categories.some(c => c.toLowerCase() === kind)) best = Math.max(best, 0.88)
        if (best < 0.15) return 0
        sum += best
    }
    // The whole search as one thing beats its words apart.
    return Math.max(sum / search.length, search.length > 1 ? rate(search.join(" "), app.name) : 0)
}
