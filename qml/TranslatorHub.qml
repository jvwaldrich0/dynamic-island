import QtQuick
import "translate.js" as T

// The translator's text and what came of it, kept while its sidebar is closed. Nothing is sent before
// translate().
QtObject {
    id: hub
    // ProviderSetup.
    required property var setup
    // The part's options, and how to change one.
    required property var options
    signal optionPicked(string key, string value)
    readonly property string from: options.from
    readonly property string to: T.target(options.to, Qt.locale().name)

    property string text: ""
    property string result: ""
    property string problem: ""
    property var reply: null
    readonly property bool busy: reply !== null
    readonly property string missing: setup.service.missing

    function translate() {
        stop()
        result = ""
        problem = ""
        if (text.trim() === "")
            return
        if (text.length > T.MOST) {
            problem = "That's too long: up to " + T.MOST + " letters at a time."
            return
        }
        reply = setup.service.once(T.wrap(text), T.instructions(from, to))
    }
    function stop() {
        const was = reply
        reply = null
        if (was)
            was.stop()
    }
    // The other way round, with the translation as the text.
    function swap() {
        if (!from)
            return
        stop()
        const was = to
        optionPicked("to", from)
        optionPicked("from", was)
        if (result)
            text = result
        result = ""
        problem = ""
    }
    // From another part, to be looked at before it's sent.
    function take(words) {
        stop()
        text = words
        result = ""
        problem = ""
    }
    readonly property string who: setup.who
    onWhoChanged: stop()
    readonly property Connections listener: Connections {
        target: hub.reply
        function onTextChanged() { hub.result = T.clean(hub.reply.text) }
        function onFinished(problem) {
            hub.result = T.clean(hub.reply.text)
            hub.problem = problem
            hub.reply = null
        }
    }
    Component.onDestruction: stop()
}
