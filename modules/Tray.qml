import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import "../components"
import "../services"

BarItem {
    id: root
    required property var hostWindow

    visible: SystemTray.items.values.length > 0
    width: visible ? row.implicitWidth + 24 : 0

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Repeater {
            model: SystemTray.items

            Item {
                id: icon
                required property var modelData

                width: 18
                height: 18

                Image {
                    id: original
                    anchors.fill: parent
                    source: icon.modelData.icon
                    sourceSize: Qt.size(36, 36)
                    fillMode: Image.PreserveAspectFit
                    layer.enabled: true
                    layer.effect: ShaderEffect {
                        property var source // set by layer
                        property color fg: Theme.fg
                        property color bg: Theme.bg
                        fragmentShader: Qt.resolvedUrl("trayicon.frag.qsb")
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.MiddleButton) {
                            icon.modelData.secondaryActivate()
                        } else if (mouse.button === Qt.RightButton || icon.modelData.onlyMenu) {
                            if (icon.modelData.hasMenu) {
                                const p = icon.mapToItem(null, 0, icon.height)
                                icon.modelData.display(root.hostWindow, p.x, p.y)
                            }
                        } else {
                            icon.modelData.activate()
                        }
                    }
                }
            }
        }
    }
}
