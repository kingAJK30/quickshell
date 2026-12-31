import QtQuick
import Quickshell
import "../components"
import "../services"

BarText {
    id: root
    required property var hostWindow

    text: VolumeControl.muted ? "VOL MUTED" : "VOL " + Math.round(VolumeControl.volume * 100) + "%"

    onClicked: mouse => {
        const screen = root.hostWindow.screen.name
        if (mouse.button === Qt.RightButton) Quickshell.execDetached(["pavucontrol"])
        else if (mouse.button === Qt.MiddleButton) VolumeControl.toggleMute()
        else if (Dock.isActiveFor(screen) && Dock.view === Dock.views.volume) Dock.closePinned()
        else Dock.openMode("volume", screen)
    }

    onScrolled: delta => VolumeControl.adjustVolume(delta > 0 ? 0.05 : -0.05)
}
