import QtQuick
import Quickshell.Io
import "../components"
import "../services"

// What the local AI says to a question, as it says it.
Item {
    id: root

    readonly property int maxHeight: 224
    property string response: ""
    property bool streaming: false
    readonly property bool thinking: streaming && response === ""

    implicitHeight: thinking ? 28 : Math.min(responseText.implicitHeight, maxHeight) + 12

    function ask(question) {
        root.response = ""
        root.streaming = true
        proc.restart(["curl", "-N", "-s", "-X", "POST", "http://localhost:11434/api/generate",
            "-d", JSON.stringify({ model: OllamaConfig.model, prompt: question, stream: true })])
    }

    function stop() {
        root.streaming = false
        proc.running = false
    }

    function scroll(step) {
        view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY + step * 28))
    }

    RestartableProcess {
        id: proc
        stdout: SplitParser {
            onRead: line => {
                let msg
                try { msg = JSON.parse(line) } catch (e) { return }
                root.response += msg.response ?? msg.error ?? ""
                if (msg.done || msg.error) root.streaming = false
            }
        }
        onExited: exitCode => {
            // Not when replaced by the next question.
            if (exitCode === 0 || exitCode === 15 || !root.thinking) return
            root.streaming = false
            root.response = "NO ANSWER. IS OLLAMA RUNNING?"
        }
    }

    Row {
        id: thinkingRow
        visible: root.thinking
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Repeater {
            model: 3

            ThemedText {
                id: dot
                required property int index
                property real level: 0

                text: Theme.rampChar(level)
                color: Theme.fg

                SequentialAnimation on level {
                    loops: Animation.Infinite
                    running: thinkingRow.visible
                    PauseAnimation { duration: dot.index * 120 }
                    NumberAnimation { to: 1; duration: Theme.motionMacro; easing.type: Theme.snapEasing }
                    NumberAnimation { to: 0; duration: Theme.motionMacro; easing.type: Theme.snapEasing }
                    PauseAnimation { duration: (2 - dot.index) * 120 }
                }
            }
        }
    }

    Flickable {
        id: view
        visible: !root.thinking
        y: 6
        width: root.width
        height: Math.min(responseText.implicitHeight, root.maxHeight)
        contentWidth: width
        contentHeight: responseText.implicitHeight
        clip: true

        // Keeps up with the end. Not from height, which may not have changed yet.
        onContentHeightChanged: contentY = Math.max(0, contentHeight - root.maxHeight)

        ThemedText {
            id: responseText
            x: 10
            width: root.width - 20
            wrapMode: Text.WordWrap
            text: root.response
            color: Theme.fg
        }
    }
}
