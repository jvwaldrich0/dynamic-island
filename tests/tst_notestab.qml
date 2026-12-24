import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 360

    property var files: ({})
    property int nextId: 1

    Component {
        id: comp
        NotesTab {
            width: 824
            height: 330
            readNote: id => stage.files[id] || ""
            writeNote: (id, text) => { stage.files[id] = text }
            newId: () => "n" + stage.nextId++
        }
    }

    TestCase {
        name: "NotesTab"
        when: windowShown

        function make(notes) {
            stage.files = { g: "Groceries\n- eggs", w: "Wi-Fi\nsticker" }
            stage.nextId = 1
            return createTemporaryObject(comp, stage, {
                notes: notes !== undefined ? notes : [
                    { id: "g", title: "Groceries", preview: "- eggs", modified: Date.now() },
                    { id: "w", title: "Wi-Fi", preview: "sticker", modified: Date.now() - 864e5 * 3 }
                ]
            })
        }

        function test_opens_newest_note() {
            const t = make()
            compare(t.currentId, "g")
            compare(findChild(t, "noteEditor").text, "Groceries\n- eggs")
        }

        function test_typing_saves_after_a_pause() {
            const t = make()
            const editor = findChild(t, "noteEditor")
            editor.forceActiveFocus()
            editor.cursorPosition = editor.length
            keyClick("s")
            compare(findChild(t, "noteStatus").text, "Saving…")
            tryCompare(stage.files, "g", "Groceries\n- eggss")
            tryCompare(findChild(t, "noteStatus"), "text", "Saved")
        }

        function test_switching_note_saves_first() {
            const t = make()
            const editor = findChild(t, "noteEditor")
            editor.forceActiveFocus()
            editor.cursorPosition = editor.length
            keyClick("x")
            mouseClick(findChild(t, "note-w"))
            compare(stage.files.g, "Groceries\n- eggsx")
            compare(editor.text, "Wi-Fi\nsticker")
        }

        function test_new_note() {
            const t = make()
            mouseClick(findChild(t, "noteNew"))
            compare(t.currentId, "n1")
            compare(findChild(t, "noteEditor").text, "")
        }

        function test_no_notes_starts_blank() {
            const t = make([])
            compare(t.currentId, "n1")
            compare(findChild(t, "noteEditor").text, "")
        }

        function test_delete_offers_text_and_opens_next() {
            const t = make()
            compare(t.currentId, "g")
            let deleted = null
            t.deleteRequested.connect((id, text) => deleted = { id: id, text: text })
            mouseClick(findChild(t, "noteDelete"))
            compare(deleted.id, "g")
            compare(deleted.text, "Groceries\n- eggs")
            compare(t.currentId, "w")
        }

        function test_open_in_the_notepad() {
            const t = make()
            const link = findChild(t, "noteOpen")
            compare(link.visible, false)
            t.canOpen = true
            compare(link.visible, true)
            const opened = []
            // what was just typed is in the file before the other program reads it
            t.openRequested.connect(id => opened.push(id, stage.files[id]))
            const editor = findChild(t, "noteEditor")
            editor.forceActiveFocus()
            editor.cursorPosition = editor.length
            keyClick("s")
            mouseClick(link)
            compare(opened, ["g", "Groceries\n- eggss"])
            editor.text = " "
            compare(link.visible, false)
        }

        function test_changed_by_another_program() {
            const t = make()
            const editor = findChild(t, "noteEditor")
            editor.cursorPosition = 3
            stage.files.g = "Groceries\n- tea"
            t.notes = t.notes.slice()
            compare(editor.text, "Groceries\n- tea")
            compare(editor.cursorPosition, 3)
            // being typed in: what is written here stays
            editor.forceActiveFocus()
            keyClick("x")
            stage.files.g = "theirs"
            t.notes = t.notes.slice()
            compare(editor.text, "Groxceries\n- tea")
            tryCompare(stage.files, "g", "Groxceries\n- tea")
            // deleted there: it isn't lost here
            stage.files.g = ""
            t.notes = t.notes.slice()
            compare(editor.text, "Groxceries\n- tea")
        }

        function test_delete_last_note_starts_a_new_one() {
            const t = make([{ id: "g", title: "Groceries", preview: "- eggs", modified: Date.now() }])
            mouseClick(findChild(t, "noteDelete"))
            compare(t.currentId, "n1")
            compare(findChild(t, "noteEditor").text, "")
            compare(findChild(t, "noteDelete").visible, false)
        }
    }
}
