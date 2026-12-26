pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "shortcuts.js" as Parser

// Everything that has a hotkey, straight from sway: { id, name, keywords, keys,
// command, program, group, execute }.
Singleton {
    id: root

    property var all: []

    function refresh() { query.running = true }

    Process {
        id: query
        command: ["swaymsg", "-r", "-t", "get_config"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.all = Parser.parse(JSON.parse(text).config).map(s => Object.assign(s, {
                        id: "shortcut:" + s.name, keywords: s.words,
                        execute: () => Quickshell.execDetached(["swaymsg", "--", s.command])
                    }))
                } catch (e) {
                    console.warn("Shortcuts: could not read sway's config:", e)
                }
            }
        }
    }
}
