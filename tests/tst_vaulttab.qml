import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 360

    property var log: []

    // A stand-in for VaultLink.
    Component {
        id: fake
        QtObject {
            property bool available: true
            property bool running: true
            property bool open: true
            property bool allowed: true
            property string name: "Home"
            property string query: ""
            property bool looking: false
            property int left: 0
            property bool copies: true
            property var entries: [{ id: "a", title: "Bank", username: "ana", place: "Money", password: true, code: true },
                                   { id: "b", title: "Door", username: "", place: "", password: false, code: false },
                                   { id: "c", title: "Mail", username: "ana@example.org", place: "", password: true, code: false }]
            signal copied(string what, bool ok)
            signal cleared()
            function copy(id, what) { stage.log.push("copy:" + id + ":" + what); copied(what, copies) }
            function lock() { stage.log.push("lock"); open = false }
            function show(page) { stage.log.push("show:" + page) }
        }
    }
    Component { id: comp; VaultTab { width: 824; height: 334; onCloseRequested: stage.log.push("close") } }

    TestCase {
        name: "VaultTab"
        when: windowShown

        function make(what) {
            stage.log = []
            const source = createTemporaryObject(fake, stage, what || {})
            const tab = createTemporaryObject(comp, stage, { source: source })
            tab.focusSearch()
            return tab
        }

        function test_says_what_is_missing() {
            const t = make({ running: false, open: false, allowed: false })
            compare(findChild(t, "vaultWhy").text, "Waldrich KeePass isn't open.")
            verify(!findChild(t, "vaultList").visible)
            mouseClick(findChild(t, "vaultOpen"))
            compare(stage.log, ["show:", "close"])
            t.source.running = true
            compare(findChild(t, "vaultWhy").text, "The vault is locked.")
            stage.log = []
            mouseClick(findChild(t, "vaultOpen"))
            compare(stage.log, ["show:", "close"])
            t.source.open = true
            stage.log = []
            mouseClick(findChild(t, "vaultOpen"))
            compare(stage.log, ["show:island", "close"])
            t.source.allowed = true
            verify(findChild(t, "vaultList").visible)
            verify(!findChild(t, "vaultOpen").visible)
        }

        function test_types_and_copies_with_enter() {
            const t = make()
            keyClick(Qt.Key_B)
            compare(t.source.query, "b")
            verify(t.typing)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Return)
            compare(stage.log, ["copy:c:password", "close"])
            // Without a password there's nothing to copy.
            stage.log = []
            keyClick(Qt.Key_Up)
            keyClick(Qt.Key_Return)
            compare(stage.log, [])
            compare(findChild(t, "vaultStatus").text, "Door has no password")
        }

        function test_enter_waits_for_the_answer() {
            const t = make({ looking: true })
            keyClick(Qt.Key_Return)
            compare(stage.log, [])
            t.source.entries = [t.source.entries[2]]
            t.source.looking = false
            compare(stage.log, ["copy:c:password", "close"])
        }

        function test_buttons_and_what_it_says() {
            const t = make()
            const said = findChild(t, "vaultStatus")
            verify(findChild(t, "vaultCopy-code0") !== null)
            verify(findChild(t, "vaultCopy-password1") === null && findChild(t, "vaultCopy-username1") === null)
            t.source.left = 15
            mouseClick(findChild(t, "vaultCopy-username0"))
            compare(stage.log, ["copy:a:username"])
            compare(said.text, "Username copied. The clipboard is cleared in 15 s")
            t.source.left = 0
            t.source.cleared()
            compare(said.text, "Clipboard cleared")
            t.source.copies = false
            mouseClick(findChild(t, "vaultRow2"), 40, 20)
            compare(stage.log[1], "copy:c:password")
            compare(said.text, "Waldrich KeePass didn't copy it")
        }

        function test_nothing_stays_after_a_lock() {
            const t = make()
            keyClick(Qt.Key_B)
            mouseClick(findChild(t, "vaultLock"))
            compare(stage.log, ["lock"])
            compare(t.source.query, "")
            compare(findChild(t, "vaultList").count, 0)
        }

        function test_nothing_found() {
            const t = make({ entries: [] })
            verify(findChild(t, "vaultEmpty").text.startsWith("Type a name"))
            keyClick(Qt.Key_X)
            compare(findChild(t, "vaultEmpty").text, "Nothing found.")
        }
    }
}
