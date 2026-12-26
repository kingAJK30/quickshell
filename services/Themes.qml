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
    // Theme names by picture, the first being picture 1.
    property var pictures: []
    property int capturing: 0
    // The theme of the picture at the bottom, and the desktop's own.
    property var baseTheme: null
    property string real: ""
    property bool barGrabbed: false
    property var switching: null
    property double lastWave: 0
    // Monitors that haven't answered the current capture or grab.
    property int waiting: 0

    signal capture(int picture)
    signal grab()

    // Called faster than waves can start, this skips to the latest theme.
    function apply(theme) {
        settle.stop()
        root.target = theme
        root.advance()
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
        if (picture > 0 && !root.barGrabbed) {
            // The bar is about to move on, but the desktop's own still shows.
            root.ask("grab")
            root.grab()
        } else if (picture > 0 || root.target.name === root.real) {
            root.startWave(root.target, picture)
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
        const step = root.step
        root.step = ""
        if (step === "grab") {
            root.barGrabbed = true
            root.advance()
            return
        }
        const pictures = root.pictures.slice()
        pictures[root.capturing - 1] = root.real
        root.pictures = pictures
        root.baseTheme = Theme.current
        root.base = root.capturing
        root.switchTo(root.target)
    }

    // Only while a picture covers everything.
    function switchTo(theme) {
        settle.stop()
        root.step = "switch"
        root.switching = theme
        // The wave is the transition, so the wallpaper needs none of its own.
        switcher.command = ["env", "THEME_TRANSITION=none", "theme-switch", theme.name]
        switcher.running = true
    }

    function startWave(theme, picture) {
        root.lastWave = Date.now()
        Theme.preview = theme
        root.waves = [...root.waves, wave.createObject(root, { theme: theme, picture: picture })]
    }

    function waveDone(done) {
        root.base = done.picture
        root.baseTheme = done.theme
        root.waves = root.waves.filter(w => w !== done)
        done.destroy()
        root.advance()
    }

    // The right theme covers the screen; make sure it's the real one.
    function finish() {
        if (root.base > 0 && root.real !== root.baseTheme.name) root.switchTo(root.baseTheme)
        else if (root.base > 0) settle.start()
        else root.uncover()
    }

    function uncover() {
        root.base = 0
        root.barGrabbed = false
        root.target = null
        Theme.preview = null
    }

    Component {
        id: wave
        QtObject {
            id: self
            required property var theme
            required property int picture
            property real progress: 0
            // Linear, so that overlapping ones keep their distance.
            property var spread: NumberAnimation {
                target: self
                property: "progress"
                from: 0
                to: 1
                duration: Theme.motionReveal
                running: true
                onFinished: root.waveDone(self)
            }
        }
    }

    Timer {
        id: gap
        onTriggered: root.advance()
    }

    // Slow apps need a moment to recolor before the picture may go.
    Timer {
        id: settle
        interval: 200
        onTriggered: root.uncover()
    }

    // Go on anyway if a monitor doesn't answer.
    Timer {
        id: patience
        interval: 250
        onTriggered: root.answered()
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

    Process {
        id: switcher
        onExited: exitCode => {
            root.step = ""
            if (exitCode !== 0) {
                console.warn("Themes: theme-switch failed with", exitCode)
                root.uncover()
                return
            }
            root.real = root.switching.name
            root.barGrabbed = false
            if (root.real !== root.baseTheme.name) root.startWave(root.switching, 0)
            root.advance()
        }
    }
}
