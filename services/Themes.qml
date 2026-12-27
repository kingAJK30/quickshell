pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The installed themes and the one way to apply them. Both go through the
// theme-switch command (nix/theme), which owns the catalog and does the
// actual work; Theme.qml notices the result on its own.
//
// ThemeReveal hides the switch behind a screenshot and uncovers the new theme
// in a wave. A theme already left behind has a screenshot, so going back to it
// starts another wave right away, over the running ones, and the desktop only
// really switches once they are done.
Singleton {
    id: root

    // Theme objects in the shape of Theme.current. Empty when theme-switch
    // isn't installed.
    property var list: []
    // The theme to end up on, null when there is nothing left to do.
    property var target: null

    // What ThemeReveal draws. Pictures are numbered from 1; 0 is the desktop
    // itself.
    readonly property int maxPictures: 4
    readonly property int maxWaves: 8
    property int base: 0
    property var waves: []
    readonly property bool covering: base > 0 || waves.length > 0

    // "" | capture | grab | switch
    property string step: ""
    // The picture one past maxPictures: taken by prepare(), of this theme.
    property string cleanTheme: ""
    // What it takes to rebuild the part behind the picker for the last picture
    // that has the picker in it: { theme, windows }.
    property var rebuilt: null
    property var prepared: null
    // Theme names by picture, the first being picture 1.
    property var pictures: []
    property int capturing: 0
    // The theme of the picture at the bottom, and the desktop's own.
    property var baseTheme: null
    property string real: ""
    property bool barGrabbed: false
    property var switching: null
    property double switchedAt: 0
    // Milliseconds until an app has changed, for those that take longer than
    // most. Bambu Studio reloads its home page, and looks broken until then.
    readonly property var slowApps: ({ librewolf: 300, firefox: 300, bambustudio: 1200 })
    function delay(output) {
        return Math.max(130, Snapshot.slowest(output, root.slowApps))
    }
    // The wave starts everywhere at once, but doesn't wait for the very slow
    // ones: those only hold back their own monitor.
    readonly property int maxDelay: 300
    property var next: null // { theme, picture } of the wave about to start
    property double lastWave: 0
    // Monitors that haven't answered the current capture or grab.
    property int waiting: 0

    // The picker can close at any time, except while it is being photographed.
    readonly property bool canClose: root.step !== "capture"

    signal capture(int picture)
    signal grab()

    // For opening the picker: every later picture has the picker in it, so take
    // one first that shows what is behind it. Calls done when it can open.
    function prepare(done) {
        if (root.step !== "" || root.covering || !Theme.current || root.list.length === 0) {
            done()
            return
        }
        Snapshot.take()
        root.prepared = done
        root.cleanTheme = Theme.current.name
        root.ask("capture")
        root.capture(root.maxPictures + 1)
    }

    // Called faster than waves can start, this skips to the latest theme.
    function apply(theme) {
        settle.stop()
        root.rushed = false
        root.target = theme
        root.advance()
    }

    // Someone scrolls or clicks. What they see is still partly a picture, so end
    // the show and let them have the real thing.
    property bool rushed: false
    function rush() {
        if (root.rushed || !root.covering) return
        root.rushed = true
        for (const w of root.waves) w.rush()
        if (settle.running) root.finish()
    }

    function advance() {
        if (root.step !== "" || !root.target) return
        const running = root.waves.length
        const shown = running ? root.waves[running - 1].theme : root.base > 0 ? root.baseTheme : Theme.current
        if (root.target.name === shown?.name) {
            if (!running) root.finish()
            return
        }
        const wait = root.lastWave + 120 - Date.now()
        if (running && (wait > 0 || running === root.maxWaves)) {
            gap.interval = Math.max(20, wait)
            gap.restart()
            return
        }
        if (!root.covering) {
            root.takePicture()
            return
        }
        const picture = root.target.name === root.real ? 0 : root.pictures.indexOf(root.target.name) + 1
        if (picture > 0 || root.target.name === root.real) {
            root.prepareWave(root.target, picture)
        } else if (!running) {
            root.switchTo(root.target)
        }
        // Otherwise the desktop has to switch, which would show through the
        // waves. The last one calls back when it's done.
    }

    function takePicture() {
        root.real = Theme.current?.name ?? ""
        let index = root.pictures.indexOf(root.real)
        if (index < 0) index = root.pictures.length < root.maxPictures ? root.pictures.length : root.capturing % root.maxPictures
        root.capturing = index + 1
        root.ask("capture")
        root.capture(root.capturing)
    }

    function ask(step) {
        root.step = step
        root.waiting = 0
        patience.start()
    }

    // A monitor is done with the current step.
    function answer() {
        if (root.step !== "capture" && root.step !== "grab") return
        root.waiting--
        if (root.waiting <= 0) root.answered()
    }

    function answered() {
        patience.stop()
        if (root.step === "grab") {
            root.step = ""
            root.barGrabbed = root.barGrabbed || root.barIsReal
            root.startWave(root.next.theme, root.next.picture)
            root.advance()
            return
        }
        if (root.prepared) {
            const done = root.prepared
            root.prepared = null
            done()
            root.step = ""
            root.advance()
            return
        }
        root.step = ""
        const pictures = root.pictures.slice()
        pictures[root.capturing - 1] = root.real
        root.pictures = pictures
        if (root.real !== root.cleanTheme && Snapshot.ready)
            root.rebuilt = { theme: Theme.current, windows: Snapshot.windows }
        root.baseTheme = Theme.current
        root.base = root.capturing
        // The bar waits for the wave too, even once the desktop has switched.
        Theme.preview = root.baseTheme
        root.switchTo(root.target)
    }

    // Only while a picture covers everything.
    function switchTo(theme) {
        settle.stop()
        root.step = "switch"
        root.switching = theme
        root.switchedAt = Date.now()
        // The wave is the transition, so the wallpaper needs none of its own.
        switcher.command = ["env", "THEME_TRANSITION=none", "theme-switch", theme.name]
        switcher.running = true
    }

    // Whether the bar has the same theme as the desktop under it.
    readonly property bool barIsReal: (Theme.preview ?? Theme.current)?.name === root.real

    // The bar is about to take on the next theme, so keep how it looks now: the
    // island until the wave has passed, the rest for where the desktop shows.
    function prepareWave(theme, picture) {
        root.next = { theme: theme, picture: picture }
        root.ask("grab")
        root.grab()
    }

    function startWave(theme, picture) {
        root.lastWave = Date.now()
        Theme.preview = theme
        // Where the desktop itself comes through, it has to be done changing.
        const lags = {}
        for (const s of Quickshell.screens)
            lags[s.name] = picture > 0 ? 0 : Math.max(0, root.switchedAt + root.delay(s.name) - root.lastWave)
        root.waves = [...root.waves, wave.createObject(root, { theme: theme, picture: picture, lags: lags })]
    }

    function waveDone(done) {
        root.base = done.picture
        root.baseTheme = done.theme
        // Older ones may still be held back somewhere, but are behind this one.
        const index = root.waves.indexOf(done)
        const gone = root.waves.slice(0, index + 1)
        root.waves = root.waves.slice(index + 1)
        for (const w of gone) w.destroy()
        root.advance()
    }

    // The right theme covers the screen; make sure it's the real one.
    function finish() {
        if (root.base > 0 && root.real !== root.baseTheme.name) root.switchTo(root.baseTheme)
        else if (root.base > 0) {
            const delays = Quickshell.screens.map(s => root.delay(s.name))
            settle.interval = Math.max(1, root.switchedAt + Math.max(...delays) + (root.rushed ? 0 : 150) - Date.now())
            settle.restart()
        }
        else root.uncover()
    }

    function uncover() {
        root.base = 0
        root.barGrabbed = false
        root.rushed = false
        root.target = null
        Theme.preview = null
        // For the next one, if the picker is still open.
        if (Dock.mode === "wallpaper") Snapshot.take()
    }

    Component {
        id: wave
        QtObject {
            id: self
            required property var theme
            required property int picture
            required property var lags // by output, in milliseconds
            property real elapsed: 0
            readonly property real length: Theme.motionReveal + Math.max(0, ...Object.values(lags))

            function progress(output) {
                return Math.max(0, Math.min(1, (elapsed - (lags[output] ?? 0)) / Theme.motionReveal))
            }

            function rush() {
                self.spread.stop()
                self.spread.from = self.elapsed
                self.spread.duration = Theme.motionMicro
                self.spread.start()
            }
            Component.onCompleted: if (root.rushed) rush()

            // Linear, so that overlapping ones keep their distance.
            property var spread: NumberAnimation {
                target: self
                property: "elapsed"
                from: 0
                to: self.length
                duration: self.length
                running: true
                onFinished: root.waveDone(self)
            }
        }
    }

    Timer {
        id: gap
        onTriggered: root.advance()
    }

    // Browsers take this long to recolor. The wave passes their toolbars early
    // on, and would leave them behind in the old theme.
    Timer {
        id: headStart
        onTriggered: {
            root.step = ""
            root.prepareWave(root.switching, 0)
        }
    }

    // ThemeReveal takes the mouse while a picture is up. Sway only notices that
    // once the pointer moves, so nudge it, by nothing.
    onCoveringChanged: nudge.restart()
    Timer {
        id: nudge
        interval: 30
        onTriggered: Quickshell.execDetached(["swaymsg", "-q", "seat * cursor move 0 0"])
    }

    // Slow apps need a moment to recolor before the picture may go.
    Timer {
        id: settle
        onTriggered: root.uncover()
    }

    // Go on anyway if a monitor doesn't answer.
    Timer {
        id: patience
        interval: 250
        onTriggered: root.answered()
    }

    // A rebuild can change the installed themes. It also rewrites theme.json,
    // just like a switch does, so look again whenever that is loaded.
    Connections {
        target: Theme
        function onCurrentChanged() { lister.running = true }
    }

    Process {
        id: lister
        property string last: ""
        command: ["theme-switch", "--json"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                // A new list would make an open picker lose its place.
                if (text === lister.last) return
                try {
                    root.list = JSON.parse(text)
                    lister.last = text
                } catch (e) {
                    console.warn("Themes: theme-switch gave no theme list")
                }
            }
        }
    }

    Process {
        id: switcher
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.step = ""
                console.warn("Themes: theme-switch failed with", exitCode)
                root.uncover()
                return
            }
            root.real = root.switching.name
            root.barGrabbed = false
            if (root.real !== root.baseTheme.name) {
                const delays = Quickshell.screens.map(s => root.delay(s.name))
                headStart.interval = Math.max(1, root.switchedAt + Math.min(root.maxDelay, Math.max(...delays)) - Date.now())
                headStart.start()
            } else {
                root.step = ""
                root.advance()
            }
        }
    }
}
