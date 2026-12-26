pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "fuzzy.js" as Fuzzy

// The installed applications: finds and starts them, and remembers which ones
// get used so those come first.
Singleton {
    id: root

    readonly property var all: DesktopEntries.applications.values.filter(e => !e.noDisplay)

    // How often each app is used, fading over time: { <id>: { count, at } }. And
    // what was chosen for a search: { <search>: <id> }.
    property var uses: ({})
    property var choices: ({})
    readonly property real halfLife: 14 * 24 * 3600 * 1000

    function usage(id) {
        const use = root.uses[id]
        return use ? use.count * Math.pow(0.5, (Date.now() - use.at) / root.halfLife) : 0
    }

    // Best first. Without a search: the most used, then the rest by name.
    function find(search) {
        const query = search.trim().toLowerCase()
        const found = []
        for (const app of root.all) {
            let score = Fuzzy.score(query, {
                name: app.name, genericName: app.genericName, id: app.id, comment: app.comment,
                keywords: app.keywords, categories: app.categories
            })
            if (score <= 0) continue
            const usage = root.usage(app.id)
            // Decides between similar matches, but can't beat a clearly better one.
            if (query) score += 0.15 * usage / (usage + 3) + (root.choices[query] === app.id ? 0.3 : 0)
            else score = usage
            found.push({ app: app, score: score })
        }
        found.sort((a, b) => b.score - a.score || a.app.name.localeCompare(b.app.name))
        return found.map(f => f.app)
    }

    function launch(app, search) {
        app.execute()
        const uses = Object.assign({}, root.uses)
        uses[app.id] = { count: root.usage(app.id) + 1, at: Date.now() }
        root.uses = uses
        const query = search.trim().toLowerCase()
        if (query) {
            const choices = Object.assign({}, root.choices)
            delete choices[query] // so that it moves to the end
            choices[query] = app.id
            for (const old of Object.keys(choices).slice(0, -200)) delete choices[old]
            root.choices = choices
        }
        store.setText(JSON.stringify({ uses: root.uses, choices: root.choices }))
    }

    FileView {
        id: store
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell-apps.json"
        blockLoading: true
        printErrors: false // missing until the first launch
        onLoaded: {
            try {
                const saved = JSON.parse(text())
                root.uses = saved.uses ?? {}
                root.choices = saved.choices ?? {}
            } catch (e) {
                console.warn("Apps: ignoring unreadable usage file:", e)
            }
        }
    }
}
