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
    readonly property bool busy: progress === "busy"
    // A model of its own, so a new part comes in without making the others again.
    readonly property ListModel parts: ListModel {}
    function split() {
        const blocks = C.blocks(answer)
        blocks.forEach((b, i) => {
            const part = { code: b.code, body: b.text, language: b.language || "" }
            if (i === parts.count)
                parts.append(part)
            else if (parts.get(i).body !== b.text || parts.get(i).code !== b.code || parts.get(i).language !== part.language)
                parts.set(i, part)
        })
        if (parts.count > blocks.length)
            parts.remove(blocks.length, parts.count - blocks.length)
    }
    onAnswerChanged: split()
    Component.onCompleted: split()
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
        selectedTextColor: "#ffffff"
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
        NumberAnimation on scale { from: 0.7; to: 1; duration: 320; easing.type: Easing.OutBack }
        NumberAnimation on opacity { from: 0; to: 1; duration: 180 }
        Text {
            id: asked
            x: 14
            y: 8
            width: turn.width * 0.82 - 28
            text: turn.question
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: "#ffffff"
            font.pixelSize: 14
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
            NumberAnimation on opacity { from: 0; to: 1; duration: 260; easing.type: Easing.OutQuad }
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
        visible: turn.busy && turn.stage !== "writing"
        spacing: 9
        Sparkle {
            width: 18
            height: 18
            busy: parent.visible
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: C.stageText(turn.stage)
            color: palette.placeholderText
            font.pixelSize: 13
            SequentialAnimation on opacity {
                running: turn.busy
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
        NumberAnimation on opacity { running: !turn.busy; from: 0; to: 1; duration: 300 }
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
