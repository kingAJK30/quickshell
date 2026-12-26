import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    readonly property real sideWidth: Math.max(left.naturalWidth, right.naturalWidth)
    readonly property int rowHeight: Theme.rowHeight

    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        top: Theme.barMargin
        left: Theme.barMargin
        right: Theme.barMargin
    }

    // The window's visible height grows to fit the dock's expanded content,
    // but exclusiveZone stays pinned to the slim row height, so windows
    // below never get pushed down by the expansion - it just floats over
    // them. Sized for the whole of an animation at once: resizing a window every
    // frame can't keep up, and cuts off the bottom.
    implicitHeight: Math.max(rowHeight, center.height, center.reservedHeight)
    exclusiveZone: rowHeight
    color: "transparent"

    WlrLayershell.keyboardFocus: center.isActiveForScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    mask: Region {
        Region { item: left }
        Region { item: center }
        Region { item: right }
    }

    Item {
        id: barSides
        anchors.fill: parent

        Left {
            id: left
            height: win.rowHeight
            anchors.top: parent.top
            anchors.left: parent.left
            minWidth: win.sideWidth
        }

        Right {
            id: right
            hostWindow: win
            height: win.rowHeight
            anchors.top: parent.top
            anchors.right: parent.right
            minWidth: win.sideWidth
        }
    }

    Center {
        id: center
        hostWindow: win
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
    }

    ThemeReveal {
        screen: win.modelData
        island: center
        sides: barSides
    }
}
