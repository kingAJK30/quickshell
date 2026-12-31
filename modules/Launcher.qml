import QtQuick
import "../components"
import "../services"

// The action menu: Finder decides what is listed and what choosing it does.
Item {
    id: root

    readonly property int inset: 6
    // A short list this was opened on comes before the usual tabs, unless it is one.
    readonly property var tabs: (Dock.view && !Finder.tabs.includes(Dock.view) ? [Dock.view] : []).concat(Finder.tabs)
    property string tab: Dock.view || root.tabs[0]
    // Something that asks for a second Enter, after the first.
    property string armed: ""
    // Showing what the AI says instead of the list.
    property bool answering: false
    // Not a binding: using something changes the order, and the list should not
    // reshuffle while it closes.
    property var entries: []
    readonly property var current: root.answering ? null : root.entries[list.selected] ?? null

    function focusInput() { search.focusInput() }
    function refresh() {
        root.armed = ""
        root.entries = Finder.find(search.text, root.tab)
        // Better something from elsewhere than nothing.
        if (root.entries.length === 0 && !["APPS", "ALL"].includes(root.tab) && search.text.trim()) show("APPS")
    }
    function show(tab) {
        root.endAnswer()
        root.tab = tab
        root.refresh()
    }
    function showNext(step) {
        const count = root.tabs.length
        root.show(root.tabs[(root.tabs.indexOf(root.tab) + step + count) % count])
    }
    function endAnswer() {
        if (!root.answering) return
        answer.stop()
        root.answering = false
    }
    function status(item) {
        if (root.armed === item.id) return "ENTER AGAIN"
        // Next to other things, a window looks just like its app.
        if (item.id === "window" && root.tab !== "WINDOWS") return "WINDOW"
        return [item.state?.() ?? "", Finder.keysFor(item)].filter(s => s).join("  ") || (item.hint ?? "")
    }

    Component.onCompleted: {
        Shortcuts.refresh() // sway may have been reloaded
        refresh()
    }
    Connections {
        target: Dock
        function onViewChanged() {
            search.text = ""
            root.show(Dock.view || root.tabs[0])
        }
    }
    Connections {
        target: Actions
        function onAllChanged() { root.refresh() }
        // Apps start and stop playing at any time, so stay on the same one.
        function onVolumesChanged() {
            if (root.tab !== "VOLUME") return
            const old = root.current
            root.refresh()
            list.selected = Math.max(0, root.entries.findIndex(e => e.id === old?.id && e.name === old?.name))
        }
    }
    Connections {
        target: Finder
        function onAppsChanged() { root.refresh() }
    }

    implicitWidth: 400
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
            placeholder: root.tab === "ASK" ? "ASK ANYTHING" : "WHAT DO YOU WANT TO DO?"
            takesSides: !!root.current?.adjust

            onTextChanged: {
                root.endAnswer()
                if (text === "?") {
                    text = ""
                    root.show("ACTIONS")
                } else {
                    root.refresh()
                }
            }
            onDownPressed: root.answering ? answer.scroll(1) : list.moveDown()
            onUpPressed: root.answering ? answer.scroll(-1) : list.moveUp()
            onPageDownPressed: root.answering ? answer.scroll(7) : list.movePage(1)
            onPageUpPressed: root.answering ? answer.scroll(-7) : list.movePage(-1)
            onTabPressed: step => root.showNext(step)
            onSidePressed: step => root.current?.adjust ? root.current.adjust(step) : root.showNext(step)
            onAccepted: list.activateSelected()
        }

        Row {
            x: 10
            spacing: 16

            Repeater {
                model: root.tabs

                ThemedText {
                    required property string modelData

                    height: 24
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    color: modelData === root.tab ? Theme.fg : Theme.dim
                    font.underline: modelData === root.tab

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.show(modelData)
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.border
        }

        ThemedText {
            visible: root.entries.length === 0 && root.tab !== "ASK"
            leftPadding: 10
            height: 28
            verticalAlignment: Text.AlignVCenter
            color: Theme.dim
            text: root.tab === "WINDOWS" ? "NO WINDOWS OPEN" : "NOTHING FOUND"
        }

        Answer {
            id: answer
            visible: root.answering
            width: parent.width
            height: implicitHeight
        }

        SelectableList {
            id: list
            visible: !root.answering
            width: parent.width
            model: root.entries
            maxVisible: 8
            labelFor: item => item.name
            statusFor: item => root.status(item)
            statusWidth: 160
            levelFor: item => item.level?.() ?? -1
            setLevel: (item, level) => item.setLevel(level)
            adjust: (item, step) => item.adjust(step)
            onSelectedChanged: root.armed = ""
            activate: item => {
                // A group of keys is only there to look at.
                if (item.group) return
                if (item.question) {
                    root.answering = true
                    answer.ask(item.question)
                } else if (item.confirm && root.armed !== item.id) {
                    root.armed = item.id
                } else {
                    Finder.run(item, search.text)
                }
            }
        }
    }
}
