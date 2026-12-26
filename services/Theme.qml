pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // A theme as theme-switch writes it (see nix/theme): { name, scheme,
    // variant, wallpaper, colors: { base00..base17 } }. Colors change at once,
    // without a fade: theme-switch recolors every app at the same moment, and
    // most of them can only jump.
    property var current: null
    // Set by Themes while the desktop is still showing another theme.
    property var preview: null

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

    readonly property color bg: roles.bg
    readonly property color surface: roles.surface
    readonly property color dim: roles.dim
    readonly property color fg: roles.fg
    readonly property color border: roles.border
    readonly property color accent: roles.accent
    readonly property color red: roles.red
    readonly property color yellow: roles.yellow
    readonly property color green: roles.green

    readonly property string font: adapter.fonts.mono
    readonly property int fontSize: adapter.fonts.size
    readonly property int rowHeight: 32
    readonly property int barMargin: 2
    // The wallpaper picker's thumbnails, 16:9.
    readonly property int thumbWidth: 208
    readonly property string wallpaper: root.current?.wallpaper ?? adapter.wallpaper

    // Shared motion profile: one mechanical "robot" language for every
    // animation in the bar. micro = color/toggle snaps, macro = size/position
    // moves. Sharp, no overshoot everywhere — anything here can fire
    // repeatedly in quick succession (bars, typing, streaming text), and
    // overshoot compounding across rapid changes reads as shaking.
    readonly property int motionMicro: 140
    readonly property int motionMacro: 220
    // Theme switches are the exception: they sweep across the whole screen.
    readonly property int motionReveal: 1000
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
