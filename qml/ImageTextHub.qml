import QtQuick
import Island

// The text that was read in a picture, kept while its sidebar is closed: it is while a part of the screen is
// being picked.
Item {
    id: hub
    // The part's options.
    required property var options
    property string text: ""
    property string problem: ""
    readonly property string missing: reader.missing
    readonly property string doing: reader.state
    readonly property var languages: reader.languages
    readonly property var reads: reader.reads
    // A file is held over the part.
    property bool dropping: false
    // The sidebar is in the way, and wanted again.
    signal hiding()
    signal showing()

    function look() { reader.look() }
    function begin() {
        text = ""
        problem = ""
    }
    function fromScreen() { begin(); reader.fromScreen() }
    function fromClipboard() { begin(); reader.fromClipboard() }
    function fromFile(url) { begin(); reader.fromFile(url) }
    function cancel() { reader.cancel() }
    ImageText {
        id: reader
        chosen: hub.options.languages
        onHiding: hub.hiding()
        onPicked: hub.showing()
        onRead: words => {
            hub.text = words
            hub.problem = words ? "" : "There are no words in it that could be read."
        }
        onFailed: problem => hub.problem = problem
    }
}
