import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/addons.js" as A

TestCase {
    id: tc
    name: "Addons"
    when: windowShown
    width: 1600
    height: 460
    visible: true

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-addons-test-" + Date.now() + ".conf"

    function on(list, ids) { return list.map(a => Object.assign({}, a, { on: ids.includes(a.id) })) }

    // --- The list ---

    function test_nothing_saved_gives_every_addon_switched_off() {
        for (const text of ["", "nonsense", "{}", "null", "[null, 3, {}]"]) {
            const list = A.parse(text)
            compare(list.map(a => a.id), A.CATALOG.map(c => c.id))
            verify(!list.some(a => a.on))
        }
    }
    function test_saved_order_side_and_options_are_kept() {
        const list = A.parse(JSON.stringify([
            { id: "tray", on: true, side: "left", options: { size: 22 } },
            { id: "from-the-future", on: true, side: "left" },
            { id: "date", on: true, side: "up", options: { format: 5, time: true } },
            { id: "tray", on: false }
        ]))
        compare(list.length, A.CATALOG.length)
        compare(list[0].id, "tray")
        compare(list[0].side, "left")
        compare(list[0].options.size, 22)
        // An option it doesn't have, and ones of the wrong kind, take the default.
        compare(list[0].options.passive, false)
        compare(list[1].id, "date")
        compare(list[1].side, "left")
        compare(list[1].options.format, "short")
        compare(list[1].options.time, true)
    }
    function test_move_stays_on_its_side() {
        const list = A.parse("")
        const right = A.onSide(list, "right").map(a => a.id)
        compare(right, ["weather", "system", "battery", "tray"])
        compare(A.onSide(A.move(list, "tray", -1), "right").map(a => a.id), ["weather", "system", "tray", "battery"])
        compare(A.onSide(A.move(list, "date", -1), "left").map(a => a.id), ["date", "claude"])
        // The first one can't go further, nor swap with the other side.
        compare(A.move(list, "weather", -1), list)
        compare(A.move(list, "tray", 1), list)
    }
    function test_blocks() {
        const list = on(A.parse(""), ["claude", "date", "tray"])
        compare(A.blocks(list, "left", false), [["claude"], ["date"]])
        compare(A.blocks(list, "left", true), [["claude", "date"]])
        compare(A.blocks(list, "right", true), [["tray"]])
        compare(A.blocks(A.parse(""), "right", true), [])
    }
    function test_the_furthest_blocks_go_first() {
        // Next to the island on the left, the island is on the right of the row.
        compare(A.fitting([100, 50], 10, 160, true).fits, [true, true])
        compare(A.fitting([100, 50], 10, 159, true).fits, [false, true])
        compare(A.fitting([100, 50], 10, 159, false).fits, [true, false])
        compare(A.fitting([100, 50], 10, 159, false).spare, 59)
        // An empty one takes no room, its distance included.
        compare(A.fitting([100, 0, 50], 10, 160, true).fits, [true, true, true])
        compare(A.fitting([100], 10, -5, true), { fits: [false], spare: 0 })
    }

    // --- Tray and Claude ---

    function test_tray_names_electron_icons_by_title() {
        compare(A.trayId({ id: "chrome_status_icon_1", title: "Slack" }), "Slack")
        compare(A.trayId({ id: "spotify", title: "Spotify" }), "spotify")
        compare(A.trayName({ id: "chrome_status_icon_1", title: "chrome_status_icon_1" }), "Unnamed app")
    }
    function test_idle_and_hidden_tray_icons() {
        const items = [{ id: "a", status: "Active" }, { id: "b", status: "Passive" }, { id: "c", status: "NeedsAttention" }]
        compare(A.trayShown(items, { passive: false, hidden: [] }).map(i => i.id), ["a", "c"])
        compare(A.trayShown(items, { passive: true, hidden: ["a"] }).map(i => i.id), ["b", "c"])
    }
    function test_usage_text() {
        compare(A.percentText({ percent: 41.6 }, false), "42%")
        compare(A.percentText({ percent: 41.6 }, true), "58%")
        compare(A.percentText({ percent: 104 }, true), "0%")
        // The window has reset: no number until the next reading, rather than 0%.
        compare(A.percentText({ percent: null }, false), "–")
        compare(A.usageColor(79, "plain"), "plain")
        verify(A.usageColor(80, "plain") !== A.usageColor(95, "plain"))
        compare(A.resetText(0, 0), "")
        compare(A.resetText(30 * 60, 0), "resets in 30 min")
        compare(A.resetText(130 * 60, 0), "resets in 2 h 10 min")
        compare(A.resetText(74 * 3600, 0), "resets in 3 d 2 h")
        compare(A.resetText(10, 60000), "resets in 1 min")
    }
    function test_accounts_are_told_apart() {
        compare(A.marks([{ name: "Work" }]), [""])
        compare(A.marks([{ name: "work" }, { name: "Personal" }]), ["W", "P"])
        compare(A.marks([{ name: "Ana" }, { name: "Acme" }]), ["1", "2"])
    }

    // --- On screen ---

    QtObject {
        id: fakeStatus
        property int battery: 80
        property bool charging: false
        function memoryUsedPercent() { return 40 }
        function cpuTemperature() { return 55 }
    }
    QtObject { id: fakeStats; function cpuSinceLast() { return 12 } }
    QtObject {
        id: fakeClaude
        property bool available: true
        property int refreshed: 0
        property var accounts: [{ id: "1", name: "Work", status: "ok", limits: [{ key: "session", percent: 42, resetsAt: 0 }, { key: "weekly", percent: 90, resetsAt: 0 }] }]
        function refresh(force) { refreshed++ }
    }
    QtObject {
        id: fakeTray
        property var items: [{ key: "k1", id: "one", title: "One", status: "Active", iconName: "folder" }]
        property var calls: []
        function activate(key, w, at) { calls = calls.concat(["activate " + key]) }
        function secondaryActivate(key, w, at) { calls = calls.concat(["secondary " + key]) }
        function openMenu(key, w, at) { calls = calls.concat(["menu " + key]) }
        function scroll(key, delta) { calls = calls.concat(["scroll " + key + " " + delta]) }
    }
    Component {
        id: barComp
        AddonBar {
            width: 1600
            height: 460
            islandRect: Qt.rect(700, 0, 200, 32)
            status: fakeStatus
            stats: fakeStats
            claude: fakeClaude
            tray: fakeTray
        }
    }
    SignalSpy { id: tabs; signalName: "tabRequested" }

    function make(ids, props) {
        const bar = createTemporaryObject(barComp, tc, Object.assign({ addons: on(A.parse(""), ids) }, props || {}))
        waitForRendering(bar)
        return bar
    }
    function pod(bar, name) { return findChild(bar, "addonPod-" + name) }
    function settled(item) { tryVerify(() => item.height === 32 || !item.visible, 1000); return item }

    function test_nothing_on_draws_nothing() {
        const bar = make([])
        compare(bar.shapes.length, 0)
        verify(!pod(bar, "left0"))
    }
    function test_blocks_sit_beside_the_island_and_move_with_it() {
        const bar = make(["date", "battery"])
        const left = settled(pod(bar, "left0")), right = settled(pod(bar, "right0"))
        tryCompare(bar.shapes, "length", 2)
        // The distance, plus the curves of both notches.
        const gap = bar.gap + 2 * bar.earSize
        compare(left.mapToItem(bar, left.width, 0).x, 700 - gap)
        compare(right.mapToItem(bar, 0, 0).x, 900 + gap)
        bar.islandRect = Qt.rect(600, 0, 400, 78)
        tryVerify(() => left.mapToItem(bar, left.width, 0).x === 600 - gap)
        compare(right.mapToItem(bar, 0, 0).x, 1000 + gap)
        // What takes the clicks is where the block is.
        compare(bar.shapes[1].rect.x, 1000 + gap)
        compare(bar.shapes[1].rect.height, 32)
    }
    function test_corners() {
        const bar = make(["date", "battery"], { place: "edges", pill: true })
        const left = settled(pod(bar, "left0")), right = settled(pod(bar, "right0"))
        compare(left.mapToItem(bar, 0, 0), Qt.point(bar.gap, 6))
        tryVerify(() => right.mapToItem(bar, right.width, 0).x === 1600 - bar.gap)
        verify(bar.shapes[0].topRadius > 0)
        compare(bar.shapes[0].ear, 0)
    }
    function test_no_room_folds_only_what_does_not_fit() {
        const bar = make(["claude", "date"])
        const claude = settled(pod(bar, "left0")), date = settled(pod(bar, "left1"))
        bar.islandRect = Qt.rect(date.width + 60, 0, 900, 420)
        tryCompare(claude, "visible", false)
        verify(date.visible)
        compare(bar.shapes.length, 1)
        verify(bar.shapes[0].rect.x >= 0)
        bar.islandRect = Qt.rect(700, 0, 200, 32)
        tryCompare(claude, "height", 32)
    }
    function test_folds_behind_a_full_screen_app() {
        const bar = make(["date"])
        settled(pod(bar, "left0"))
        bar.folded = true
        tryCompare(pod(bar, "left0"), "visible", false)
        compare(bar.shapes.length, 0)
    }
    function test_joined_makes_one_block_per_side() {
        const bar = make(["claude", "date", "battery"], { joined: true })
        settled(pod(bar, "left0"))
        verify(!pod(bar, "left1"))
        verify(findChild(pod(bar, "left0"), "addon-claude"))
        verify(findChild(pod(bar, "left0"), "addon-date"))
    }
    function test_an_addon_with_nothing_to_show_has_no_block() {
        fakeStatus.battery = -1
        const bar = make(["battery", "date"])
        settled(pod(bar, "left0"))
        verify(!pod(bar, "right0").visible)
        compare(bar.shapes.length, 1)
        fakeStatus.battery = 80
        tryCompare(pod(bar, "right0"), "visible", true)
    }
    function test_clicks_open_the_panel() {
        const bar = make(["date", "system"])
        tabs.target = bar
        tabs.clear()
        mouseClick(settled(pod(bar, "left0")))
        compare(tabs.signalArguments[0][0], "home")
        mouseClick(settled(pod(bar, "right0")))
        compare(tabs.signalArguments[1][0], "system")
    }
    function test_tray_buttons() {
        fakeTray.calls = []
        const bar = make(["tray"])
        settled(pod(bar, "right0"))
        const icon = findChild(bar, "trayIcon-one")
        mouseClick(icon)
        mouseClick(icon, icon.width / 2, icon.height / 2, Qt.RightButton)
        mouseClick(icon, icon.width / 2, icon.height / 2, Qt.MiddleButton)
        mouseWheel(icon, icon.width / 2, icon.height / 2, 0, 120)
        compare(fakeTray.calls, ["activate k1", "menu k1", "secondary k1", "scroll k1 120"])
    }
    function test_claude_opens_out_under_the_pointer() {
        const bar = make(["claude"])
        const block = settled(pod(bar, "left0"))
        const right = block.mapToItem(bar, block.width, 0).x
        mouseMove(block, block.width / 2, 16)
        tryVerify(() => block.height > 80 && findChild(block, "claudeDetail").opacity === 1, 2000)
        // It grows away from the island.
        compare(block.mapToItem(bar, block.width, 0).x, right)
        fakeClaude.refreshed = 0
        mouseClick(block, block.width - 30, 16)
        compare(fakeClaude.refreshed, 1)
        mouseMove(tc, 1500, 400)
        tryCompare(block, "height", 32)
    }

    // --- Settings ---

    Component { id: prefsComp; Prefs { location: tc.file } }
    Component { id: pageComp; AddonsSettings { width: 520 } }

    function page() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.reset()
        const item = createTemporaryObject(pageComp, tc, { prefs: prefs, tray: fakeTray, claude: fakeClaude })
        waitForRendering(item)
        return { prefs, item }
    }
    function test_switching_on_and_choosing_icons() {
        const { prefs, item } = page()
        const toggle = findChild(item, "addonOn-tray")
        verify(!toggle.checked)
        verify(!findChild(item, "addonPick-one"))
        toggle.toggle()
        toggle.toggled()
        verify(A.isOn(A.parse(prefs.addons.list), "tray"))
        const pick = findChild(item, "addonPick-one")
        verify(pick.checked)
        pick.toggle()
        pick.toggled()
        compare(A.parse(prefs.addons.list).find(a => a.id === "tray").options.hidden, ["one"])
        prefs.reset()
        verify(!A.isOn(A.parse(prefs.addons.list), "tray"))
        verify(!findChild(item, "addonOn-tray").checked)
    }
    function test_ordering_and_changing_sides() {
        const { prefs, item } = page()
        const ids = side => A.onSide(A.parse(prefs.addons.list), side).map(a => a.id)
        verify(!findChild(item, "addonUp-claude").enabled)
        findChild(item, "addonDown-claude").clicked()
        compare(ids("left"), ["date", "claude"])
        verify(findChild(item, "addonUp-claude").enabled)
        findChild(item, "addonSide-claude").clicked()
        compare(ids("left"), ["date"])
        verify(ids("right").includes("claude"))
    }
}
