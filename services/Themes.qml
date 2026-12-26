pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The installed themes and the one way to apply them. Both go through the
// theme-switch command (nix/theme), which owns the catalog and does the
// actual work; Theme.qml notices the result on its own.
Singleton {
    id: root

    // Theme objects in the shape Theme.preview takes. Empty when
    // theme-switch isn't installed.
    property var list: []

    property string pending: ""

    // The bar shows the theme at once; everything else follows as the switch
    // runs. Called faster than that, it skips to the latest theme.
    function apply(theme) {
        Theme.preview = theme
        root.pending = theme.name
        if (!switcher.running) root.applyPending()
    }

    function applyPending() {
        switcher.command = ["theme-switch", root.pending]
        root.pending = ""
        switcher.running = true
    }

    Process {
        command: ["theme-switch", "--json"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.list = JSON.parse(text)
                } catch (e) {
                    console.warn("Themes: theme-switch gave no theme list")
                }
            }
        }
    }

    // Never restarted mid-run: a killed switch could leave apps on a mix of
    // two themes. A newer choice waits in pending instead.
    Process {
        id: switcher
        onExited: exitCode => {
            if (root.pending) {
                Qt.callLater(root.applyPending)
            } else if (exitCode !== 0) {
                console.warn("Themes: theme-switch failed with", exitCode)
                // On success Theme drops the preview once the theme lands.
                Theme.preview = null
            }
        }
    }
}
