import QtQuick
import "../services"

// Text-entry row for dock panels (Launcher): styling and focus-stealing behavior, exposed as accepted/upPressed/
// downPressed signals so each caller wires only the keys it needs.
Item {
    id: root

    property alias text: input.text
    property string placeholder: ""

    signal accepted()
    signal upPressed()
    signal downPressed()
    signal pageUpPressed()
    signal pageDownPressed()
    signal tabPressed(int step)
    // Left and Right where the cursor can't go any further, or always while
    // takesSides is set.
    signal sidePressed(int step)
    property bool takesSides: false

    function focusInput() { input.forceActiveFocus() }

    implicitHeight: Math.max(32, input.implicitHeight)

    ThemedText {
        visible: input.text === ""
        anchors.fill: input
        text: root.placeholder
        color: Theme.dim
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 7
        // AlignTop, not AlignVCenter: vertical centering re-centers around
        // the box's current height, so the first line visibly shifts up
        // the moment a second line appears. Anchoring to a fixed top
        // margin keeps the first line pinned and lets wrapped lines grow
        // downward only.
        verticalAlignment: TextInput.AlignTop
        wrapMode: TextInput.Wrap
        // autoScroll keeps the cursor in view by panning internally, which
        // does a one-time jump the first time a line wraps. Nothing here
        // ever clips this field (its container grows to fit), so there's
        // never anything to scroll to reveal.
        autoScroll: false
        color: Theme.fg
        font.family: Theme.font
        font.pointSize: Theme.fontSize
        focus: true
        Component.onCompleted: forceActiveFocus()

        Keys.onReturnPressed: root.accepted()
        Keys.onUpPressed: root.upPressed()
        Keys.onDownPressed: root.downPressed()
        Keys.onTabPressed: root.tabPressed(1)
        Keys.onBacktabPressed: root.tabPressed(-1)
        function leaves(event, edge) {
            return root.takesSides || event.modifiers === Qt.NoModifier && !selectedText && cursorPosition === edge
        }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_PageUp) root.pageUpPressed()
            else if (event.key === Qt.Key_PageDown) root.pageDownPressed()
            else if (event.key === Qt.Key_Left && leaves(event, 0)) root.sidePressed(-1)
            else if (event.key === Qt.Key_Right && leaves(event, length)) root.sidePressed(1)
            else return
            event.accepted = true
        }
    }
}
