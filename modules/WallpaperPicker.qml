import QtQuick
import "../components"
import "../services"

// Loaded into Center's island as the "wallpaper" mode: a filmstrip of the
// installed themes, with the selected one in the middle and the ends joined.
// Moving along it switches the whole desktop, and closing it any way keeps the
// theme.
Item {
    id: root

    readonly property int inset: 8
    readonly property int gap: 8
    readonly property int thumbWidth: Theme.thumbWidth
    readonly property int thumbHeight: 117
    readonly property int maxVisible: 3

    readonly property bool empty: Themes.list.length === 0
    readonly property var selected: Themes.list[strip.currentIndex] ?? null

    // See Center.qml.
    readonly property bool centered: true

    function focusInput() { root.forceActiveFocus() }

    function show(index) {
        const count = Themes.list.length
        if (count === 0) return
        strip.currentIndex = (index + count) % count
        if (root.selected && root.selected.name !== (Themes.target ?? Theme.current)?.name) Themes.apply(root.selected)
    }

    function choose(index) {
        root.show(index)
        Dock.closePinned()
    }

    implicitWidth: (root.empty ? message.implicitWidth : strip.width) + root.inset * 2
    implicitHeight: (root.empty ? message.implicitHeight : column.implicitHeight) + root.inset * 2

    Keys.onLeftPressed: root.show(strip.currentIndex - 1)
    Keys.onRightPressed: root.show(strip.currentIndex + 1)
    Keys.onReturnPressed: root.choose(strip.currentIndex)
    Keys.onEnterPressed: root.choose(strip.currentIndex)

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

        PathView {
            id: strip
            readonly property int shown: count > 1 ? root.maxVisible : 1
            readonly property int slot: root.thumbWidth + root.gap
            // One more on each side, to slide in from.
            readonly property int laidOut: Math.min(count, root.maxVisible + 2)
            property bool placed: false

            width: shown * slot - root.gap
            height: root.thumbHeight
            clip: true
            interactive: false
            highlightMoveDuration: placed ? Theme.motionMacro : 0
            preferredHighlightBegin: 0.5
            preferredHighlightEnd: 0.5
            highlightRangeMode: PathView.StrictlyEnforceRange
            pathItemCount: laidOut
            path: Path {
                startX: (strip.width - strip.laidOut * strip.slot) / 2
                startY: strip.height / 2
                PathLine { relativeX: strip.laidOut * strip.slot; relativeY: 0 }
            }
            model: Themes.list

            Component.onCompleted: {
                const name = (Themes.target ?? Theme.current)?.name
                const active = Themes.list.findIndex(t => t.name === name)
                strip.currentIndex = Math.max(0, active)
                strip.positionViewAtIndex(strip.currentIndex, PathView.Center)
                strip.placed = true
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
                opacity: PathView.isCurrentItem ? 1 : 0.4

                Behavior on opacity { NumberAnimation { duration: Theme.motionMicro; easing.type: Theme.snapEasing } }

                ThemeThumbnail {
                    anchors.fill: parent
                    anchors.margins: 1
                    theme: thumb.modelData
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.choose(thumb.index)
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
                text: root.selected ? root.selected.name.replace(/-/g, " ").toUpperCase() : ""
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
