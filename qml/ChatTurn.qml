import QtQuick
import "chat.js" as C

// One question and its answer.
Column {
    id: turn
    required property string question
    required property string answer
    // As in Conversation.turns.
    required property string progress
    required property string problem
    // What ClaudeChat is doing, while this is the one it's on.
    property string stage: ""
    property string claudeIcon: ""
    // Offers to run all the commands of the conversation.
    property bool trustable: true
    readonly property bool busy: progress === "busy"
    // A model of its own, so a new part comes in without making the others again.
    readonly property ListModel parts: ListModel {}
    function split() { C.sync(parts, C.blocks(answer).map(b => ({ code: b.code, body: b.text, language: b.language || "" }))) }
    onAnswerChanged: split()
    // What it ran, or wants to: ClaudeChat.commands as JSON text.
    property string commands: "[]"
    readonly property ListModel steps: ListModel {}
    function list() { C.sync(steps, JSON.parse(commands).map(c => ({ key: c.id, command: c.command, phase: c.state, output: c.output }))) }
    onCommandsChanged: list()
    Component.onCompleted: {
        split()
        list()
    }
    signal allowed(string id, bool yes, bool all)
    signal copyRequested(string text)
    signal linkRequested(string url)
    signal retryRequested()
    // Typing while an answer has the keyboard, for its text to be copied, goes to the question.
    signal typed(string text)
    spacing: 12

    // Words that can be marked and copied.
    component Words: TextEdit {
        readOnly: true
        selectByMouse: true
        wrapMode: TextEdit.Wrap
        color: palette.windowText
        selectionColor: palette.accent
        selectedTextColor: palette.highlightedText
        font.pixelSize: 14
        Keys.onPressed: event => {
            if (event.text.trim() === "" || event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier) || event.key === Qt.Key_Escape)
                return
            turn.typed(event.text)
            event.accepted = true
        }
    }

    Rectangle {
        objectName: "chatQuestion"
        anchors.right: parent.right
        width: Math.min(asked.implicitWidth + 28, turn.width * 0.82)
        height: asked.height + 16
        radius: 17
        color: palette.accent
        // Comes up from where it was typed.
        transformOrigin: Item.BottomRight
        NumberAnimation on scale { from: 0.7; to: 1; duration: Motion.ms(320); easing.type: Easing.OutBack }
        NumberAnimation on opacity { from: 0; to: 1; duration: Motion.ms(180) }
        Text {
            id: asked
            x: 14
            y: 8
            width: turn.width * 0.82 - 28
            text: turn.question
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: palette.highlightedText
            font.pixelSize: 14
        }
    }

    Repeater {
        model: turn.steps
        Rectangle {
            id: step
            required property string key
            required property string command
            required property string phase
            required property string output
            readonly property bool asks: phase === "asks" && turn.busy
            objectName: "chatCommand"
            width: turn.width
            height: inside.height + 24
            radius: 12
            color: palette.alternateBase
            border.width: asks ? 1.5 : 0
            border.color: "#ff9f0a"
            NumberAnimation on opacity { from: 0; to: 1; duration: Motion.ms(240); easing.type: Easing.OutQuad }
            NumberAnimation on scale { from: 0.96; to: 1; duration: Motion.ms(320); easing.type: Easing.OutBack }
            Column {
                id: inside
                x: 14
                y: 12
                width: parent.width - 28
                spacing: 8
                Item {
                    width: parent.width
                    height: 14
                    Text {
                        text: "Terminal"
                        color: palette.placeholderText
                        font.pixelSize: 11
                    }
                    Text {
                        objectName: "chatCommandState"
                        anchors.right: parent.right
                        text: C.commandState(step.phase, turn.busy)
                        color: step.asks ? "#ff9f0a" : step.phase === "done" ? "#30d158" : step.phase === "failed" ? "#ff453a" : palette.placeholderText
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
                Words {
                    objectName: "chatCommandText"
                    width: parent.width
                    textFormat: TextEdit.PlainText
                    text: C.plainCommand(step.command)
                    wrapMode: TextEdit.WrapAnywhere
                    font.family: "monospace"
                    font.pixelSize: 13
                }
                Words {
                    objectName: "chatCommandOutput"
                    visible: step.output !== ""
                    width: parent.width
                    textFormat: TextEdit.PlainText
                    text: C.tail(step.output, 8)
                    wrapMode: TextEdit.WrapAnywhere
                    color: palette.placeholderText
                    font.family: "monospace"
                    font.pixelSize: 12
                }
                Row {
                    visible: step.asks
                    spacing: 8
                    Choice {
                        objectName: "chatRun"
                        text: "Run  Ctrl+↵"
                        main: true
                        onClicked: turn.allowed(step.key, true, false)
                    }
                    Choice {
                        objectName: "chatRunAll"
                        visible: turn.trustable
                        text: "Run all in this conversation"
                        onClicked: turn.allowed(step.key, true, true)
                    }
                    Choice {
                        objectName: "chatRefuse"
                        text: "Don't"
                        onClicked: turn.allowed(step.key, false, false)
                    }
                }
            }
        }
    }

    Repeater {
        model: turn.parts
        Loader {
            id: part
            required property bool code
            required property string body
            required property string language
            width: turn.width
            sourceComponent: code ? codePart : textPart
            NumberAnimation on opacity { from: 0; to: 1; duration: Motion.ms(260); easing.type: Easing.OutQuad }
            Component {
                id: textPart
                Words {
                    objectName: "chatText"
                    width: part.width
                    textFormat: TextEdit.MarkdownText
                    text: C.safe(part.body)
                    onLinkActivated: link => { if (C.opens(link)) turn.linkRequested(link) }
                    HoverHandler { enabled: parent.hoveredLink !== ""; cursorShape: Qt.PointingHandCursor }
                }
            }
            Component {
                id: codePart
                Rectangle {
                    width: part.width
                    height: source.height + 44
                    radius: 12
                    color: palette.alternateBase
                    Text {
                        x: 14
                        y: 10
                        text: part.language || "code"
                        color: palette.placeholderText
                        font.pixelSize: 11
                    }
                    CopyButton {
                        objectName: "chatCopyCode"
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        y: 3
                        onClicked: turn.copyRequested(part.body)
                    }
                    Words {
                        id: source
                        objectName: "chatCode"
                        x: 14
                        y: 32
                        width: parent.width - 28
                        textFormat: TextEdit.PlainText
                        text: part.body
                        wrapMode: TextEdit.WrapAnywhere
                        font.family: "monospace"
                        font.pixelSize: 13
                    }
                }
            }
        }
    }

    Row {
        objectName: "chatStage"
        visible: turn.busy && turn.stage !== "writing" && turn.stage !== "asking"
        spacing: 9
        Sparkle {
            width: 18
            height: 18
            busy: parent.visible
            icon: turn.claudeIcon
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: C.stageText(turn.stage)
            color: palette.placeholderText
            font.pixelSize: 13
            SequentialAnimation on opacity {
                running: turn.busy && !Motion.reduced
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.45; duration: 700; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
            }
        }
    }

    Text {
        objectName: "chatProblem"
        visible: text !== ""
        width: parent.width
        text: turn.progress === "stopped" ? "Stopped." : C.problemText(turn.problem)
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: turn.progress === "failed" ? "#ff9f0a" : palette.placeholderText
        font.pixelSize: 13
    }

    Row {
        visible: !turn.busy
        spacing: 2
        x: -6
        NumberAnimation on opacity { running: !turn.busy; from: 0; to: 1; duration: Motion.ms(300) }
        CopyButton {
            objectName: "chatCopy"
            visible: turn.answer !== ""
            onClicked: turn.copyRequested(turn.answer)
        }
        ControlButton {
            objectName: "chatRetry"
            iconName: "view-refresh"
            iconSize: 15
            iconColor: palette.placeholderText
            visible: turn.progress !== "done"
            onClicked: turn.retryRequested()
        }
    }

    component Choice: Rectangle {
        id: choice
        property alias text: label.text
        property bool main: false
        signal clicked()
        width: label.implicitWidth + 28
        height: 30
        radius: 15
        color: main ? palette.accent : Qt.alpha(palette.windowText, choiceArea.containsMouse ? 0.18 : 0.1)
        scale: choiceArea.pressed ? 0.94 : 1
        Behavior on color { ColorAnimation { duration: Motion.ms(140) } }
        Behavior on scale { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutBack } }
        Text {
            id: label
            anchors.centerIn: parent
            color: choice.main ? palette.highlightedText : palette.windowText
            font.pixelSize: 13
            font.weight: Font.Medium
        }
        MouseArea {
            id: choiceArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: choice.clicked()
        }
    }

    // Shows for a moment that it's done.
    component CopyButton: ControlButton {
        id: copy
        iconName: copied.running ? "dialog-ok-apply" : "edit-copy"
        iconSize: 15
        iconColor: copied.running ? "#30d158" : palette.placeholderText
        onClicked: copied.restart()
        Timer { id: copied; interval: 1400 }
    }
}
