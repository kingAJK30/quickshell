import QtQuick
import Quickshell
import "../components"
import "../services"

// The menu of a tray icon. Drawn here and not by Qt, which can't tint the icons
// or leave out missing ones. A submenu takes the place of its parent.
PopupWindow {
    id: root

    property var item: null
    // The submenus gone into, outermost first.
    property var path: []

    readonly property int rowHeight: 28
    readonly property var entries: opener.children.values
    // One column for all, so that the texts line up.
    readonly property bool hasIcons: entries.some(e => e.icon || e.buttonType !== QsMenuButtonType.None)

    // Not asked from the column, which only knows its size a frame later.
    readonly property var rows: column.children.filter(child => child instanceof MenuRow && child.shown)

    function open(item, icon) {
        root.visible = false
        root.path = []
        root.anchor.item = icon
        root.item = item
        Qt.callLater(root.show)
    }
    // Only once the app has sent the entries: a popup that starts out empty stays
    // that way, stretched to its new size.
    function show() {
        if (root.item && root.entries.length > 0) root.visible = true
    }
    onEntriesChanged: Qt.callLater(root.show)
    onVisibleChanged: if (!visible) root.item = null
    function choose(entry) {
        if (!entry.enabled || entry.isSeparator) return
        if (entry.hasChildren) {
            root.path = root.path.concat([entry])
        } else {
            entry.triggered()
            root.visible = false
        }
    }

    anchor.edges: Edges.Bottom | Edges.Left
    anchor.gravity: Edges.Bottom | Edges.Right
    anchor.margins.bottom: -8 // clear of the bar
    grabFocus: true
    color: "transparent"
    implicitWidth: Math.max(160, ...root.rows.map(row => Math.ceil(row.implicitWidth) + 2))
    implicitHeight: Math.min(root.rows.reduce((sum, row) => sum + row.implicitHeight, 2), 800)

    // Held for as long as the menu is open: a submenu goes away with its parent.
    QsMenuOpener {
        id: top
        menu: root.item?.menu ?? null
    }
    QsMenuOpener {
        id: opener
        menu: root.path.length > 0 ? root.path[root.path.length - 1] : top.menu
        // The app took the submenu away.
        onMenuChanged: if (!menu && root.path.length > 0) root.path = []
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        border.width: 1
        border.color: Theme.border
        focus: true
        Keys.onEscapePressed: root.visible = false

        Flickable {
            anchors.fill: parent
            anchors.margins: 1
            clip: true
            contentHeight: column.implicitHeight
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: column
                width: parent.width

                MenuRow {
                    shown: root.path.length > 0
                    label: "← BACK"
                    onChosen: root.path = root.path.slice(0, -1)
                }

                Repeater {
                    model: opener.children

                    MenuRow {
                        required property var modelData

                        separator: modelData.isSeparator
                        usable: modelData.enabled
                        label: modelData.text
                        icon: modelData.icon
                        mark: modelData.buttonType === QsMenuButtonType.None ? ""
                            : modelData.checkState === Qt.Unchecked ? "-" : "x"
                        more: modelData.hasChildren
                        onChosen: root.choose(modelData)
                    }
                }
            }
        }
    }

    component MenuRow: Rectangle {
        id: row
        property bool shown: true
        property bool separator: false
        property bool usable: true
        property string label: ""
        property string icon: ""
        property string mark: ""
        property bool more: false
        signal chosen()

        implicitWidth: separator ? 0 : text.x + text.implicitWidth + (more ? 34 : 12)
        width: parent?.width ?? 0
        implicitHeight: separator ? 9 : root.rowHeight
        visible: shown
        color: mouse.containsMouse && usable && !separator ? Theme.surface : "transparent"

        Rectangle {
            visible: row.separator
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 1
            color: Theme.border
        }

        TrayIcon {
            visible: !row.separator && !row.mark && row.icon !== ""
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: visible ? row.icon : ""
            opacity: row.usable ? 1 : 0.5
        }
        ThemedText {
            visible: !row.separator
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: row.mark
            color: row.usable ? Theme.fg : Theme.dim
        }
        ThemedText {
            id: text
            visible: !row.separator
            x: root.hasIcons ? 36 : 12
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: row.label
            color: row.usable ? Theme.fg : Theme.dim
        }
        ThemedText {
            visible: row.more
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: "→"
            color: Theme.dim
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: if (row.usable && !row.separator) row.chosen()
        }
    }
}
