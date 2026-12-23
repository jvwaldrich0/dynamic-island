import QtQuick
import "chat.js" as C

// The questions asked from the search and their answers, and whether the window with them is open.
// It lasts until it's closed; nothing of it is saved.
QtObject {
    id: talk
    // ClaudeChat.
    property var source: null
    // "" for none, "open", or "small" while it waits in the island.
    property string shown: ""
    // It stays in front when another window is picked, instead of going into the island.
    property bool pinned: false
    // An answer came in while it was in the island.
    property bool unseen: false
    // Something was said instead of typed, and may have been misheard: every command that changes
    // something is asked about on its own.
    property bool spoken: false
    readonly property bool busy: source !== null && source.busy
    // For the island: "" for no mark, else "asks" (to run a command), "busy", "new" or "idle".
    readonly property string mark: shown !== "small" ? "" : busy ? source.stage === "asking" ? "asks" : "busy" : unseen ? "new" : "idle"

    // commands is ClaudeChat.commands as JSON text.
    // { question, answer, commands, state, problem }: state is "busy", "done", "stopped" or "failed".
    readonly property ListModel turns: ListModel {}

    function list() {
        const all = []
        for (let i = 0; i < turns.count; ++i)
            all.push(turns.get(i))
        return all
    }
    function setLast(values) {
        if (turns.count)
            turns.set(turns.count - 1, values)
    }

    function ask(question, aloud = false) {
        const text = question.trim()
        if (!text || !source)
            return
        stop()
        if (aloud) {
            spoken = true
            source.trusted = false
        }
        const earlier = C.earlier(list())
        turns.append({ question: text, answer: "", commands: "[]", state: "busy", problem: "" })
        shown = "open"
        source.ask(text, earlier)
    }
    // The last question again, after it failed or was stopped.
    function retry() {
        if (busy || !turns.count)
            return
        const question = turns.get(turns.count - 1).question
        turns.remove(turns.count - 1)
        ask(question)
    }
    function stop() {
        if (!busy)
            return
        source.stop()
        setLast({ state: "stopped" })
    }
    // Runs a command that asks, or doesn't; all is every later one of this conversation too.
    function allow(id, yes, all) {
        const trust = all && !spoken
        if (trust)
            source.trusted = true
        source.allow(id, yes)
        if (trust)
            source.commands.filter(c => c.state === "asks").forEach(c => source.allow(c.id, true))
    }
    function minimise() { if (shown === "open") shown = "small" }
    function restore() { if (shown === "small") shown = "open" }
    function close() {
        if (source) {
            source.stop()
            source.trusted = false
        }
        shown = ""
        pinned = false
        spoken = false
        turns.clear()
    }
    onShownChanged: unseen = false

    readonly property Connections listener: Connections {
        target: talk.source
        function onAnswerChanged() { if (talk.busy) talk.setLast({ answer: talk.source.answer }) }
        function onCommandsChanged() { if (talk.busy) talk.setLast({ commands: JSON.stringify(talk.source.commands) }) }
        function onFinished(problem) {
            talk.setLast({ answer: talk.source.answer, state: problem ? "failed" : "done", problem: problem })
            talk.unseen = talk.shown === "small"
        }
    }
}
