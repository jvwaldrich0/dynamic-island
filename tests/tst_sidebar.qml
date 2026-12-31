import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/addons.js" as A
import "../qml/logic.js" as L
import "../qml/sidebar.js" as S

Item {
    id: stage
    width: 1000
    height: 900

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-sidebar-test-" + Date.now()
    property int count: 0
    property var log: []

    component Store: QtObject {
        property var items: [{ id: "a", text: "Buy milk", done: false }, { id: "b", text: "Call Ana", done: false }]
        property bool linked: false
        function add(text) { items = items.concat([{ id: "n" + items.length, text: text, done: false }]) }
        function setDone(id, done) { items = items.map(t => t.id === id ? Object.assign({}, t, { done: done }) : t) }
        function remove(id) {
            const taken = { item: items.find(t => t.id === id), at: items.findIndex(t => t.id === id) }
            items = items.filter(t => t.id !== id)
            return taken
        }
        function restore(taken) { items = items.slice(0, taken.at).concat([taken.item], items.slice(taken.at)) }
        function clearDone() { items = items.filter(t => !t.done) }
    }
    component Log: NotificationHistory {
        settings: ({ save: true, system: true, apps: true, others: true, off: [], days: 7 })
        items: ["One", "Two", "Three"].map((t, i) => ({ id: "n" + i, key: "mail" + i, app: "Mail " + i, icon: "", title: t, body: "", time: Date.now() - i * 60000, desktopEntry: "mail", origin: "" }))
        onItemsEdited: next => items = next
    }
    Component { id: prefsComp; Prefs {} }
    component Source: Island {
        systemControls: false
        todos: Store {}
        history: Log {}
        timer: TimerModel {}
        onNotificationClicked: entry => stage.log.push("opened " + entry)
        onNotificationsLeft: stage.log.push("left")
    }
    // With the island, so that they go together, as in the app.
    Component { id: panelComp; Item { property alias panel: panel; Source { id: source } SidebarPanel { id: panel; island: source; width: 420; height: 900; x: 580; parts: S.parse("", "right") } } }
    Component { id: sidebarsComp; Item { property alias sidebars: sidebars; property var settings; Source { id: source } Sidebars { id: sidebars; prefs: parent.settings; island: source; window: Qt.resolvedUrl("stubs/SidebarWindow.qml") } } }
    Component { id: winComp; SettingsWindow { visible: true; height: 1600 } }
    Component { id: barComp; AddonBar { width: 1000; height: 700; islandRect: Qt.rect(400, 0, 200, 32) } }
    SignalSpy { id: spy }

    TestCase {
        id: tc
        name: "Sidebar"
        when: windowShown

        function init() {
            stage.log = []
            failOnWarning(/ReferenceError|TypeError|Binding loop/)
        }
        function cleanup() { Motion.asked = false }
        function ids(list) { return list.map(p => p.id) }
        // Not a temporary one: what uses it has to go first.
        function prefs() { return prefsComp.createObject(stage, { location: stage.file + "-" + ++stage.count }) }
        function panel(props) {
            const p = createTemporaryObject(panelComp, stage).panel
            Object.assign(p, props || {})
            p.open = true
            tryCompare(p, "grown", 1)
            return p
        }

        // --- The list ---

        function test_what_a_side_starts_with() {
            for (const text of ["", "nonsense", "{}", "null"]) {
                compare(ids(S.parse(text, "right")), S.PARTS.filter(p => !p.sides).map(p => p.id))
                verify(S.parse(text, "right").every(p => p.on))
                compare(ids(S.parse(text, "left").filter(p => p.on)), ["calendar", "todo"])
            }
            // Chosen, even if that is nothing.
            verify(S.parse("[]", "right").every(p => !p.on))
        }
        function test_saved_order_and_options_are_kept() {
            const list = S.parse(JSON.stringify([
                { id: "timer", on: true }, { id: "from-the-future", on: true }, null, { id: "todo", on: false, options: { height: 500, other: 1 } },
                { id: "quick", on: true, options: { hidden: "all" } }, { id: "timer", on: false }
            ]), "right")
            compare(ids(list), ["timer", "todo", "quick", "notifications", "calendar"])
            compare(list.map(p => p.on), [true, false, true, false, false])
            compare(list[1].options, { height: 500 })
            // One of the wrong kind takes the default.
            compare(list[2].options, { hidden: [] })
            compare(ids(S.parse(JSON.stringify(list), "right")), ids(list))
        }
        function test_parts_for_one_side_only() {
            const parts = [{ id: "chat", name: "Chat", sides: ["left"], options: {} }, { id: "timer", name: "Timer", options: {} }]
            compare(ids(S.parse("", "left", parts)), ["chat", "timer"])
            compare(ids(S.parse('[{"id":"chat","on":true}]', "right", parts)), ["timer"])
        }
        function test_moving_a_part() {
            const list = S.parse("", "right")
            compare(ids(S.moved(list, "timer", 0)), ["timer", "quick", "notifications", "calendar", "todo"])
            compare(ids(S.moved(list, "quick", 2)), ["notifications", "calendar", "quick", "todo", "timer"])
            compare(ids(S.moved(list, "quick", 99)), ["notifications", "calendar", "todo", "timer", "quick"])
            compare(ids(S.moved(list, "calendar", 2)), ids(list))
        }
        function test_where_the_cards_go() {
            const list = S.parse("", "right")
            const l = S.arrange(list, "", 0)
            list.forEach((p, i) => compare(S.dropAt(list, l.tops[p.id] + S.CARD.h / 2), i))
            compare(S.dropAt(list, -80), 0)
            compare(S.dropAt(list, 9999), list.length - 1)
            const open = S.arrange(list, "notifications", 60)
            compare(open.tops.notifications, l.tops.notifications)
            compare(open.tops.calendar, l.tops.calendar + 60)
        }
        function test_the_outline() {
            const at = props => S.outline(Object.assign({ side: "right", look: "notch", room: 408, width: 380, height: 500, top: 8, grown: 1 }, props))
            compare(at(), { x: 28, y: 8, w: 380, h: 500 })
            compare(at({ side: "left" }).x, 0)
            // Joined to the edge, it swings past its place without letting go of it.
            const over = at({ grown: 1.05 })
            compare(over.x + over.w, 408)
            verify(over.w > 380 && over.x > 0)
            compare(at({ side: "left", grown: 1.05 }).x, 0)
            // Floating, it moves as it is.
            compare(at({ look: "pill", room: 414 }), { x: 28, y: 8, w: 380, h: 500 })
            compare(at({ look: "pill", side: "left" }).x, L.FLOAT_GAP)
            compare(at({ look: "pill", room: 414, grown: 0 }).x, 414)
            for (const look of ["notch", "rect"])
                compare(at({ look: look, grown: 0 }).w, 0)
        }

        // --- The settings ---

        Component {
            id: oldComp
            Settings {
                category: "addons"
                property string place
                property string list
            }
        }
        function test_a_file_from_before() {
            const location = stage.file + "-old"
            const list = JSON.stringify([{ id: "tray", on: true, side: "left" }, { id: "date", on: true, side: "right" }])
            const old = oldComp.createObject(stage, { location: location })
            old.place = "edges"
            old.list = list
            old.sync()
            old.destroy()
            wait(50)
            prefsComp.createObject(stage, { location: location }).destroy()
            wait(700)
            const p = createTemporaryObject(prefsComp, stage, { location: location })
            compare([p.addons.place, p.addons.list], ["edges", list])
            compare([p.sidebars.left, p.sidebars.right, p.sidebars.leftEdge, p.sidebars.rightEdge], [false, false, false, false])
            const addons = A.parse(p.addons.list)
            compare(A.used(addons, "left").concat(A.used(addons, "right")).map(a => a.id), ["tray", "date"])
        }
        function test_the_settings_page() {
            const p = prefs()
            const win = createTemporaryObject(winComp, stage, { prefs: p })
            win.page = win.pages.findIndex(q => q.label === "Sidebars")
            compare(win.pages.findIndex(q => q.label === "Sidebars"), win.pages.findIndex(q => q.label === "Addons") + 1)
            waitForRendering(win.contentItem)
            const find = name => findChild(win.contentItem, name)
            verify(!find("parts-right") && !find("sidebarEdge-right"))
            mouseClick(find("sidebarOn-right"))
            verify(p.sidebars.right && !p.sidebars.left)
            // Its block comes with it.
            verify(A.isOn(A.parse(p.addons.list), "sidebarRight"))
            const board = find("parts-right")
            verify(board.visible && !find("parts-left"))
            tryCompare(board, "settled", true)
            const saved = () => S.parse(p.sidebars.rightParts, "right")

            // By dragging: the timer to the top.
            const drag = findChild(board, "partDrag-timer")
            mousePress(drag, 100, 20)
            for (let y = 20; y >= -190; y -= 15)
                mouseMove(drag, 100, 20 + (y - 20) - (findChild(board, "partCard-timer").y - 4 * S.CARD.pitch))
            compare(board.held, "timer")
            mouseRelease(drag, 100, 20)
            compare(ids(saved()), ["timer", "quick", "notifications", "calendar", "todo"])

            // With the keyboard.
            const card = findChild(board, "partCard-timer")
            card.forceActiveFocus()
            keyClick(Qt.Key_Down)
            compare(ids(saved()), ["quick", "timer", "notifications", "calendar", "todo"])
            keyClick(Qt.Key_Space)
            verify(!saved().find(q => q.id === "timer").on)
            // On and off with its switch, once the cards are still.
            wait(250)
            mouseClick(findChild(board, "partOn-timer"))
            verify(saved().find(q => q.id === "timer").on)
            mouseClick(findChild(board, "partOn-todo"))
            compare(saved().filter(q => q.on).map(q => q.id), ["quick", "timer", "notifications", "calendar"])

            // The options of one.
            verify(!findChild(board, "partMore-timer").visible)
            mouseClick(findChild(board, "partMore-calendar"))
            // The cards below make room first.
            wait(250)
            const next = findChild(board, "partNext")
            verify(next && next.checked)
            mouseClick(next)
            compare(saved().find(q => q.id === "calendar").options.next, false)
            mouseClick(findChild(board, "partMore-quick"))
            wait(250)
            mouseClick(findChild(board, "partButton-lock"))
            compare(saved().find(q => q.id === "quick").options.hidden, ["lock"])
            compare(ids(saved()), ["quick", "timer", "notifications", "calendar", "todo"])

            mouseClick(find("sidebarEdge-right"))
            verify(p.sidebars.rightEdge)
            // Without the block it can still be opened by the others.
            mouseClick(find("sidebarBlock-right"))
            verify(p.sidebars.right && !A.isOn(A.parse(p.addons.list), "sidebarRight"))
            mouseClick(find("sidebarOn-right"))
            verify(!p.sidebars.right && !find("parts-right"))
            p.reset()
            compare(p.sidebars.rightParts, "")
        }
        function test_its_block_turns_it_on() {
            const p = prefs()
            const win = createTemporaryObject(winComp, stage, { prefs: p })
            win.page = win.pages.findIndex(q => q.label === "Addons")
            findChild(win.contentItem, "arranger").use("sidebarLeft")
            verify(p.sidebars.left && !p.sidebars.right)
        }

        // --- The panel ---

        function test_the_parts_in_order_and_only_those_on() {
            const p = panel({ parts: S.parse(JSON.stringify([{ id: "timer", on: true }, { id: "todo", on: true }, { id: "notifications", on: false }]), "right") })
            verify(findChild(p, "part-timer").y < findChild(p, "part-todo").y)
            verify(!findChild(p, "part-notifications") && !findChild(p, "part-calendar"))
            // Without a history there is nothing to show.
            p.parts = S.parse("", "right")
            verify(findChild(p, "part-notifications"))
            p.island.history.settings = Object.assign({}, p.island.history.settings, { save: false })
            verify(!findChild(p, "part-notifications"))
            p.parts = S.parse("[]", "right")
            verify(findChild(p, "sidebarEmpty").visible)
        }
        function test_an_option_builds_nothing_again() {
            const p = panel()
            const before = findChild(p, "part-calendar")
            verify(findChild(p, "sidebarNext").visible)
            p.parts = A.setOption(p.parts, "calendar", "next", false)
            compare(findChild(p, "part-calendar"), before)
            verify(!findChild(p, "sidebarNext").visible)
        }
        function test_looks_data() {
            return [{ tag: "notch", ear: 8, topR: 0, r: 22 }, { tag: "pill", ear: 0, topR: 22, r: 22 },
                    { tag: "rect", ear: 0, topR: 0, r: L.RECT_RADIUS }]
        }
        function test_looks(d) {
            for (const side of ["left", "right"]) {
                const p = panel({ side: side, look: d.tag })
                tryCompare(p.shape, "ear", d.ear)
                compare([p.shape.topRadius, p.shape.radius, p.shape.side], [d.topR, d.r, side])
                // Once it has come to rest.
                tryVerify(() => (side === "left" ? p.shape.rect.x : p.width - p.shape.rect.x - p.shape.rect.width) === (d.tag === "pill" ? L.FLOAT_GAP : 0))
                const r = p.shape.rect
                verify(r.y >= S.GAP && r.y + r.height <= p.height - S.GAP)
            }
        }
        function test_colours_and_motion_of_the_island() {
            Motion.asked = true
            const p = createTemporaryObject(panelComp, stage).panel
            p.open = true
            compare(p.grown, 1)
            p.open = false
            compare(p.grown, 0)
            const fill = findChild(p, "sidebarShape")
            p.island.fillOpacity = 0.6
            p.island.lightTheme = true
            compare(p.palette.window, Qt.color(L.themeColors(true, "").window))
            fuzzyCompare(fill.fill.a, 0.6, 0.01)
            fuzzyCompare(fill.fill.r, p.palette.window.r, 0.01)
            p.island.highContrast = true
            compare(p.palette.placeholderText, Qt.color(L.themeColors(true, "", true).placeholderText))
        }
        function test_a_low_screen_scrolls() {
            const p = panel({ height: 420 })
            const flick = findChild(p, "sidebarFlick")
            verify(flick.interactive)
            compare(p.shape.rect.height, 420 - 2 * S.GAP)
            // Tab goes over everything, and what has the keyboard is in view.
            p.forceActiveFocus()
            let lowest = 0
            for (let i = 0; i < 40; ++i) {
                keyClick(Qt.Key_Tab)
                const it = p.Window.activeFocusItem
                const y = it.mapToItem(p, 0, 0).y
                verify(y >= -1 && y + Math.min(it.height, 100) <= p.height + 1, "stop " + i + " at " + y)
                lowest = Math.max(lowest, flick.contentY)
            }
            verify(lowest > 0)
            // With room for all of it, it's as tall as that.
            p.height = 3000
            tryCompare(flick, "interactive", false)
            tryVerify(() => p.shape.rect.height > 900 && p.shape.rect.height < 2000)
        }
        function test_with_the_keyboard_only() {
            const p = panel({ parts: S.parse('[{"id":"calendar","on":true},{"id":"todo","on":true}]', "right") })
            p.forceActiveFocus()
            const next = name => { for (let i = 0; i < 30; ++i) { keyClick(Qt.Key_Tab); if (p.Window.activeFocusItem.objectName === name) return true } return false }
            verify(next("todoCheck0"))
            keyClick(Qt.Key_Space)
            verify(p.island.todos.items[0].done)
            verify(next("todoInput"))
            keyClick(Qt.Key_X)
            keyClick(Qt.Key_Return)
            compare(p.island.todos.items.length, 3)
            // The days are one stop, and the arrows walk over them.
            const month = findChild(p, "part-calendar").children[1].item.children[0]
            month.at = new Date(2026, 0, 31)
            month.forceActiveFocus()
            keyClick(Qt.Key_Right)
            compare([month.at.getMonth(), month.at.getDate(), month.month0], [1, 1, 1])
            keyClick(Qt.Key_Return)
            compare(month.selected, { y: 2026, m: 1, d: 1 })
            keyClick(Qt.Key_PageDown)
            compare(month.month0, 2)
            spy.target = p
            spy.signalName = "closeRequested"
            spy.clear()
            keyClick(Qt.Key_Escape)
            compare(spy.count, 1)
        }
        // Removing something leaves the keyboard on what takes its place, and not nowhere.
        function test_the_keyboard_after_delete() {
            const p = panel({ parts: S.parse('[{"id":"notifications","on":true},{"id":"todo","on":true}]', "right") })
            const at = () => p.Window.activeFocusItem
            const tab = findChild(p, "part-notifications").item
            tab.rowOf("n1", tab).forceActiveFocus()
            keyClick(Qt.Key_Delete)
            compare(p.island.history.items.map(n => n.id), ["n0", "n2"])
            compare(at().rowId, "n2")
            keyClick(Qt.Key_Delete)
            compare(at().rowId, "n0")
            keyClick(Qt.Key_Delete)
            compare(p.island.history.items.length, 0)
            findChild(p, "todoCheck0").forceActiveFocus()
            keyClick(Qt.Key_Delete)
            compare(p.island.todos.items.map(t => t.id), ["b"])
            compare(at().objectName, "todoCheck0")
            // Ticked off it moves, and the keyboard with it.
            keyClick(Qt.Key_Space)
            verify(p.island.todos.items[0].done)
            compare(at().Accessible.checked, true)
            keyClick(Qt.Key_Delete)
            compare(at().objectName, "todoInput")
        }
        function test_a_deleted_task_comes_back() {
            const p = panel({ parts: S.parse('[{"id":"todo","on":true}]', "right") })
            findChild(p, "todoCheck0").forceActiveFocus()
            keyClick(Qt.Key_Delete)
            compare(p.island.todos.items.map(t => t.id), ["b"])
            tryCompare(findChild(p, "undoBar"), "opacity", 1)
            mouseClick(findChild(p, "undoButton"))
            compare(p.island.todos.items.map(t => t.id), ["a", "b"])
        }
        function test_a_notification() {
            const p = panel({ parts: S.parse('[{"id":"notifications","on":true}]', "right") })
            stage.log = []
            spy.target = p
            spy.signalName = "closeRequested"
            spy.clear()
            const row = findChild(p, "notifRow")
            // One column, as wide as the sidebar.
            verify(row.width > 300)
            mouseClick(row, 100, 20)
            compare(stage.log, ["opened mail"])
            compare(spy.count, 1)
            // Pinned, it stays.
            p.pinned = true
            mouseClick(findChild(p, "notifRow"), 100, 20)
            compare(spy.count, 1)
            stage.log = []
            p.parts = []
            tryVerify(() => stage.log.length === 1)
            compare(stage.log, ["left"])
        }

        // --- Opening and closing ---

        function sidebars(p) { return createTemporaryObject(sidebarsComp, stage, { settings: p }).sidebars }
        function test_off_makes_nothing() {
            const p = prefs()
            const s = sidebars(p)
            s.toggle("right")
            verify(!s.sides.right.open && !s.sides.right.active && s.sides.right.item === null)
        }
        function test_a_closed_one_has_no_window() {
            const p = prefs()
            p.sidebars.right = true
            const s = sidebars(p), right = s.sides.right
            compare(right.item, null)
            s.toggle("right")
            verify(right.open && right.item)
            compare(right.item.side, "right")
            tryCompare(findChild(right.item, "sidebarCard"), "width", 380)
            s.toggle("right")
            verify(!right.open)
            tryCompare(right, "item", null)
            // Opened again on its way out, it stays.
            s.toggle("right")
            wait(150)
            s.toggle("right")
            s.toggle("right")
            wait(600)
            verify(right.open && right.item)
            // Turned off while it's open.
            p.sidebars.right = false
            compare(right.item, null)
            verify(!right.open)
        }
        function test_leaving_and_pinning() {
            Motion.asked = true
            const p = prefs()
            p.sidebars.right = true
            const s = sidebars(p), right = s.sides.right
            s.toggle("right")
            tryVerify(() => right.item !== null)
            right.item.hovered = true
            wait(1300)
            verify(right.open)
            right.item.hovered = false
            tryCompare(right, "open", false, 2000)
            // Pinned, nothing but closing it does.
            tryCompare(right, "item", null)
            s.toggle("right")
            right.item.hovered = true
            right.item.pinRequested()
            right.item.hovered = false
            s.closeLoose()
            wait(1300)
            verify(right.open)
            s.toggle("right")
            verify(!right.open && !right.pinned)
            // With the keyboard, the pointer may be anywhere.
            tryCompare(right, "item", null)
            s.toggle("right", true)
            verify(right.item.hasKeyboard)
            right.touched = true
            wait(1300)
            verify(right.open)
            s.closeLoose()
            verify(!right.open)
        }

        function test_out_of_the_way_and_back() {
            Motion.asked = true
            const p = prefs()
            p.sidebars.left = p.sidebars.right = true
            const s = sidebars(p), left = s.sides.left, right = s.sides.right
            s.toggle("left")
            s.toggle("right")
            right.pinned = true
            s.hide()
            verify(!left.open && !right.open)
            s.unhide("left")
            verify(left.open && !left.pinned && right.open && right.pinned)
            // There's something to read, and the pointer is where the picture was.
            wait(4500)
            verify(left.open)
        }

        // --- Its block ---

        function test_the_block() {
            const p = prefs()
            p.sidebars.right = true
            const s = sidebars(p)
            const list = S.withBlock(S.withBlock(A.parse(""), "right", true), "left", true)
            const bar = createTemporaryObject(barComp, stage, { addons: list, sidebars: s })
            const asked = []
            bar.sidebarRequested.connect(side => asked.push(side))
            const chip = findChild(bar, "addon-sidebarRight")
            tryVerify(() => chip.width > 0)
            mouseClick(chip)
            compare(asked, ["right"])
            // The left one is off: nothing to open.
            verify(findChild(bar, "addon-sidebarLeft").empty)
            bar.sidebars = null
            verify(chip.empty)
        }
    }
}
