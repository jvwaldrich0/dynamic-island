import QtQuick
import QtQuick.Controls as QQC

// The questions and answers of a Conversation, one below the other.
Flickable {
    id: view
    objectName: "chatList"
    required property var talk
    property string claudeIcon: ""
    // The height it's growing to, or the top would leave for a moment.
    property real room: height
    property int side: 20
    readonly property alias turnsHeight: turns.height
    // Stays at the end while an answer grows, unless scrolled up to read.
    property bool follow: true
    signal copyRequested(string text)
    signal linkRequested(string url)
    // Typed while an answer had the keyboard.
    signal typed(string text)

    contentHeight: turns.height + 8
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    // The mouse marks text; the wheel and the bar scroll.
    acceptedButtons: Qt.NoButton
    readonly property real end: Math.max(0, contentHeight - room)
    onEndChanged: if (follow) contentY = end
    onMovementEnded: follow = contentY >= end - 24
    onContentYChanged: if (scroll.pressed) follow = contentY >= end - 24
    QQC.ScrollBar.vertical: QQC.ScrollBar { id: scroll; policy: view.end > 1 ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }

    Column {
        id: turns
        x: view.side
        width: view.width - 2 * view.side
        spacing: 18
        Repeater {
            model: view.talk.turns
            ChatTurn {
                required property var model
                width: turns.width
                question: model.question
                answer: model.answer
                commands: model.commands
                claudeIcon: view.claudeIcon
                trustable: !view.talk.spoken
                onAllowed: (id, yes, all) => view.talk.allow(id, yes, all)
                progress: model.state
                problem: model.problem
                stage: busy && view.talk.source ? view.talk.source.stage : ""
                onCopyRequested: text => view.copyRequested(text)
                onLinkRequested: url => view.linkRequested(url)
                onRetryRequested: view.talk.retry()
                onTyped: text => view.typed(text)
            }
        }
    }
}
