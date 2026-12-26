pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // A theme as theme-switch writes it (see nix/theme): { name, scheme,
    // variant, wallpaper, colors: { base00..base17 } }.
    //
    // Set preview to one of those to try its colors in the bar without
    // switching; null reverts. It clears itself once a switch to it lands, so
    // applying a theme never flashes the old one in between.
    property var preview: null
    property var current: null

    // Which base24 slot plays which role. Until theme-switch has run once
    // there is no current theme, and the Nix-provided colors in
    // ../theme.json stand in.
    readonly property var roles: {
        const theme = root.preview ?? root.current
        if (!theme) return adapter.colors
        const c = theme.colors
        return {
            bg: c.base00,
            surface: c.base01,
            dim: c.base04,
            fg: c.base05,
            border: c.base05,
            accent: c.base0D,
            red: c.base08,
            // Bright yellow: some light schemes put a green in base0A.
            yellow: c.base13,
            green: c.base0B
        }
    }

    // Not readonly only because Behavior can't animate a readonly property;
    // nothing outside this file should assign them.
    property color bg: roles.bg
    property color surface: roles.surface
    property color dim: roles.dim
    property color fg: roles.fg
    property color border: roles.border
    property color accent: roles.accent
    property color red: roles.red
    property color yellow: roles.yellow
    property color green: roles.green

    // The whole bar fades as one because the fade lives here, not in each
    // component. Off until startup is done, so the bar doesn't fade in from
    // the placeholder colors.
    property bool fade: false
    Component.onCompleted: fade = true

    component Fade: ColorAnimation { duration: root.motionTheme; easing.type: Easing.OutCubic }
    Behavior on bg { enabled: root.fade; Fade {} }
    Behavior on surface { enabled: root.fade; Fade {} }
    Behavior on dim { enabled: root.fade; Fade {} }
    Behavior on fg { enabled: root.fade; Fade {} }
    Behavior on border { enabled: root.fade; Fade {} }
    Behavior on accent { enabled: root.fade; Fade {} }
    Behavior on red { enabled: root.fade; Fade {} }
    Behavior on yellow { enabled: root.fade; Fade {} }
    Behavior on green { enabled: root.fade; Fade {} }

    readonly property string font: adapter.fonts.mono
    readonly property int fontSize: adapter.fonts.size
    readonly property int rowHeight: 32
    readonly property string wallpaper: root.current?.wallpaper ?? adapter.wallpaper

    // Shared motion profile: one mechanical "robot" language for every
    // animation in the bar. micro = color/toggle snaps, macro = size/position
    // moves. Sharp, no overshoot everywhere — anything here can fire
    // repeatedly in quick succession (bars, typing, streaming text), and
    // overshoot compounding across rapid changes reads as shaking.
    readonly property int motionMicro: 140
    readonly property int motionMacro: 220
    // Theme changes are the exception: slow enough to read as a fade next to
    // the wallpaper transition.
    readonly property int motionTheme: 400
    readonly property int snapEasing: Easing.OutExpo

    // ASCII density ramp shared by every text-based visual accent (cava
    // equalizer, AskOllama's thinking indicator) so they read as one
    // consistent typographic language and can be retuned in one place.
    readonly property string asciiRamp: " .:-=+*#%@"
    function rampChar(fraction) {
        const idx = Math.min(asciiRamp.length - 1, Math.max(0, Math.floor(fraction * (asciiRamp.length - 1))))
        return asciiRamp[idx]
    }

    // Written by theme-switch; missing until its first run.
    FileView {
        id: state
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/theme/theme.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.current = JSON.parse(text())
                // While browsing, an earlier switch can land after the preview
                // has already moved on.
                if (root.preview?.name === root.current.name) root.preview = null
            } catch (e) {
                console.warn("Theme: ignoring unreadable theme.json:", e)
            }
        }
    }

    // A file that doesn't exist yet can't be watched, so look for the first
    // one by hand. Never runs again once there is a theme.
    Timer {
        interval: 1000
        repeat: true
        running: !root.current
        onTriggered: state.reload()
    }

    // Fonts, plus fallback colors and wallpaper, from the Nix config.
    FileView {
        path: Qt.resolvedUrl("../theme.json")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property string wallpaper: ""
            property JsonObject colors: JsonObject {
                property string bg: "#ff00ff"
                property string surface: "#ff00ff"
                property string dim: "#ff00ff"
                property string fg: "#ff00ff"
                property string border: "#ff00ff"
                property string accent: "#ff00ff"
                property string red: "#ff00ff"
                property string yellow: "#ff00ff"
                property string green: "#ff00ff"
            }
            property JsonObject fonts: JsonObject {
                property string mono: "monospace"
                property int size: 12
            }
        }
    }
}
