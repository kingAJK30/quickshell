import QtQuick
import "../services"

// Repeats `model`, highlighting the current selection and calling
// `activate(item)` on click or activateSelected(). Shared row look +
// keyboard-nav behavior for the lists in the island. Callers only supply the
// model, how to label an item, an optional right-aligned status string, and
// what activating one does. Owning `selected` and its up/down clamp here means
// a caller can never key the clamp bound off the wrong length or forget to reset it when the model
// changes. With maxVisible, a longer list scrolls. Items that levelFor gives 0 to 1
// for get a slider, which calls setLevel(item, level), or adjust(item, -1 or 1)
// for the mouse wheel.
Item {
    id: root
    required property var model
    required property var labelFor
    required property var activate
    property var statusFor: null
    property int statusWidth: 70
    property var levelFor: null
    property var setLevel: null
    property var adjust: null
    property int selected: 0
    property int maxVisible: 0 // 0 shows all
    readonly property int rowHeight: 28
    readonly property int shown: root.maxVisible > 0 ? Math.min(root.model.length, root.maxVisible) : root.model.length

    implicitHeight: root.shown * root.rowHeight

    onModelChanged: {
        root.selected = 0
        view.positionViewAtBeginning()
    }
    onSelectedChanged: view.positionViewAtIndex(root.selected, ListView.Contain)

    function moveUp() { root.selected = Math.max(root.selected - 1, 0) }
    function moveDown() { root.selected = Math.min(root.selected + 1, root.model.length - 1) }
    function movePage(pages) {
        root.selected = Math.max(0, Math.min(root.selected + pages * root.shown, root.model.length - 1))
    }
    function activateSelected() {
        const item = root.model[root.selected]
        if (item !== undefined) root.activate(item)
    }

    ListView {
        id: view
        anchors.fill: parent
        clip: true
        interactive: root.model.length > root.shown
        boundsBehavior: Flickable.StopAtBounds
        model: root.model

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property real level: root.levelFor ? root.levelFor(modelData) : -1
            readonly property bool hasLevel: level >= 0

            width: root.width
            height: root.rowHeight
            color: index === root.selected ? Theme.surface : "transparent"

            Behavior on color { ColorAnimation { duration: Theme.motionMicro; easing.type: Theme.snapEasing } }

            ThemedText {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                // Fixed-width status column (not statusLabel.left) so this
                // anchor target never moves when the status text itself
                // changes — e.g. "ON" -> "OFF" while the row stays mounted.
                // Anchoring to a sibling whose own width tracks its text
                // content made both texts re-layout/re-elide together on
                // every status change, which could visibly glitch mid-frame.
                anchors.right: row.hasLevel ? slider.left : root.statusFor ? statusLabel.left : parent.right
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                text: root.labelFor(modelData)
                color: Theme.fg
                elide: Text.ElideRight
            }

            ThemedText {
                id: statusLabel
                visible: !!root.statusFor
                // Nothing to say leaves the room to a long label.
                width: text === "" ? 0 : row.hasLevel ? 48 : root.statusWidth
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 10
                text: visible ? root.statusFor(modelData) : ""
                color: Theme.dim
                elide: Text.ElideRight
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.activate(modelData)
                onWheel: wheel => {
                    if (row.hasLevel && wheel.angleDelta.y !== 0) root.adjust(row.modelData, wheel.angleDelta.y > 0 ? 1 : -1)
                    else wheel.accepted = false
                }
            }

            Rectangle {
                id: slider
                visible: row.hasLevel
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: statusLabel.left
                width: 140
                height: 10
                color: "transparent"
                border.width: 1
                border.color: Theme.border

                Rectangle {
                    x: 2
                    y: 2
                    width: Math.round((parent.width - 4) * Math.min(1, Math.max(0, row.level)))
                    height: parent.height - 4
                    color: Theme.fg
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: -9
                    anchors.bottomMargin: -9
                    preventStealing: true // from the list, which scrolls by dragging
                    function set(x) { root.setLevel(row.modelData, Math.max(0, Math.min(1, (x - 2) / (width - 4)))) }
                    onPressed: mouse => {
                        root.selected = row.index
                        set(mouse.x)
                    }
                    onPositionChanged: mouse => set(mouse.x)
                }
            }
        }
    }

    // Where in a longer list this is.
    Rectangle {
        visible: view.interactive
        anchors.right: parent.right
        y: view.visibleArea.yPosition * parent.height
        width: 1
        height: view.visibleArea.heightRatio * parent.height
        color: Theme.border
    }
}
