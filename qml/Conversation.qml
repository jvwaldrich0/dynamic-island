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
    readonly property bool busy: source !== null && source.busy
    // For the island: "" for no mark, else "busy", "new" or "idle".
    readonly property string mark: shown !== "small" ? "" : busy ? "busy" : unseen ? "new" : "idle"

    // { question, answer, state, problem }: state is "busy", "done", "stopped" or "failed".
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

    function ask(question) {
        const text = question.trim()
        if (!text || !source)
            return
        stop()
        const earlier = C.earlier(list())
        turns.append({ question: text, answer: "", state: "busy", problem: "" })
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
    function minimise() { if (shown === "open") shown = "small" }
    function restore() { if (shown === "small") shown = "open" }
    function close() {
        if (source)
            source.stop()
        shown = ""
        pinned = false
        turns.clear()
    }
    onShownChanged: unseen = false

    readonly property Connections listener: Connections {
        target: talk.source
        function onAnswerChanged() { if (talk.busy) talk.setLast({ answer: talk.source.answer }) }
        function onFinished(problem) {
            talk.setLast({ answer: talk.source.answer, state: problem ? "failed" : "done", problem: problem })
            talk.unseen = talk.shown === "small"
        }
    }
}
