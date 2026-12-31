import QtQuick
import "chat.js" as C

// Assistant as a Conversation asks it: like ClaudeChat, but the whole conversation goes along each time.
QtObject {
    id: source
    required property var service
    // Conversation.list().
    property var turns: () => []
    property var reply: null
    readonly property bool busy: reply !== null
    readonly property string stage: reply ? reply.stage : ""
    property string answer: ""
    readonly property string model: service ? service.model : ""
    // It never runs any.
    readonly property var commands: []
    property bool trusted: false
    signal finished(string problem)

    function ask(question) {
        stop()
        answer = ""
        reply = service.ask(C.messages(turns(), question))
    }
    function stop() {
        const was = reply
        reply = null
        if (was)
            was.stop()
    }
    readonly property Connections listener: Connections {
        target: source.reply
        function onTextChanged() { source.answer = source.reply.text }
        function onFinished(problem) {
            source.answer = source.reply.text
            source.reply = null
            source.finished(problem)
        }
    }
}
