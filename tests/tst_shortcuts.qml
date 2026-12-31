import QtQuick
import QtTest
import "../qml"
import "../qml/shortcuts.js" as K

Item {
    id: stage
    width: 400
    height: 300
    property var calls: []

    // ShortcutList, that only says what it was asked.
    component FakeList: QtObject {
        property var rows: []
        property string state: "ready"
        property string recording: ""
        property string pressed: ""
        property var question: ({})
        property string problem: ""
        property string changeText: ""
        function load() { stage.calls.push("load") }
        function record(id, index, window) { stage.calls.push("record " + id + " " + index + " " + (window !== null)); recording = id }
        function removeKeys(id, index) { stage.calls.push("remove " + id + " " + index) }
        function reset(id) { stage.calls.push("reset " + id) }
        function answer(yes) { stage.calls.push("answer " + yes); question = {} }
        function undo() { stage.calls.push("undo"); changeText = "" }
    }
    Component { id: listComp; FakeList {} }
    Component { id: winComp; ShortcutsWindow { visible: true } }

    TestCase {
        name: "Shortcuts"
        when: windowShown

        function init() {
            failOnWarning(/TypeError|ReferenceError|Binding loop/)
            stage.calls = []
        }
        function one(id, app, name, keys, more) {
            return Object.assign({ id: id, app: app, component: app, icon: "", name: name, keys: keys, texts: keys, defaults: "", changed: false }, more || {})
        }
        readonly property var some: [one("files", "Files", "Open Files", ["Meta+E"]), one("end", "KWin", "Go to the end", ["Meta+End"]), one("over", "KWin", "Show the overview", ["Meta+W", "Meta+O"], { changed: true }),
                                     one("close", "KWin", "Close the window", ["Alt+F4"]), one("none", "KWin", "Move it", []), one("shot", "Spectacle", "Captura de ecrã", ["Print", "Meta+Shift+E"])]
        function names(query) { return K.find(some, query).map(r => r.header !== undefined ? "#" + r.header : r.row.id) }

        function test_finding() {
            compare(names(""), ["#Files", "files", "#KWin", "end", "over", "close", "none", "#Spectacle", "shot"])
            compare(names("window"), ["#KWin", "close"])
            compare(names("kwin over"), ["#KWin", "over"])
            compare(names("ecra"), ["#Spectacle", "shot"])
            compare(names("zzz"), [])
            // The very keys first, then those that go on from there.
            compare(names("meta+e"), ["#Files", "files", "#KWin", "end", "#Spectacle", "shot"])
            compare(names("Super + E"), names("meta+e"))
            compare(names("shift+meta+e"), ["#Spectacle", "shot"])
            compare(names("alt"), ["#KWin", "close"])
            compare(names("print"), ["#Spectacle", "shot"])
            compare(names("f4"), ["#KWin", "close"])
            compare(names("meta+"), ["#Files", "files", "#KWin", "end", "over", "#Spectacle", "shot"])
        }
        function test_keys_as_text() {
            compare(K.parts("Ctrl+Meta+X"), { mods: "ctrl meta", key: "x" })
            compare(K.parts("Meta++"), { mods: "meta", key: "plus" })
            compare(K.parts("+"), { mods: "", key: "plus" })
            compare(K.parts("Win+Enter"), K.parts("Meta+Return"))
            compare(K.parts("ctrl+escape"), K.parts("Ctrl+Esc"))
        }

        function make(rows) {
            const list = createTemporaryObject(listComp, stage, { rows: rows || some })
            const win = createTemporaryObject(winComp, stage, { list: list })
            const search = findChild(win.contentItem, "shortcutSearch")
            win.requestActivate()
            tryCompare(win, "active", true)
            tryCompare(search, "activeFocus", true)
            compare(stage.calls, ["load"])
            stage.calls = []
            return { list, win, search, picked: () => win.picked && win.picked.id }
        }
        function test_with_the_keyboard_alone() {
            const { list, win, search, picked } = make()
            compare(picked(), "files")
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Down)
            compare(picked(), "over")
            // Enter changes the first of its keys, and with Tab another, one more, or back to the first ones.
            keyClick(Qt.Key_Return)
            compare(stage.calls.pop(), "record over 0 true")
            list.recording = ""
            const seen = []
            for (let i = 0; i < 5; ++i) {
                keyClick(Qt.Key_Tab)
                keyClick(Qt.Key_Return)
                seen.push(stage.calls.pop())
                list.recording = ""
            }
            compare(seen, ["record over 0 true", "record over 1 true", "record over -1 true", "reset over", "record over 0 true"])
            // The last was the row itself again: Delete is only for keys that were gone to.
            keyClick(Qt.Key_Delete)
            compare(stage.calls, [])
            keyClick(Qt.Key_Tab)
            keyClick(Qt.Key_Tab)
            keyClick(Qt.Key_Delete)
            compare(stage.calls, ["remove over 1"])
            // Back on the row, so that a hasty Enter does nothing else.
            compare(win.stop, -1)
            // One without keys gets its first.
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Down)
            compare(picked(), "none")
            keyClick(Qt.Key_Enter)
            compare(stage.calls[1], "record none -1 true")
        }
        function test_it_stays_on_the_picked_one() {
            const { list, search, picked } = make()
            for (const c of "close")
                keyClick(c)
            compare(search.text, "close")
            compare(picked(), "close")
            // Changed meanwhile, and in another place.
            list.rows = [one("new", "A", "Close it all", ["Meta+Q"])].concat(some)
            compare(picked(), "close")
        }
        function test_nothing_is_taken_without_a_yes() {
            const { list, win, search } = make()
            list.question = { id: "files", text: "Meta+E is “Files” in Files." }
            const keep = findChild(win.contentItem, "shortcutKeep"), take = findChild(win.contentItem, "shortcutTake")
            tryCompare(keep, "activeFocus", true)
            compare(findChild(win.contentItem, "shortcutMessage").text, list.question.text)
            keyClick(Qt.Key_Return)
            compare(stage.calls, ["answer false"])
            tryCompare(search, "activeFocus", true)
            list.question = { id: "files", text: "again" }
            tryCompare(keep, "activeFocus", true)
            keyClick(Qt.Key_Escape)
            compare(stage.calls, ["answer false", "answer false"])
            verify(win.visible)
            list.question = { id: "files", text: "again" }
            tryCompare(keep, "activeFocus", true)
            keyClick(Qt.Key_Right)
            keyClick(Qt.Key_Return)
            compare(stage.calls[2], "answer true")
        }
        function test_undo_and_close() {
            const { list, win } = make()
            const bar = findChild(win.contentItem, "shortcutBar")
            verify(!bar.visible)
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(stage.calls, [])
            list.changeText = "Files is now on Meta+E"
            verify(bar.visible)
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(stage.calls, ["undo"])
            keyClick(Qt.Key_Escape)
            verify(!win.visible)
        }
        function test_fixed_ones_cant_be_changed() {
            const { list, win, picked } = make([])
            verify(win.found.length > 3 && win.picked.fixed)
            keyClick(Qt.Key_Tab)
            compare(win.stop, -1)
            keyClick(Qt.Key_Return)
            compare(stage.calls, [])
        }
    }
}
