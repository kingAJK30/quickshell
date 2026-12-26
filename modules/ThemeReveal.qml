import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"

// Makes a theme switch look simultaneous, though apps take different times to
// recolor: screenshots of the desktop cover it meanwhile, and the new theme
// spreads from the island in a wave of the equalizer's characters. This only
// takes the pictures and draws them; Themes decides what happens when.
PanelWindow {
    id: win

    required property Item island
    required property Item bar

    // Up with the picker already, since showing a window takes longer than
    // capturing the screen. Not always: it would sit on top of fullscreen apps.
    visible: Dock.mode === "wallpaper" || Themes.covering || Themes.step !== ""
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-theme-reveal"
    mask: Region {}

    // Pictures are only good for as long as nothing else changes.
    onVisibleChanged: {
        if (visible) return
        for (let i = 0; i < pictures.count; i++) pictures.itemAt(i).active = false
        Themes.pictures = []
    }

    Connections {
        target: Themes

        function onCapture(picture) {
            Themes.waiting++
            pictures.itemAt(picture - 1).retake()
        }

        function onGrab() {
            Themes.waiting++
            win.bar.grabToImage(result => {
                barPicture.grabbed = result
                barPicture.width = win.bar.width
                barPicture.height = win.bar.height
                Themes.answer()
            })
        }
    }

    Item {
        id: stage
        anchors.fill: parent

        Repeater {
            id: pictures
            model: Themes.maxPictures

            Loader {
                id: slot
                property bool ready: false
                property alias texture: texture

                // A new view each time: an old one doesn't tell when it has
                // been updated.
                function retake() {
                    slot.active = false
                    slot.ready = false
                    slot.active = true
                }

                anchors.fill: parent
                active: false
                onActiveChanged: if (!active) ready = false
                sourceComponent: ScreencopyView { captureSource: win.screen }

                // Ready once it has really been drawn, not just captured.
                FrameAnimation {
                    running: slot.active && !slot.ready && (slot.item?.hasContent ?? false)
                    onTriggered: {
                        if (currentFrame < 2) return
                        slot.ready = true
                        Themes.answer()
                    }
                }

                ShaderEffectSource {
                    id: texture
                    sourceItem: slot.item
                    hideSource: true
                    visible: false
                }
            }
        }

        Image {
            id: barPicture
            property var grabbed: null
            source: grabbed?.url ?? ""
        }

        Text {
            id: characters
            text: Theme.asciiRamp
            font.family: Theme.font
            font.pointSize: Theme.fontSize
            color: Theme.fg
        }

        ShaderEffectSource { id: barTexture; sourceItem: barPicture; hideSource: true; visible: false }
        ShaderEffectSource { id: charactersTexture; sourceItem: characters; hideSource: true; visible: false }
    }

    ShaderEffect {
        anchors.fill: parent
        // Nothing may be drawn while a picture is taken.
        visible: Themes.covering
        fragmentShader: Qt.resolvedUrl("reveal.frag.qsb")

        // A monitor that couldn't be captured just changes in the open.
        function usable(picture) {
            return picture > 0 && pictures.itemAt(picture - 1)?.ready ? picture : 0
        }
        function wave(i) {
            const w = Themes.waves[i]
            return w ? [w.progress, usable(w.picture)] : [0, 0]
        }

        // count, because itemAt() alone would never be looked up again.
        function texture(picture) {
            return pictures.count >= picture ? pictures.itemAt(picture - 1).texture : null
        }

        property var glyphs: charactersTexture
        property var bar: barTexture
        property var picture1: texture(1)
        property var picture2: texture(2)
        property var picture3: texture(3)
        property var picture4: texture(4)

        // Wider is busier.
        property real band: 0.05
        property real ramp: Theme.asciiRamp.length
        property real base: usable(Themes.base)
        // Two waves to a column; Qt.matrix4x4 takes rows.
        property matrix4x4 waves: Qt.matrix4x4(
            ...wave(0), ...wave(1), ...wave(2), ...wave(3),
            ...wave(4), ...wave(5), ...wave(6), ...wave(7)).transposed()
        property size size: Qt.size(width, height)
        property size cell: Qt.size(characters.width / ramp, characters.height)
        property vector4d island: Qt.vector4d(
            (width - win.island.width) / 2, win.island.y + Theme.barMargin,
            win.island.width, win.island.height)
        property vector4d barRect: Themes.barGrabbed
            ? Qt.vector4d(Theme.barMargin, Theme.barMargin, barPicture.width, barPicture.height)
            : Qt.vector4d(0, 0, 0, 0)
    }
}
