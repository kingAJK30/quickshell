import QtQuick
import "../components"
import "../services"

// An icon from the tray or one of its menus, tinted for the theme. When there is
// no such icon, Quickshell gives a pink and black square and no error, so the
// shader looks for that and draws `letter` instead.
Item {
    id: root

    property alias source: image.source
    property string letter: ""

    implicitWidth: 18
    implicitHeight: 18

    Item {
        id: fallback
        anchors.fill: parent

        ThemedText {
            anchors.centerIn: parent
            text: root.letter.charAt(0).toUpperCase()
            color: Theme.fg
        }
    }

    ShaderEffectSource {
        id: fallbackTexture
        sourceItem: fallback
        hideSource: true
        visible: false
    }

    Image {
        id: image
        anchors.fill: parent
        sourceSize: Qt.size(36, 36)
        fillMode: Image.PreserveAspectFit
        layer.enabled: true
        layer.effect: ShaderEffect {
            property var source // set by layer
            property var fallback: fallbackTexture
            property color fg: Theme.fg
            property color bg: Theme.bg
            fragmentShader: Qt.resolvedUrl("trayicon.frag.qsb")
        }
    }
}
