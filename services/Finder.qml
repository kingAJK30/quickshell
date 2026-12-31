pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "fuzzy.js" as Fuzzy

// Finds what the action menu lists: applications, Actions and open windows.
// Runs them, and remembers what gets used so that comes first.
Singleton {
    id: root

    readonly property var tabs: ["APPS", "ACTIONS", "WINDOWS", "ALL", "VOLUME"]
    // Second entries for an app that is listed already.
    readonly property var extras: ["footclient", "foot-server", "blueman-adapters"]
    readonly property var apps: DesktopEntries.applications.values.filter(e => !e.noDisplay && !root.extras.includes(e.id))
        .sort((a, b) => a.name.localeCompare(b.name))

    // How often each thing is used, fading over time: { <id>: { count, at } }.
    // And what was chosen for a search: { <search>: <id> }.
    property var uses: ({})
    property var choices: ({})
    readonly property real halfLife: 14 * 24 * 3600 * 1000

    function usage(id) {
        const use = root.uses[id]
        return use ? use.count * Math.pow(0.5, (Date.now() - use.at) / root.halfLife) : 0
    }

    // tab: one of tabs, or a tab of Dock.views. Searching from APPS finds
    // everything, so there is no need to change tabs first.
    function items(tab, searching) {
        switch (tab) {
        case "APPS": return searching ? root.items("ALL", true) : root.apps
        case "ACTIONS": return Actions.all.concat(Actions.keyGroups, searching ? [] : Actions.ways)
        case "WINDOWS": return Actions.windows
        case "VOLUME": return Actions.volumes
        case "ALL": return root.apps.concat(Actions.all, Actions.windows, searching ? Actions.keyGroups : [])
        default: return Actions.own.filter(action => action.tab === tab)
        }
    }

    // Best first. Without a search, the most used come first in APPS and ALL,
    // followed by the rest by name; other tabs keep the order they are listed.
    function find(search, tab) {
        const text = search.trim()
        if (tab === "ASK") return text ? Actions.elsewhere(text) : []
        const query = text.toLowerCase().replace(/\?+$/, "")
        const byUse = tab === "ALL" || tab === "APPS"
        const found = []
        let best = 0
        root.items(tab, query !== "").forEach((item, index) => {
            const usage = root.usage(item.id)
            if (!query) {
                found.push({ item: item, score: byUse ? usage : -index })
                return
            }
            const score = Fuzzy.score(query, {
                name: item.name, genericName: item.genericName ?? "", id: item.execString ? item.id : "",
                comment: item.comment ?? "", keywords: item.keywords, categories: item.categories ?? []
            })
            if (score <= 0) return
            best = Math.max(best, score)
            // These decide between similar matches, but can't beat a clearly better one.
            found.push({
                item: item,
                score: score + 0.15 * usage / (usage + 3) + (root.choices[query] === item.id ? 0.3 : 0)
                    + (tab === "APPS" && item.execString ? 0.04 : 0)
            })
        })
        // Equal matches stay in the order they are listed.
        found.sort((a, b) => b.score - a.score || (query ? 0 : a.item.name.localeCompare(b.item.name)))
        const result = found.map(f => f.item)
        if (byUse && query) {
            const answer = Actions.answer(text)
            const asks = text.endsWith("?") || /^(who|what|when|where|why|how|which|is|are|can|does|do)\s+\S+\s+\S/i.test(text)
            if (answer) result.unshift(answer)
            else if (asks || query.length > 2 && best < 0.6) result.push(...Actions.elsewhere(text))
        }
        return result
    }

    function keysFor(item) {
        const id = item.id.toLowerCase()
        return item.keys ?? Shortcuts.all.find(s => s.name === item.name || s.program && s.program.toLowerCase() === id)?.keys ?? ""
    }

    function run(item, search) {
        root.remember(item, search.trim().toLowerCase())
        // One of the island's own modes, or a hotkey for one.
        const mode = item.mode ?? item.command?.match(/ipc call (\S+) open/)?.[1]
        if (Dock.targets.includes(mode)) {
            Dock.openMode(mode)
            return
        }
        if (!item.state) Dock.closePinned()
        if (item.delay) {
            later.item = item
            later.interval = item.delay
            later.restart()
        } else {
            item.execute()
        }
    }

    Timer {
        id: later
        property var item: null
        onTriggered: item.execute()
    }

    function remember(item, query) {
        if (["window", "answer", "web", "stream"].includes(item.id) || Actions.ways.includes(item)) return
        const uses = Object.assign({}, root.uses)
        uses[item.id] = { count: root.usage(item.id) + 1, at: Date.now() }
        root.uses = uses
        if (query) {
            const choices = Object.assign({}, root.choices)
            delete choices[query] // so that it moves to the end
            choices[query] = item.id
            for (const old of Object.keys(choices).slice(0, -200)) delete choices[old]
            root.choices = choices
        }
        store.setText(JSON.stringify({ uses: root.uses, choices: root.choices }))
    }

    FileView {
        id: store
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell-apps.json"
        blockLoading: true
        printErrors: false // missing until the first use
        onLoaded: {
            try {
                const saved = JSON.parse(text())
                root.uses = saved.uses ?? {}
                root.choices = saved.choices ?? {}
            } catch (e) {
                console.warn("Finder: ignoring unreadable usage file:", e)
            }
        }
    }
}
