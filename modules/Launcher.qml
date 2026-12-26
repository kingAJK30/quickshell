import QtQuick
import "../components"
import "../services"

Item {
    id: root

    function focusInput() { search.focusInput() }

    // Not a binding: starting an app changes the order, and the list should not
    // reshuffle while it closes.
    property var entries: []
    function refresh() { root.entries = Apps.find(search.text) }
    Component.onCompleted: refresh()
    Connections {
        target: Apps
        function onAllChanged() { root.refresh() }
    }

    readonly property int inset: 6

    implicitWidth: 280
    implicitHeight: column.implicitHeight + root.inset * 2

    Column {
        id: column
        width: root.width - root.inset * 2
        anchors.top: parent.top
        anchors.topMargin: root.inset
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 4

        SearchInput {
            id: search
            width: parent.width

            onTextChanged: root.refresh()
            onDownPressed: list.moveDown()
            onUpPressed: list.moveUp()
            onPageDownPressed: list.movePage(1)
            onPageUpPressed: list.movePage(-1)
            onAccepted: list.activateSelected()
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.border
        }

        ThemedText {
            visible: root.entries.length === 0
            leftPadding: 10
            height: 28
            verticalAlignment: Text.AlignVCenter
            color: Theme.dim
            text: "NO MATCHES"
        }

        SelectableList {
            id: list
            width: parent.width
            model: root.entries
            maxVisible: 8
            labelFor: e => e.name
            activate: e => {
                Apps.launch(e, search.text)
                Dock.closePinned()
            }
        }
    }
}
