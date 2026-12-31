import QtQuick
import Quickshell.Services.SystemTray
import "../components"

BarItem {
    id: root

    visible: SystemTray.items.values.length > 0
    width: visible ? row.implicitWidth + 24 : 0

    TrayMenu { id: menu }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Repeater {
            model: SystemTray.items

            TrayIcon {
                id: icon
                required property var modelData

                source: modelData.icon
                letter: modelData.title || modelData.id

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.MiddleButton) {
                            icon.modelData.secondaryActivate()
                        } else if (mouse.button === Qt.RightButton || icon.modelData.onlyMenu) {
                            if (icon.modelData.hasMenu) menu.open(icon.modelData, icon)
                        } else {
                            icon.modelData.activate()
                        }
                    }
                }
            }
        }
    }
}
