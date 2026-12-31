import QtQuick
import Island

// The text of the sidebar's dictation. The microphone is open from start() until a pause, stop() or the
// sidebar closing, and what it hears is written down on this computer (VoiceInput).
Item {
    id: hub
    // The sidebar is open.
    property bool open: false
    property string text: ""
    property string problem: ""
    property string missing: ""
    readonly property string doing: voice.state
    readonly property real level: voice.level

    function look() { missing = voice.missing() }
    Component.onCompleted: look()
    function start() {
        look()
        problem = ""
        if (open && !missing)
            voice.start()
    }
    function stop() { voice.finish() }
    // Not finish(), which it only hears once it has begun: closed is closed at once.
    onOpenChanged: if (!open) voice.cancel()
    VoiceInput {
        id: voice
        onHeard: words => {
            if (words)
                hub.text += (hub.text && !/\s$/.test(hub.text) ? " " : "") + words
            else
                hub.problem = "Didn't hear anything."
        }
        onFailed: problem => hub.problem = problem
    }
}
