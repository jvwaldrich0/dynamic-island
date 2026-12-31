import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// The To-Do tab, laid out like My day in Waldrich Tasks: the day, its tasks as cards, and the add bar
// below. The list and its changes come from outside (TodoStore in the app).
Item {
    id: todo

    // [{id, text, done}]; with Waldrich Tasks also time, overdue, place, priority, repeats, noted, labels, subs, subsDone.
    property var items: []
    property var addItem: text => {}
    property var setDone: (id, done) => {}
    property var removeItem: id => {}
    property var clearDone: () => {}
    // Opens a task in Waldrich Tasks; null without it.
    property var openItem: null
    property bool hour12: false
    property date now: new Date()
    // Typing a task keeps the panel open with the pointer elsewhere.
    readonly property bool typing: taskInput.activeFocus && taskInput.text !== ""
    // The panel has room for the day beside the tasks; an addon's popup shows it above them.
    readonly property bool wide: width >= 600
    readonly property var rows: L.taskRows(items)
    readonly property var open: items.filter(t => !t.done)
    readonly property int overdue: open.filter(t => t.overdue).length
    readonly property var next: open.filter(t => t.time && !L.taskLate(t, now)).sort((a, b) => a.time < b.time ? -1 : 1)[0] || null
    readonly property color danger: palette.window.hslLightness < 0.5 ? "#ff6b6b" : "#d92d20"
    readonly property color line: Qt.alpha(palette.windowText, 0.08)

    implicitHeight: 334
    // The height that shows them all.
    readonly property real fitHeight: list.y + (rows.length ? list.contentHeight : 72) + 8 + bar.height
    // Whether Tab stops at the add bar; in the panel it goes to the next tab.
    property bool tabStop: false
    // The add bar was pressed, in a window that may not have the keyboard.
    signal typingWanted()

    // A new list starts at its top, so it's put back where it was.
    onRowsChanged: {
        const y = list.contentY
        // The keyboard stays with its task, or goes to the one that takes its place.
        let at = -1
        for (let i = 0; i < list.count && at < 0; ++i)
            if (list.itemAtIndex(i) && list.itemAtIndex(i).check.activeFocus)
                at = i
        const id = at < 0 ? "" : list.itemAtIndex(at).task.id
        list.model = rows
        list.forceLayout()
        list.contentY = Math.max(0, Math.min(y, list.contentHeight - list.height))
        if (at < 0)
            return
        const now = rows.findIndex(r => r.task.id === id)
        const row = list.itemAtIndex(now >= 0 ? now : Math.min(at, rows.length - 1))
        row ? row.check.forceActiveFocus(Qt.TabFocusReason) : taskInput.forceActiveFocus(Qt.TabFocusReason)
    }

    function submit() {
        if (taskInput.text.trim() === "")
            return
        todo.addItem(taskInput.text)
        taskInput.text = ""
    }

    component Dim: Text {
        color: palette.placeholderText
        font.pixelSize: 11
        font.features: { "tnum": 1 }
        textFormat: Text.PlainText
    }
    component Mark: Kirigami.Icon {
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 12
        opacity: 0.6
        color: palette.windowText
        isMask: true
    }

    Column {
        id: day
        width: todo.wide ? 236 : todo.width
        spacing: 10
        Column {
            visible: todo.wide
            x: 4
            spacing: 1
            Text { text: "My day"; color: palette.windowText; font.pixelSize: 22; font.weight: Font.Bold }
            Dim { objectName: "todoSummary"; text: summary.words; font.pixelSize: 13 }
        }
        Rectangle {
            width: parent.width
            height: todo.wide ? 76 : 58
            radius: 14
            color: palette.base
            border.color: todo.line
            Column {
                id: date
                width: 58
                anchors.verticalCenter: parent.verticalCenter
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(todo.now, "ddd").toUpperCase(); color: palette.accent; font.pixelSize: 10; font.weight: Font.Bold }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: todo.now.getDate(); color: palette.windowText; font.pixelSize: 22; font.weight: Font.Bold }
            }
            Rectangle { x: date.width; anchors.verticalCenter: parent.verticalCenter; width: 1; height: parent.height - 26; color: todo.line }
            Column {
                id: summary
                readonly property string words: todo.open.length === 0 ? "Nothing left to do"
                    : todo.open.length - todo.overdue + " for today" + (todo.overdue ? ", " + todo.overdue + " overdue" : "")
                anchors { left: date.right; leftMargin: 14; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 2
                Text { visible: !todo.wide; text: summary.words; color: palette.windowText; font.pixelSize: 13; font.weight: Font.DemiBold }
                Dim {
                    objectName: "todoNext"
                    width: parent.width
                    text: todo.next ? "Next, at " + L.taskTime(todo.next, todo.hour12) + ": " + todo.next.text : "Nothing with an hour from here on"
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    maximumLineCount: todo.wide ? 3 : 1
                    elide: Text.ElideRight
                }
            }
        }
    }

    ListView {
        id: list
        objectName: "todoList"
        x: todo.wide ? day.width + 20 : 0
        y: todo.wide ? 0 : day.height + 6
        width: todo.width - x
        height: bar.y - 8 - y
        spacing: 6
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Without it every row out of sight is a guess, and so is where the list was.
        cacheBuffer: 4000

        delegate: Column {
            id: row
            required property var modelData
            required property int index
            readonly property var task: modelData.task
            readonly property alias check: check
            readonly property bool late: L.taskLate(task, todo.now)
            readonly property string time: L.taskTime(task, todo.hour12)
            objectName: "todoRow" + index
            width: ListView.view.width

            Item {
                visible: row.modelData.head !== ""
                width: parent.width
                height: 26
                Text {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.head
                    color: row.modelData.head === "Overdue" ? todo.danger : palette.placeholderText
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    visible: row.task.done
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: clearText.implicitWidth + 20
                    height: 22
                    radius: 11
                    color: clearArea.containsMouse ? palette.button : palette.alternateBase
                    Text {
                        id: clearText
                        objectName: row.modelData.head === "Completed" ? "todoClearDone" : ""
                        anchors.centerIn: parent
                        text: "Clear completed"
                        color: palette.windowText
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: todo.clearDone()
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: words.height + 18
                radius: 13
                color: hover.hovered ? palette.alternateBase : palette.base
                border.color: todo.line
                HoverHandler { id: hover }
                MouseArea {
                    objectName: "todoOpen" + row.index
                    anchors.fill: parent
                    enabled: todo.openItem !== null
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: todo.openItem(row.task.id)
                }

                Rectangle {
                    id: check
                    objectName: "todoCheck" + row.index
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 9
                    readonly property int priority: row.task.priority || 1
                    readonly property color tint: ["", palette.placeholderText, "#4180ff", "#ff9f0a", "#ff5d55"][priority]
                    color: row.task.done ? palette.accent : checkArea.containsMouse ? Qt.alpha(tint, 0.3) : priority > 1 ? Qt.alpha(tint, 0.15) : "transparent"
                    border.color: tint
                    border.width: row.task.done ? 0 : 1.6

                    Text {
                        anchors.centerIn: parent
                        text: "✓"
                        color: row.task.done ? palette.highlightedText : palette.windowText
                        font.pixelSize: 11
                        visible: row.task.done || checkArea.containsMouse
                    }
                    MouseArea {
                        id: checkArea
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: todo.setDone(row.task.id, !row.task.done)
                    }
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: row.task.text
                    Accessible.checked: row.task.done
                    Accessible.onPressAction: todo.setDone(row.task.id, !row.task.done)
                    Keys.onPressed: event => { if (L.isPress(event)) todo.setDone(row.task.id, !row.task.done) }
                    Keys.onDeletePressed: todo.removeItem(row.task.id)
                    FocusRing {}
                }

                Column {
                    id: words
                    anchors { left: parent.left; leftMargin: 42; right: parent.right; rightMargin: 38; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Dim {
                        visible: text !== ""
                        width: parent.width
                        text: row.task.place || ""
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                    Text {
                        objectName: "todoText" + row.index
                        width: parent.width - (details.beside ? details.width + 12 : 0)
                        text: row.task.text
                        textFormat: Text.PlainText
                        color: row.task.done ? palette.placeholderText : palette.windowText
                        font.strikeout: row.task.done
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    // Below the text in a popup; at the end of the row where there's room.
                    Item {
                        visible: !details.beside && details.any
                        width: 1
                        height: details.height
                    }
                }
                Row {
                    id: details
                    readonly property bool beside: todo.wide
                    readonly property bool any: !row.task.done && (row.time !== "" || !!row.task.repeats || !!row.task.noted || row.task.subs > 0 || (row.task.labels || []).length > 0)
                    visible: any
                    height: 14
                    spacing: 6
                    x: beside ? parent.width - width - 38 : 42
                    y: beside ? (parent.height - height) / 2 : words.y + words.height - height
                    Mark { visible: !!row.task.repeats; source: "media-playlist-repeat" }
                    Dim { objectName: "todoTime" + row.index; visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; text: row.time; color: row.late ? todo.danger : palette.placeholderText }
                    Mark { visible: row.task.subs > 0; source: "view-task" }
                    Dim { visible: row.task.subs > 0; anchors.verticalCenter: parent.verticalCenter; text: (row.task.subsDone || 0) + "/" + row.task.subs }
                    Mark { visible: !!row.task.noted; source: "document-edit-symbolic" }
                    Repeater {
                        model: row.task.labels || []
                        Dim { required property string modelData; anchors.verticalCenter: parent.verticalCenter; text: "@" + modelData; color: palette.accent }
                    }
                }

                Rectangle {
                    objectName: "todoDelete" + row.index
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    width: 24
                    height: 24
                    radius: 12
                    opacity: hover.hovered ? 1 : 0
                    color: deleteArea.containsMouse ? Qt.alpha(todo.danger, 0.2) : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: deleteArea.containsMouse ? todo.danger : palette.placeholderText
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: deleteArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: todo.removeItem(row.task.id)
                    }
                }
            }
        }
    }
    Text {
        objectName: "todoEmpty"
        visible: todo.items.length === 0
        anchors.centerIn: list
        width: list.width - 40
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: "Nothing to do. Add a task below; the next one shows on the idle pill."
        color: palette.placeholderText
        font.pixelSize: 12
    }

    Rectangle {
        id: bar
        x: list.x
        width: list.width
        height: 42
        anchors.bottom: parent.bottom
        radius: 14
        color: palette.alternateBase
        border.color: taskInput.activeFocus ? palette.accent : todo.line
        border.width: taskInput.activeFocus ? 1.5 : 1

        Text {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "+"
            color: taskInput.activeFocus ? palette.accent : palette.placeholderText
            font.pixelSize: 18
        }
        TextInput {
            id: taskInput
            objectName: "todoInput"
            anchors { left: parent.left; leftMargin: 42; right: parent.right; rightMargin: 44 }
            height: parent.height
            color: palette.windowText
            selectByMouse: true
            clip: true
            font.pixelSize: 13
            verticalAlignment: TextInput.AlignVCenter
            onAccepted: todo.submit()
            activeFocusOnTab: todo.tabStop
            Accessible.name: "Add task"
            TapHandler { onPressedChanged: if (pressed) todo.typingWanted() }
            Text {
                visible: taskInput.text === "" && taskInput.preeditText === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Add task"
                color: palette.placeholderText
                font.pixelSize: 13
            }
        }
        Rectangle {
            objectName: "todoAdd"
            visible: taskInput.text !== ""
            anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
            width: 28
            height: 28
            radius: 14
            color: palette.accent
            Text {
                anchors.centerIn: parent
                text: "↵"
                color: palette.highlightedText
                font.pixelSize: 14
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: todo.submit()
            }
        }
    }
}
