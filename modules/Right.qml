import QtQuick
import "../components"
import "../services"

Island {
    id: root
    required property var hostWindow

    Tray {}
    Volume { hostWindow: root.hostWindow }
    BarText { text: "CPU " + Stats.cpu + "%" }
    BarText { text: "RAM " + Stats.ramUsedGb.toFixed(1) + "G" }
    BarText {
        visible: Stats.hasGpu
        text: "GPU " + Stats.gpu + "% " + Stats.vramUsedGb.toFixed(1) + "/" + Math.round(Stats.vramTotalGb) + "G"
    }
    Clock {}
}
