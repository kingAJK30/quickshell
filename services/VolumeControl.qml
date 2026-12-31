pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// The one Pipewire adapter for system volume, the volume of each app and mic
// mute, so every caller (the bar's Volume widget, Actions) shares the same
// tracking and the same Osd feedback path — see Osd.showVolume.
Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    readonly property real volume: sink?.audio ? sink.audio.volume : 0
    readonly property bool muted: sink?.audio ? sink.audio.muted : false
    readonly property bool micMuted: source?.audio ? source.audio.muted : false

    onVolumeChanged: Osd.showVolume(volume, muted)
    onMutedChanged: Osd.showVolume(volume, muted)

    // What apps are playing. One app can have several, a browser one per tab.
    readonly property var streams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioOutStream)
    // Text and not a list: that would count as changed with every song, and
    // rebuild the menu each time.
    readonly property string appNames: [...new Set(root.streams.map(root.appName))]
        .sort((a, b) => a.localeCompare(b)).join("\n")
    readonly property var apps: root.appNames ? root.appNames.split("\n") : []

    PwObjectTracker {
        objects: [root.sink, root.source].concat(root.streams)
    }

    function appName(stream) {
        const name = stream.properties["application.name"] || stream.description || stream.name
        // What apps built on Chromium leave this at; the program says more.
        const program = stream.properties["application.process.binary"]
        const better = program && /^(Chromium|WEBRTC VoiceEngine)/.test(name)
        return (better ? program[0].toUpperCase() + program.slice(1) : name).replace(/\n/g, " ")
    }
    function streamsOf(app) {
        return root.streams.filter(s => s.ready && s.audio && root.appName(s) === app)
    }
    function appVolume(app) {
        return Math.max(0, ...root.streamsOf(app).map(s => s.audio.volume))
    }
    function appMuted(app) {
        const streams = root.streamsOf(app)
        return streams.length > 0 && streams.every(s => s.audio.muted)
    }
    function setAppVolume(app, volume) {
        for (const stream of root.streamsOf(app)) {
            stream.audio.muted = false
            stream.audio.volume = Math.max(0, Math.min(1, volume))
        }
    }
    function toggleAppMute(app) {
        const muted = !root.appMuted(app)
        for (const stream of root.streamsOf(app)) stream.audio.muted = muted
    }

    function toggleMute() {
        if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
    }

    function toggleMicMute() {
        if (root.source?.audio) root.source.audio.muted = !root.source.audio.muted
    }

    function setVolume(volume) {
        if (!root.sink?.audio) return
        root.sink.audio.muted = false
        root.sink.audio.volume = Math.max(0, Math.min(1, volume))
    }

    function adjustVolume(delta) { root.setVolume(root.volume + delta) }
}
