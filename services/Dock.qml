pragma Singleton
import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string mode: "idle" // idle | toast | launcher | wallpaper

    // The one registry of which modes exist, whether they pin to the
    // focused screen and suppress toast draining while open (see
    // isActiveFor below), and — via targets — which IPC targets get wired up
    // below. toast is deliberately absent: it's ambient, shows on
    // every screen, and is pushed internally rather than opened over IPC.
    readonly property var modes: ({
        launcher: { pinned: true },
        wallpaper: { pinned: true }
    })
    readonly property var pinnedModes: Object.keys(root.modes).filter(m => root.modes[m].pinned)
    readonly property bool pinned: pinnedModes.includes(mode)

    // Ways into the action menu that start on another tab than its first.
    readonly property var views: ({ ask: "ASK", session: "POWER", control: "TOGGLES", volume: "VOLUME" })
    readonly property var targets: root.pinnedModes.concat(Object.keys(root.views))
    // The tab the menu was opened on, "" for its usual one.
    property string view: ""

    // Name of the sway output that was focused at the moment a pinned mode
    // was requested, so only that monitor's Center expands to show it.
    property string activeScreenName: ""
    property string pendingMode: ""
    property string pendingView: ""

    // Whether a pinned mode should render on the given screen — the one
    // place that combines pinned + activeScreenName, so callers (Center)
    // never have to know those two fields exist, let alone how they combine.
    function isActiveFor(screenName) {
        return root.pinned && root.activeScreenName === screenName
    }

    // The only two toast kinds that exist. Producers (Osd,
    // NotificationWatcher) never set this themselves — pushOsd/
    // pushNotification stamp it here, so there's one place defining what a
    // toast's kind can be instead of each producer and Center.qml agreeing
    // on a string by convention.
    readonly property var toastKinds: ({ osd: "osd", notification: "notification" })

    property var toastQueue: []
    property var currentToast: null

    // screenName: where to open it, the focused screen if left out.
    function openMode(m, screenName) {
        root.pendingMode = root.views[m] ? "launcher" : m
        root.pendingView = root.views[m] ?? ""
        root.closeWanted = false
        if (screenName) root.showPending(screenName)
        else focusQuery.restart()
    }

    function showPending(screenName) {
        root.activeScreenName = screenName
        const open = () => {
            root.view = "" // so that asking for the same one again counts as a change
            root.view = root.pendingView
            root.mode = root.pendingMode
        }
        if (root.pendingMode === "wallpaper" && root.mode === "idle") Themes.prepare(open)
        else open()
    }

    RestartableProcess {
        id: focusQuery
        command: ["swaymsg", "-t", "get_outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                let name = ""
                try {
                    name = JSON.parse(text).find(o => o.focused)?.name ?? ""
                } catch (e) {}
                root.showPending(name)
            }
        }
    }

    function pushNotification(toast) {
        toastQueue = toastQueue.concat([Object.assign({}, toast, { kind: root.toastKinds.notification })])
        drain()
    }

    // Hardware feedback (volume, caps lock) bypasses the queue entirely:
    // it replaces whatever toast is showing right now and restarts the
    // hide timer, so rapid repeats (scrolling volume) update live in place
    // instead of backing up a queue of 3-second toasts.
    function pushOsd(toast) {
        if (root.pinned) return
        showToast(Object.assign({}, toast, { kind: root.toastKinds.osd }))
    }

    function showToast(toast) {
        root.currentToast = toast
        root.mode = "toast"
        toastTimer.restart()
    }

    function drain() {
        if (root.pinned) return
        if (root.currentToast) return
        if (toastQueue.length === 0) {
            root.mode = "idle"
            return
        }
        const next = toastQueue[0]
        toastQueue = toastQueue.slice(1)
        showToast(next)
    }

    property bool closeWanted: false

    function closePinned() {
        if (!root.pinned) return
        root.closeWanted = root.mode === "wallpaper" && !Themes.canClose
        if (root.closeWanted) return
        root.currentToast = null
        root.mode = "idle"
        drain()
    }

    Connections {
        target: Themes
        function onCanCloseChanged() { if (root.closeWanted) root.closePinned() }
    }

    Timer {
        id: toastTimer
        interval: 3000
        onTriggered: {
            // mode flips first, which unmounts Center's Loader-held toast
            // item; only then clear currentToast. NotificationToast/
            // OsdToast's `toast` is a live binding to currentToast, not a
            // one-time snapshot — null it while the item is still mounted
            // and its own property bindings (urgency, appName, ...) read
            // through a null toast for the instant before mode change
            // unmounts it.
            root.mode = "idle"
            root.currentToast = null
            root.drain()
        }
    }

    NotificationWatcher {
        onNotified: toast => root.pushNotification(toast)
    }

    // One IpcHandler per pinned mode or view, generated from the registries
    // above instead of hand-written — the IPC target is always its own name,
    // so adding one means a new entry in `modes` or `views`, not a new
    // IpcHandler block to copy and rename.
    Instantiator {
        model: root.targets
        IpcHandler {
            target: modelData
            function open(): void { root.openMode(modelData) }
            function close(): void { root.closePinned() }
        }
    }
}
