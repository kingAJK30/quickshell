import QtQuick
import "../components"
import "../services"

// Loaded into Center's island as the "wallpaper" mode: a filmstrip of the
// installed themes. Moving along it switches the whole desktop; Enter keeps
// the theme, and closing any other way switches back.
Item {
    id: root

    readonly property int inset: 8
    readonly property int gap: 8
    readonly property int thumbWidth: 208
    readonly property int thumbHeight: 117
    readonly property int maxVisible: 3

    readonly property bool empty: Themes.list.length === 0
    readonly property var selected: Themes.list[strip.currentIndex] ?? null
    // What to go back to, and what was last switched to. A preview is a switch
    // still on its way, such as the way back from a picker closed just now.
    property var original: null
    property var shown: null
    property bool kept: false

    function focusInput() { root.forceActiveFocus() }

    function show(index) {
        strip.currentIndex = Math.max(0, Math.min(index, Themes.list.length - 1))
        if (!root.selected || root.selected.name === root.shown?.name) return
        root.shown = root.selected
        Themes.apply(root.shown)
    }

    function keep(index) {
        root.show(index)
        root.kept = true
        Dock.closePinned()
    }

    Component.onCompleted: {
        root.original = Theme.preview ?? Theme.current
        root.shown = root.original
    }
    Component.onDestruction: if (!root.kept && root.original && root.shown.name !== root.original.name)
        Themes.apply(root.original)

    implicitWidth: (root.empty ? message.implicitWidth : strip.width) + root.inset * 2
    implicitHeight: (root.empty ? message.implicitHeight : column.implicitHeight) + root.inset * 2

    Keys.onLeftPressed: root.show(strip.currentIndex - 1)
    Keys.onRightPressed: root.show(strip.currentIndex + 1)
    Keys.onReturnPressed: root.keep(strip.currentIndex)
    Keys.onEnterPressed: root.keep(strip.currentIndex)

    ThemedText {
        id: message
        visible: root.empty
        x: root.inset
        y: root.inset
        color: Theme.dim
        text: "NO THEMES INSTALLED"
    }

    Column {
        id: column
        visible: !root.empty
        x: root.inset
        y: root.inset
        spacing: root.gap

        ListView {
            id: strip
            readonly property int shown: Math.min(count, root.maxVisible)

            width: shown * root.thumbWidth + Math.max(0, shown - 1) * root.gap
            height: root.thumbHeight
            orientation: ListView.Horizontal
            spacing: root.gap
            clip: true
            interactive: false
            highlightMoveDuration: Theme.motionMacro
            model: Themes.list

            Component.onCompleted: {
                const name = (Theme.preview ?? Theme.current)?.name
                const active = Themes.list.findIndex(t => t.name === name)
                strip.currentIndex = Math.max(0, active)
                strip.positionViewAtIndex(strip.currentIndex, ListView.Contain)
            }

            delegate: Rectangle {
                id: thumb
                required property var modelData
                required property int index

                width: root.thumbWidth
                height: root.thumbHeight
                color: Theme.surface
                border.width: 1
                border.color: Theme.border
                opacity: ListView.isCurrentItem ? 1 : 0.4

                Behavior on opacity { NumberAnimation { duration: Theme.motionMicro; easing.type: Theme.snapEasing } }

                Image {
                    anchors.fill: parent
                    anchors.margins: 1
                    source: "file://" + thumb.modelData.wallpaper
                    // Decode at thumbnail size: these are full 4K images.
                    sourceSize.width: root.thumbWidth * Screen.devicePixelRatio
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.keep(thumb.index)
                }
            }
        }

        Item {
            width: strip.width
            height: label.implicitHeight

            ThemedText {
                id: label
                anchors.left: parent.left
                anchors.right: swatches.left
                anchors.rightMargin: root.gap
                elide: Text.ElideRight
                color: Theme.fg
                text: root.selected ? root.selected.name.toUpperCase() : ""
            }

            // The selected theme's own accents, not Theme's roles.
            Row {
                id: swatches
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: ["base08", "base09", "base0A", "base0B", "base0C", "base0D", "base0E", "base0F"]

                    Rectangle {
                        required property string modelData
                        width: 12
                        height: 12
                        color: root.selected ? root.selected.colors[modelData] : "transparent"
                    }
                }
            }
        }
    }
}
