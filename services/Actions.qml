pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

// What the action menu can do besides starting apps. An item is
//   { id, name, keywords, execute }  and optionally
//   tab      TOGGLES or POWER, to be in the short list of that name too
//   mode     what Dock.openMode should open, instead of execute
//   state    function giving the text for how it is now; the menu stays open
//   adjust   function for Left and Right, given -1 or 1
//   level    function giving 0 to 1, shown as a slider; needs setLevel and adjust
//   confirm  needs a second Enter
//   hint     what to say on the right when there is no hotkey
//   delay    milliseconds to wait for the menu to be gone
//   question for the AI, answered inside the menu
Singleton {
    id: root

    readonly property var own: [
        { id: "wallpaper", name: "Wallpaper", keywords: ["theme", "background", "colors"], mode: "wallpaper" },
        { id: "ask", name: "Ask AI", keywords: ["ollama", "chat", "question", "assistant"], mode: "ask" },
        {
            id: "volume", name: "Volume", keywords: ["sound", "audio", "mute", "unmute", "speaker", "system"], tab: "TOGGLES",
            state: () => VolumeControl.muted ? "MUTED" : Math.round(VolumeControl.volume * 100) + "%",
            level: () => VolumeControl.volume, setLevel: level => VolumeControl.setVolume(level),
            execute: () => VolumeControl.toggleMute(), adjust: step => VolumeControl.adjustVolume(step * 0.05)
        },
        { id: "mixer", name: "App volumes", keywords: ["mixer", "sound", "audio", "programs"], mode: "volume" },
        {
            id: "microphone", name: "Microphone", keywords: ["mic", "mute", "unmute", "input"], tab: "TOGGLES",
            state: () => VolumeControl.micMuted ? "MUTED" : "ON", execute: () => VolumeControl.toggleMicMute()
        },
        {
            id: "bluetooth", name: "Bluetooth", keywords: ["wireless", "headphones"], tab: "TOGGLES",
            state: () => Bluetooth.powered ? Bluetooth.connectedDevice || "ON" : "OFF", execute: () => Bluetooth.toggle()
        },
        {
            id: "dnd", name: "Do not disturb", keywords: ["notifications", "silence", "quiet"], tab: "TOGGLES",
            state: () => DoNotDisturb.enabled ? "ON" : "OFF", execute: () => DoNotDisturb.toggle()
        },
        { id: "lock", name: "Lock screen", keywords: ["away"], tab: "POWER", execute: () => Lock.locked = true },
        {
            id: "suspend", name: "Suspend", keywords: ["sleep", "power"], tab: "POWER",
            execute: () => root.system("suspend")
        },
        {
            id: "logout", name: "Log out", keywords: ["logout", "exit", "quit", "session", "power"], tab: "POWER", confirm: true,
            execute: () => Quickshell.execDetached(["swaymsg", "exit"])
        },
        {
            id: "reboot", name: "Restart", keywords: ["reboot", "power"], tab: "POWER", confirm: true,
            execute: () => root.system("reboot")
        },
        {
            id: "shutdown", name: "Shut down", keywords: ["shutdown", "power off", "turn off"], tab: "POWER", confirm: true,
            execute: () => root.system("poweroff")
        }
    ]

    readonly property var themes: Themes.list.map(theme => ({
        id: "theme:" + theme.name, name: theme.name.replace(/(^|-)(.)/g, (_, dash, c) => (dash ? " " : "") + c.toUpperCase()),
        keywords: ["theme", "wallpaper", theme.variant, theme.scheme], hint: "THEME",
        // Its picture of the desktop would have the menu in it.
        delay: 300, execute: () => Themes.apply(theme)
    }))

    // What sway has hotkeys for and isn't above or an app already.
    readonly property var fromSway: Shortcuts.all.filter(s => !s.group && !/ipc call|swaynag/.test(s.command)
        && !Finder.apps.some(app => app.id.toLowerCase() === s.program.toLowerCase()))
    // Whole groups of keys, which can only be looked up.
    readonly property var keyGroups: Shortcuts.all.filter(s => s.group)
    // The ways straight to a short list. What they lead to is in the menu
    // already, so these are for browsing and never turn up in a search.
    readonly property var ways: Shortcuts.all.filter(s => /ipc call (control|session)/.test(s.command))

    readonly property var all: root.own.concat(root.fromSway, root.themes)

    readonly property var windows: ToplevelManager.toplevels.values.map(window => ({
        id: "window", name: window.title || window.appId, keywords: [window.appId], hint: window.appId,
        delay: 60, execute: () => window.activate()
    }))

    // Everything with a volume of its own. The apps are only listed here: in a
    // search they would look just like the apps themselves.
    readonly property var volumes: root.own.filter(action => action.id === "volume").concat(VolumeControl.apps.map(app => ({
        id: "stream", name: app, keywords: [], keys: "",
        state: () => VolumeControl.appMuted(app) ? "MUTED" : Math.round(VolumeControl.appVolume(app) * 100) + "%",
        level: () => VolumeControl.appVolume(app), setLevel: level => VolumeControl.setAppVolume(app, level),
        execute: () => VolumeControl.toggleAppMute(app),
        adjust: step => VolumeControl.setAppVolume(app, VolumeControl.appVolume(app) + step * 0.05)
    })))

    function system(command) { Quickshell.execDetached(["systemctl", command]) }

    // For when a search isn't the name of anything: a sum, or a question.
    function answer(search) {
        const sum = search.replace(/,(?=\d{3})/g, "").replace(/%\s*of\s+/g, "/100*").replace(/%/g, "/100")
            .replace(/(\d)\s*x\s*(?=[\d(])/g, "$1*").replace(/\^/g, "**")
        if (!/^[\d\s.+\-*\/()]+$/.test(sum) || !/\d\s*[+\-*\/]+\s*[\d(.]/.test(sum)) return null
        try {
            const result = Number(eval(sum))
            if (!isFinite(result)) return null
            const text = String(Number(result.toPrecision(12)))
            return {
                id: "answer", name: "= " + text, keywords: [], hint: "ENTER COPIES",
                execute: () => Quickshell.execDetached(["wl-copy", text])
            }
        } catch (e) {
            return null // still being typed
        }
    }

    function elsewhere(search) {
        return [
            { id: "asking", name: "Ask AI: " + search, keywords: [], question: search },
            {
                id: "web", name: "Search the web: " + search, keywords: [],
                execute: () => Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(search)])
            }
        ]
    }
}
