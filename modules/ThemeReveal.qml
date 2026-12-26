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
    required property Item sides
    // Where the picker was in the pictures taken while it was open.
    property rect unclean: Qt.rect(0, 0, 0, 0)

    // Up with the picker already, since showing a window takes longer than
    // capturing the screen. Not always: it would sit on top of fullscreen apps.
    readonly property bool needed: Dock.mode === "wallpaper" || Themes.covering || Themes.step !== ""
    // Stays a moment longer: textures still being updated when their window goes
    // away crash Qt.
    property bool shown: false
    visible: shown
    Timer {
        id: linger
        interval: 250
        onTriggered: win.shown = false
    }
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-theme-reveal"
    // Scrolling the desktop under a picture of it would tear the two apart, so
    // take the first scroll or click and get out of the way. Not over the island.
    mask: Themes.covering ? everywhere : nowhere
    Region { id: nowhere }
    Region {
        id: everywhere
        width: win.width
        height: win.height
        Region {
            intersection: Intersection.Subtract
            x: win.islandRect.x
            y: win.islandRect.y
            width: win.islandRect.width
            height: win.islandRect.height
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: Themes.rush()
        onWheel: Themes.rush()
    }

    // Pictures are only good for as long as nothing else changes.
    onNeededChanged: {
        if (needed) {
            linger.stop()
            shown = true
            return
        }
        linger.restart()
        for (let i = 0; i < pictures.count; i++) pictures.itemAt(i).active = false
        Themes.pictures = []
        Themes.rebuilt = null
        Snapshot.discard()
        watch.taken = 0
        videos.areas = []
        win.unclean = Qt.rect(0, 0, 0, 0)
    }

    Connections {
        target: Themes

        function onCapture(picture) {
            Themes.waiting++
            pictures.itemAt(picture - 1).retake()
        }

        function onGrab() {
            islandLook.take(win.island)
            if (!Themes.barGrabbed && Themes.barIsReal) barPicture.take(win.sides)
        }
    }

    readonly property rect islandRect: Qt.rect(
        Math.round((width - island.width) / 2), island.y + Theme.barMargin, island.width, island.height)

    // A part of the bar as it looks now.
    component GrabbedImage: Image {
        property var grabbed: null
        source: grabbed?.url ?? ""
        function take(item) {
            const size = Qt.size(item.width, item.height)
            Themes.waiting++
            item.grabToImage(result => {
                grabbed = result
                width = size.width
                height = size.height
                Themes.answer()
            })
        }
    }

    // While the picker waits, compare the screen with itself a moment earlier, to
    // know what is moving by the time a theme is chosen.
    readonly property bool watching: Dock.mode === "wallpaper" && !Themes.covering && Themes.step === ""
    onWatchingChanged: {
        watch.compare = false
        watch.wait = 6
        watch.taken = 0
    }

    Timer {
        id: watch
        property bool compare: false
        property int taken: 0
        // Ticks to let pass: windows change shade as the picker takes the focus,
        // and that is not a video.
        property int wait: 6
        interval: 50
        repeat: true
        running: win.watching
        onTriggered: {
            if (wait > 0) {
                eyes.captureFrame()
                wait--
                return
            }
            if (compare) {
                resultTextures.itemAt(taken % resultTextures.count).scheduleUpdate()
                taken++
                if (taken % 3 === 2) videos.find()
            } else if (eyes.hasContent) {
                beforeTexture.scheduleUpdate()
                eyes.captureFrame()
            }
            compare = !compare && eyes.hasContent
        }
    }

    Item {
        id: stage
        anchors.fill: parent

        Repeater {
            id: pictures
            // The last one is without the picker.
            model: Themes.maxPictures + 1

            Loader {
                id: slot
                required property int index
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
                        if (slot.index < Themes.maxPictures) win.unclean = win.islandRect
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

        ScreencopyView {
            id: eyes
            anchors.fill: parent
            captureSource: win.needed ? win.screen : null
        }
        // Qt only updates textures that end up on screen, so each of these keeps
        // one invisible pixel there.
        component Watched: ShaderEffectSource { width: 1; height: 1; opacity: 0.01 }

        Watched { id: nowTexture; sourceItem: eyes; hideSource: true }
        Watched { id: beforeTexture; sourceItem: eyes; live: false }

        ShaderEffect {
            id: motion
            property size blocks: Qt.size(Math.ceil(win.width / 8), Math.ceil(win.height / 8))
            property var now: nowTexture
            property var before: beforeTexture
            property vector4d ignore: Qt.vector4d(
                (win.width - win.island.targetWidth) / 16, 0,
                win.island.targetWidth / 8, win.island.targetHeight / 8)
            property color bg: Theme.bg
            property color surface: Theme.surface
            width: blocks.width
            height: blocks.height
            fragmentShader: Qt.resolvedUrl("motion.frag.qsb")
        }
        // Taken in turns. Not one that adds to itself: Qt crashes when the window
        // of a recursive texture closes.
        Repeater {
            id: resultTextures
            model: 6
            Watched {
                sourceItem: motion
                textureSize: motion.blocks
                live: false
                smooth: false
                hideSource: true
            }
        }

        ShaderEffect {
            id: motionFill
            property size blocks: motion.blocks
            property real results: Math.min(watch.taken, resultTextures.count)
            property var result1: resultTextures.count ? resultTextures.itemAt(0) : null
            property var result2: resultTextures.count ? resultTextures.itemAt(1) : null
            property var result3: resultTextures.count ? resultTextures.itemAt(2) : null
            property var result4: resultTextures.count ? resultTextures.itemAt(3) : null
            property var result5: resultTextures.count ? resultTextures.itemAt(4) : null
            property var result6: resultTextures.count ? resultTextures.itemAt(5) : null
            width: blocks.width
            height: blocks.height
            fragmentShader: Qt.resolvedUrl("motionfill.frag.qsb")
        }
        MotionAreas {
            id: videos
            map: motionFill
            width: motion.blocks.width
            height: motion.blocks.height
            opacity: 0.01
            windows: (Snapshot.windows[win.screen.name] ?? []).map(
                w => Qt.rect(w.rect.x / 8, w.rect.y / 8, w.rect.width / 8, w.rect.height / 8))
        }
        // Red is where to show the desktop itself.
        Item {
            id: live
            width: motion.blocks.width
            height: motion.blocks.height
            ShaderEffectSource { anchors.fill: parent; sourceItem: motionFill; hideSource: true; smooth: false }
            Repeater {
                model: videos.areas
                Rectangle {
                    required property var modelData
                    x: modelData.x
                    y: modelData.y
                    width: modelData.width
                    height: modelData.height
                    color: Qt.rgba(1, 0, 0, 1)
                }
            }
        }
        Watched {
            id: movingTexture
            sourceItem: live
            textureSize: motion.blocks
            smooth: false
            hideSource: true
        }

        // What is behind the picker in a picture taken while it was open, from the
        // wallpaper and the windows in Snapshot. Softer than the real thing on a
        // scaled monitor, but small and only shown for a moment.
        Item {
            id: rebuiltPatch
            width: Math.max(1, win.unclean.width)
            height: Math.max(1, win.unclean.height)
            clip: true

            Item {
                x: -win.unclean.x
                y: -win.unclean.y
                width: win.width
                height: win.height

                Image {
                    anchors.fill: parent
                    source: Themes.rebuilt ? "file://" + Themes.rebuilt.theme.wallpaper : ""
                    sourceSize: Qt.size(win.width, win.height)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Repeater {
                    model: Themes.rebuilt?.windows[win.screen.name] ?? []
                    Rectangle {
                        id: frame
                        required property var modelData
                        readonly property vector4d crop: modelData.crop
                        x: modelData.rect.x - 1
                        y: modelData.rect.y - 1
                        width: modelData.rect.width + 2
                        height: modelData.rect.height + 2
                        color: Themes.rebuilt.theme.colors.base05 // sway's border

                        Item {
                            anchors.fill: parent
                            anchors.margins: 1
                            clip: true
                            Image {
                                x: -frame.crop.x * width
                                y: -frame.crop.y * height
                                source: "file://" + frame.modelData.picture
                                asynchronous: true
                                cache: false
                            }
                        }
                    }
                }
            }
        }
        ShaderEffectSource { id: rebuiltTexture; sourceItem: rebuiltPatch; hideSource: true; visible: false }

        GrabbedImage { id: barPicture }
        GrabbedImage { id: islandLook }

        Text {
            id: characters
            text: Theme.asciiRamp
            font.family: Theme.font
            font.pointSize: Theme.fontSize
            color: Theme.fg
        }

        ShaderEffectSource { id: barTexture; sourceItem: barPicture; hideSource: true; visible: false }
        ShaderEffectSource { id: islandTexture; sourceItem: islandLook; hideSource: true; visible: false }
        ShaderEffectSource { id: charactersTexture; sourceItem: characters; hideSource: true; visible: false }
    }

    ShaderEffect {
        anchors.fill: parent
        // Nothing may be drawn while a picture is taken.
        visible: Themes.covering
        fragmentShader: Qt.resolvedUrl("reveal.frag.qsb")

        // Both check count first, because itemAt() alone is never looked up again.
        // A monitor that couldn't be captured just changes in the open.
        function usable(picture) {
            return picture > 0 && picture <= pictures.count && pictures.itemAt(picture - 1).ready ? picture : 0
        }
        function wave(i) {
            const w = Themes.waves[i]
            return w ? [w.progress(win.screen.name), usable(w.picture)] : [0, 0]
        }

        function texture(picture) {
            return pictures.count >= picture ? pictures.itemAt(picture - 1).texture : null
        }

        property var glyphs: charactersTexture
        property var bar: barTexture
        property var picture1: texture(1)
        property var picture2: texture(2)
        property var picture3: texture(3)
        property var picture4: texture(4)
        property var cleanPicture: texture(Themes.maxPictures + 1)
        property var islandPicture: islandTexture
        property var live: movingTexture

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
        function vector(r) { return Qt.vector4d(r.x, r.y, r.width, r.height) }
        property real folding: win.island.height > win.island.targetHeight ? 1 : 0
        // The bar is another window and can be a frame behind this one. While it
        // shrinks, aim a frame ahead, or a gap would show around it.
        function ahead(size, target) { return size > target ? target + (size - target) * 0.75 : size }
        property vector4d island: {
            const w = Math.round(ahead(win.island.width, win.island.targetWidth))
            const h = Math.round(ahead(win.island.height, win.island.targetHeight))
            return Qt.vector4d(Math.round((width - w) / 2), win.islandRect.y, w, h)
        }
        // Only while it is still the same thing: a closing picker would shrink
        // over its own old picture.
        property vector4d islandWas: islandLook.width === win.island.width && islandLook.height === win.island.height
            ? island : Qt.vector4d(0, 0, 0, 0)
        property vector4d unclean: vector(win.unclean)
        property real cleanOf: usable(Themes.maxPictures + 1) ? Themes.pictures.indexOf(Themes.cleanTheme) + 1 : 0
        property var rebuilt: rebuiltTexture
        property real rebuiltOf: Themes.rebuilt ? Themes.pictures.indexOf(Themes.rebuilt.theme.name) + 1 : 0
        property real last: Themes.waves.length ? Themes.waves[Themes.waves.length - 1].progress(win.screen.name) : 1
        property vector4d barRect: Themes.barGrabbed
            ? Qt.vector4d(Theme.barMargin, Theme.barMargin, barPicture.width, barPicture.height)
            : Qt.vector4d(0, 0, 0, 0)
    }
}
