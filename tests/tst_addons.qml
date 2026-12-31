import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/addons.js" as A
import "../qml/logic.js" as L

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
            { id: "date", on: true, side: "up", options: { format: 5, clock: false } },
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
        compare(list[1].options.clock, false)
    }
    function test_putting_one_somewhere_else() {
        const all = on(A.parse(""), ["claude", "date", "music", "battery", "tray"])
        const ids = (list, side) => A.used(list, side).map(a => a.id)
        compare(ids(all, "left"), ["claude", "date", "music"])
        compare(ids(A.place(all, "music", "left", 0), "left"), ["music", "claude", "date"])
        compare(ids(A.place(all, "claude", "left", 2), "left"), ["date", "music", "claude"])
        // Where it already is, nothing changes.
        compare(A.place(all, "date", "left", 1), all)
        const over = A.place(all, "date", "right", 1)
        compare(ids(over, "left"), ["claude", "music"])
        compare(ids(over, "right"), ["battery", "date", "tray"])
        compare(over.length, all.length)
        compare(ids(A.place(all, "weather", "left", 9), "left"), ["claude", "date", "music", "weather"])
        const out = A.place(all, "date", "", 0)
        compare(ids(out, "left"), ["claude", "music"])
        // Its options stay for the next time.
        compare(out.find(a => a.id === "date").options, all.find(a => a.id === "date").options)
        // Onto a side with nothing on it.
        compare(ids(A.place(on(A.parse(""), ["tray"]), "tray", "left", 0), "left"), ["tray"])
        // It leaves its old block behind.
        const joined = A.change(all, "date", { joined: true })
        verify(!A.place(joined, "date", "right", 0).find(a => a.id === "date").joined)
    }
    function test_where_the_cards_go() {
        const list = on(A.parse(""), ["claude", "date", "tray"])
        const l = A.arrange(list, 500)
        compare(Object.keys(l.cards).length, A.CATALOG.length)
        compare(l.cards.claude.x, 0)
        verify(l.cards.tray.x > l.column && l.cards.date.y > l.cards.claude.y)
        for (const a of list) {
            const c = l.cards[a.id]
            verify(c.x >= 0 && c.x + c.w <= 500.5 && c.y + A.CARD.h <= l.height, a.id)
            compare(c.y > l.below, !a.on)
        }
        // Each one dropped where it is stays there.
        for (const id of ["claude", "date", "tray"]) {
            const c = l.cards[id], to = A.dropAt(list, id, l, c.x + c.w / 2, c.y + A.CARD.h / 2)
            compare(A.place(list, id, to.side, to.index), list)
        }
        // The options go between the two parts.
        const open = A.arrange(list, 500, 200)
        compare(open.cards.date.y, l.cards.date.y)
        verify(open.below - open.middle >= 200)
        compare(open.cards.weather.y - l.cards.weather.y, open.below - l.below)
        compare(A.dropAt(list, "claude", l, 20, 5000).side, "")
        compare(A.dropAt(list, "claude", l, 20, -50), { side: "left", index: 0 })
        for (const c of A.CATALOG)
            verify(A.cardIcon(c.id) !== "", c.id)
    }
    function test_blocks() {
        const list = on(A.parse(""), ["claude", "date", "tray"])
        compare(A.blocks(list, "left", false), [["claude"], ["date"]])
        compare(A.blocks(list, "left", true), [["claude", "date"]])
        compare(A.blocks(list, "right", true), [["tray"]])
        compare(A.blocks(A.parse(""), "right", true), [])
    }
    function test_one_addon_joins_the_one_before() {
        let list = A.change(on(A.parse(""), ["system", "gpu", "battery"]), "gpu", { joined: true })
        compare(A.blocks(list, "right", false), [["system", "gpu"], ["battery"]])
        compare(A.blocks(A.parse(JSON.stringify(list)), "right", false), [["system", "gpu"], ["battery"]])
        // With nothing before it, it stands on its own.
        list = A.change(list, "system", { on: false })
        compare(A.blocks(list, "right", false), [["gpu"], ["battery"]])
    }
    function test_session_choices() {
        const all = ["lock", "sleep", "logout", "shutdown"]
        const some = A.sessionActions(all, { hidden: ["sleep"], confirm: true })
        compare(some.map(a => a.key), ["lock", "logout", "shutdown"])
        // Only what closes everything asks first.
        compare(some.map(a => a.asks !== ""), [false, true, true])
        verify(A.sessionActions(all, { hidden: [], confirm: false }).every(a => a.asks === ""))
    }
    function test_profile_texts() {
        const mine = A.entry("profile").options
        const account = { realName: "Ana Reis", userName: "ana", hostName: "desk", picture: "file:///a.png" }
        compare(A.profile(mine, account), { name: "Ana Reis", nick: "", note: "", picture: "file:///a.png", account: "ana@desk" })
        const own = A.profile(Object.assign({}, mine, { shownName: " Aninha ", nickname: "@nina", picture: "file:///b.png" }), account)
        compare([own.name, own.nick, own.picture], ["Aninha", "@nina", "file:///b.png"])
        compare(A.profile(mine, null).name, "")
    }
    function test_every_popup_has_a_card() {
        for (const c of A.CATALOG)
            verify(A.popup(c.id) !== null || ["claude", "tray", "desktops", "search", "sidebarLeft", "sidebarRight"].includes(c.id), c.id)
    }
    function test_notification_sound() {
        compare(L.chimeFile("glass", ""), "chimes/glass.ogg")
        compare(L.chimeFile("own", "file:///x.ogg"), "file:///x.ogg")
        verify(L.SOUNDS.length >= 20)
        compare(new Set(L.SOUNDS.map(s => s.key)).size, L.SOUNDS.length)
        verify(!L.SOUNDS.some(s => !s.label || s.key === "own"))
        compare(L.chimeFile("", "file:///x.ogg"), "")
        verify(L.chimes({ replaces: 0, urgency: 1, silent: false }))
        verify(!L.chimes({ replaces: 7, urgency: 1 }))
        verify(!L.chimes({ replaces: 0, urgency: 0 }))
        verify(!L.chimes({ replaces: 0, urgency: 1, silent: true }))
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
    function test_assistants_share_one_shape() {
        const claude = { assistant: "claude", name: "Claude", tint: "#d97757", available: true, accounts: [{ id: "1", name: "Work" }, { id: "2", name: "Home" }] }
        const codex = { assistant: "codex", name: "Codex", tint: "#19a784", available: true, accounts: [{ id: "codex", name: "Codex" }] }
        const other = { assistant: "next", name: "Next", tint: "#ffffff", available: true, accounts: [{ id: "1", name: "N" }] }
        const options = (hidden, order) => ({ hidden: hidden, order: order })
        const keys = (list, o) => A.usageAccounts(list, o).map(a => a.key)
        // What was hidden before other assistants came still is.
        compare(keys([claude], options(["2"], [])), ["1"])
        compare(keys([claude, codex, other], options([], [])), ["1", "2", "codex:codex", "next:1"])
        compare(keys([claude, codex, other], options(["1"], ["codex:codex", "gone", "1"])), ["codex:codex", "2", "next:1"])
        compare(A.usageAccounts([codex], options([], []))[0].tint, "#19a784")
        // One that isn't installed has no accounts, so it takes no room.
        compare(keys([claude, Object.assign({}, codex, { available: false, accounts: [] })], options([], [])), ["1", "2"])
        compare(A.usageMissing([Object.assign({}, claude, { available: false }), codex]), "Codex")
        compare(A.usageMissing([Object.assign({}, claude, { available: false })]), "No Claude widget")
    }
    function test_a_plan_with_neither_a_session_nor_a_week() {
        const free = { limits: [{ key: "window", minutes: 43200, percent: 5 }] }
        compare(A.shownLimits(free, "session").length, 1)
        compare(A.limitName(free.limits[0]), "Month")
        compare(A.limitName({ key: "window", minutes: 4320 }), "3 days")
        compare(A.limitName({ key: "window", minutes: 120 }), "2 hours")
        compare(A.limitName({ key: "model", model: "Mini", minutes: 10080 }), "Mini, week")
        compare(A.limitName({ key: "model", model: "Opus" }), "Opus")
        const claude = { limits: [{ key: "session" }, { key: "weekly" }, { key: "extra" }] }
        compare(A.shownLimits(claude, "both").map(l => l.key), ["session", "weekly"])
        compare(A.shownLimits({ limits: [{ key: "extra" }] }, "session"), [])
        const noon = new Date(2026, 11, 22, 12, 0).getTime()
        compare(A.readText(0, noon), "")
        compare(A.readText(noon / 1000 - 10, noon), "Last used just now")
        compare(A.readText(noon / 1000 - 7200, noon), "Last used 2 h ago")
        compare(A.readText(noon / 1000 - 86400, noon), "Last used yesterday")
    }
    function test_the_phone_the_block_shows() {
        const far = { id: "a", name: "Old", reachable: false, battery: -1 }
        const computer = { id: "b", name: "Desk", reachable: true, battery: -1 }
        const phone = { id: "c", name: "Phone", reachable: true, battery: 80, charging: true }
        const any = { device: "" }
        compare(A.phoneShown([far, computer, phone], any).id, "c")
        compare(A.phoneShown([far, computer], any).id, "b")
        compare(A.phoneShown([far], any), null)
        compare(A.phoneShown([far, computer, phone], { device: "b" }).id, "b")
        // The one chosen is away: not another one's battery in its place.
        compare(A.phoneShown([far, phone], { device: "a" }), null)
        compare(A.phoneShown([phone], { device: "unpaired" }).id, "c")
        compare(A.phoneState(phone), "80%, charging")
        compare(A.phoneState(far), "Out of reach")
        const missing = (devices, available, o) => A.phoneMissing({ enabled: true, available: available, devices: devices }, o || any)
        verify(missing([], false).includes("isn't installed"))
        verify(missing([], true).includes("paired"))
        verify(missing([far], true).includes("in reach"))
        verify(missing([far, phone], true, { device: "a" }).startsWith("Old isn't in reach"))
        compare(missing([phone], true), "")
        compare(A.phoneMissing({ enabled: false, available: true, devices: [] }, any), "")
    }
    function test_accounts_are_told_apart() {
        compare(A.marks([{ name: "Work" }]), [""])
        compare(A.marks([{ name: "work" }, { name: "Personal" }]), ["W", "P"])
        compare(A.marks([{ name: "Ana" }, { name: "Acme" }]), ["1", "2"])
    }

    // --- Room for an alert ---

    function test_what_a_side_takes() {
        const o = { side: "left", place: "edges", gap: 10, ear: 8, screen: 1600 }
        // 200 and 100 with 26 between them; 18 to the screen's edge and 20 to the island.
        compare(A.taken([200, 100], 26, o, 200, false), 326 + 38)
        compare(A.taken([], 26, o, 200, false), 0)
        // One that's folded beside the closed island too doesn't count.
        compare(A.taken([200, 900], 26, o, 200, false), 200 + 38)
    }
    function test_an_alert_has_the_room_between_the_blocks_data() { return [{ tag: "island" }, { tag: "edges" }] }
    function test_an_alert_has_the_room_between_the_blocks(d) {
        const bar = createTemporaryObject(barComp, tc, { place: d.tag, addons: on(A.parse(""), ["system", "battery", "date", "claude"]) })
        const pods = () => ["addonPod-left0", "addonPod-left1", "addonPod-left2", "addonPod-right0", "addonPod-right1", "addonPod-right2", "addonPod-right3"]
            .map(n => findChild(bar, n)).filter(p => p && !p.empty)
        tryVerify(() => pods().length > 1 && pods().every(p => p.height > 30))
        const room = bar.alertRoom
        verify(room > 200 && room < 1600)
        // Grown that far, every block is still there and beside the island.
        bar.islandRect = Qt.rect((1600 - room) / 2, 0, room, 120)
        wait(600)
        for (const pod of pods()) {
            verify(!pod.folded)
            compare(pod.height, bar.barHeight)
            const x = pod.mapToItem(bar, 0, 0).x
            verify(x >= 0 && x + pod.width <= 1600)
            verify(x + pod.width <= bar.islandRect.x || x >= bar.islandRect.x + room)
        }
    }
    function test_an_alert_stays_clear_of_an_open_popup() {
        const bar = createTemporaryObject(barComp, tc, { place: "edges", islandRect: Qt.rect(750, 0, 100, 32), addons: on(A.parse(""), ["date"]) })
        const before = bar.alertRoom
        const popup = findChild(bar, "addonPopup")
        let pod = null
        tryVerify(() => (pod = findChild(bar, "addonPod-right0") || findChild(bar, "addonPod-left0")) && pod.height > 30)
        bar.togglePopup(pod.chips[0])
        // Held open by the pointer.
        mouseMove(bar, popup.cardX + popup.cardW / 2, popup.cardY + 40)
        mouseMove(bar, popup.cardX + popup.cardW / 2, popup.cardY + 44)
        tryCompare(popup, "grown", 1)
        const right = popup.cardX > 800
        verify(bar.alertRoom < before)
        verify(right ? 800 + bar.alertRoom / 2 <= popup.cardX : 800 - bar.alertRoom / 2 >= popup.cardX + popup.cardW)
    }

    function test_a_popup_steps_down_for_a_notification() {
        const bar = createTemporaryObject(barComp, tc, { place: "edges", islandRect: Qt.rect(750, 0, 100, 32), addons: on(A.parse(""), ["date"]) })
        const popup = findChild(bar, "addonPopup")
        let pod = null
        tryVerify(() => (pod = findChild(bar, "addonPod-right0") || findChild(bar, "addonPod-left0")) && pod.height > 30)
        bar.togglePopup(pod.chips[0])
        // The pointer near its top.
        mouseMove(bar, popup.cardX + popup.cardW / 2, popup.cardY + 10)
        mouseMove(bar, popup.cardX + popup.cardW / 2, popup.cardY + 14)
        tryCompare(popup, "grown", 1)
        const y = popup.y
        // One that ends before it changes nothing.
        bar.alertRect = Qt.rect(popup.cardX > 800 ? popup.cardX - 300 : popup.cardX + popup.cardW + 20, 0, 280, 90)
        compare(popup.dodge, 0)
        bar.alertRect = Qt.rect(popup.cardX + 40, 0, 280, 90)
        tryCompare(popup, "y", 98)
        // The pointer isn't on it now, but it stays.
        wait(600)
        verify(bar.popupOpen)
        bar.alertRect = Qt.rect(0, 0, 0, 0)
        tryCompare(popup, "y", y)
    }

    // --- Global menu ---

    QtObject {
        id: fakeApp
        property string name: "Editor"
        property string icon: "folder"
        property string key: "1"
        property var can: ({ minimize: true, maximize: true, maximized: false, close: true })
        property var menus: [{ id: 1, text: "File", enabled: true }, { id: 2, text: "Edit", enabled: true }, { id: 3, text: "Help", enabled: true }]
        property var calls: []
        property var inside: ({
            1: [{ id: 11, text: "Open", enabled: true, shortcut: "Ctrl+O" }, { id: -1, separator: true }, { id: 12, text: "Recent", enabled: true, submenu: true }, { id: 13, text: "Save", enabled: false }],
            2: [{ id: 21, text: "Wrap", enabled: true, toggle: "checkmark", on: true }],
            3: [{ id: 31, text: "About", enabled: true }],
            12: [{ id: 121, text: "notes.txt", enabled: true }]
        })
        signal loaded(int id, var entries)
        signal stale()
        function load(id, opening) { calls = calls.concat([(opening ? "load " : "again ") + id]); Qt.callLater(() => loaded(id, inside[id])) }
        function pick(id) { calls = calls.concat(["pick " + id]) }
        function shut(id) { calls = calls.concat(["shut " + id]) }
        function run(what) { calls = calls.concat(["run " + what]) }
    }
    function menuBar(options) {
        fakeApp.calls = []
        fakeApp.key = "1"
        mouseMove(tc, 1500, 455)
        const list = on(A.parse(""), ["menu"]).map(a => a.id === "menu" ? Object.assign({}, a, { options: Object.assign({}, a.options, options || {}) }) : a)
        const bar = make([], { addons: list, app: fakeApp, height: 700 })
        const block = settled(pod(bar, "left0"))
        tryVerify(() => block.width === block.restingWidth)
        return bar
    }
    // A real pointer gets there before it clicks.
    function press(item) {
        mouseMove(item, item.width / 2 - 2, item.height / 2)
        mouseMove(item, item.width / 2, item.height / 2)
        mouseClick(item)
    }
    function test_titles_past_the_width_go_behind_more() {
        const app = { name: "Editor", menus: [{ id: 1, text: "File" }, { id: 2, text: "Edit" }, { id: 3, text: "Help" }] }
        const wide = () => 34   // 50 with its space
        const ids = (options) => A.menuTitles(app, options, wide).map(t => t.id)
        compare(ids({ icon: false, name: true, width: 200 }), ["app", "1", "2", "3"])
        compare(ids({ icon: false, name: true, width: 199 }), ["app", "1", "more"])
        compare(ids({ icon: false, name: false, width: 150 }), ["1", "2", "3"])
        compare(A.moreMenus(app.menus, A.menuTitles(app, { icon: false, name: true, width: 199 }, wide)).map(m => m.text), ["Edit", "Help"])
        // Without menus there is still the app itself, even with its name switched off.
        compare(A.menuTitles({ name: "Browser", menus: [] }, { icon: false, name: false, width: 200 }, wide).map(t => t.text), ["Browser"])
    }
    function test_what_a_window_can_do() {
        compare(A.windowEntries({ minimize: true, maximize: true, maximized: true, close: true }).map(e => e.text || "-"), ["Minimise", "Restore", "-", "Close"])
        compare(A.windowEntries({}), [])
    }
    function test_a_title_opens_its_menu_and_pointing_opens_the_next() {
        const bar = menuBar()
        const file = findChild(bar, "menuTitle-1"), edit = findChild(bar, "menuTitle-2")
        press(file)
        tryVerify(() => findChild(bar, "menuCard"))
        const card = findChild(bar, "menuCard")
        compare(fakeApp.calls, ["load 1"])
        tryVerify(() => findChild(card, "menuEntry-11"))
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(Math.round(popup.x), Math.round(file.mapToItem(bar, 0, 0).x))
        mouseMove(edit, 10, 10)
        tryCompare(bar, "popupPart", "2")
        compare(fakeApp.calls, ["load 1", "shut 1", "load 2"])
        tryVerify(() => findChild(card, "menuEntry-21"))
        tryVerify(() => Math.round(popup.x) === Math.round(edit.mapToItem(bar, 0, 0).x))
        // A second click closes it, and the app is told.
        press(edit)
        verify(!bar.popupOpen)
        tryVerify(() => fakeApp.calls.includes("shut 2"))
    }
    function test_an_entry_is_picked_once_and_a_greyed_one_never() {
        const bar = menuBar()
        press(findChild(bar, "menuTitle-1"))
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        const card = findChild(bar, "menuCard")
        tryVerify(() => findChild(card, "menuEntry-11"))
        const glow = findChild(card, "menuGlow"), open = findChild(card, "menuEntry-11")
        mouseMove(open, 20, 10)
        tryCompare(glow, "opacity", 1)
        compare(glow.y, open.y)
        mouseMove(findChild(card, "menuEntry-12"), 20, 10)
        tryVerify(() => glow.y === findChild(card, "menuEntry-12").y)
        press(findChild(card, "menuEntry-13"))
        tryCompare(glow, "opacity", 0)
        wait(200)
        verify(!fakeApp.calls.some(c => c.startsWith("pick")))
        press(findChild(card, "menuEntry-11"))
        press(findChild(card, "menuEntry-11"))
        tryVerify(() => !bar.popupOpen)
        compare(fakeApp.calls.filter(c => c.startsWith("pick")), ["pick 11"])
    }
    function test_into_a_submenu_and_back() {
        const bar = menuBar()
        press(findChild(bar, "menuTitle-1"))
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        const card = findChild(bar, "menuCard")
        press(findChild(card, "menuEntry-12"))
        tryVerify(() => findChild(card, "menuEntry-121"))
        const back = findChild(card, "menuBack")
        verify(back.visible)
        press(back)
        tryVerify(() => findChild(card, "menuEntry-11"))
        verify(!back.visible)
        compare(fakeApp.calls, ["load 1", "load 12", "shut 12", "load 1"])
    }
    function test_an_open_menu_follows_the_app() {
        const bar = menuBar()
        press(findChild(bar, "menuTitle-2"))
        tryVerify(() => findChild(bar, "menuCard"))
        const card = findChild(bar, "menuCard")
        tryVerify(() => findChild(card, "menuEntry-21"))
        const before = fakeApp.inside
        fakeApp.inside = Object.assign({}, before, { 2: [{ id: 22, text: "Undo", enabled: true }] })
        fakeApp.stale()
        // Read again without telling the app it opens, which would make it change again.
        compare(fakeApp.calls, ["load 2", "again 2"])
        tryVerify(() => findChild(card, "menuEntry-22"))
        fakeApp.inside = before
        // Another window in front: its menus aren't these.
        fakeApp.key = "2"
        verify(!bar.popupOpen)
    }
    function test_the_app_name_opens_what_its_window_can_do() {
        const bar = menuBar()
        press(findChild(bar, "menuTitle-app"))
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        press(findChild(findChild(bar, "menuCard"), "menuEntry-minimize"))
        tryVerify(() => fakeApp.calls.includes("run minimize"))
    }
    function test_no_app_in_front_no_block() {
        const bar = menuBar()
        fakeApp.key = ""
        tryCompare(pod(bar, "left0"), "visible", false)
    }

    // --- On screen ---

    QtObject {
        id: fakeStatus
        property int battery: 80
        property bool charging: false
        function memoryUsedPercent() { return 40 }
        function cpuTemperature() { return 55 }
    }
    QtObject {
        id: fakeWeather
        property real temperature: 21
        property int code: 0
        property string city: "Lisbon"
        property real high: 25
        property real low: 15
        property var hours: [{ hour: "14", temperature: 22 }]
        property string forecastUrl: ""
    }
    QtObject {
        id: fakeStats
        function cpuSinceLast() { return 12 }
        function extras() { return { clock: 3.24, disk: 61, rx: 2400000, tx: 88000, uptime: 7300 } }
    }
    QtObject {
        id: fakeGpu
        property bool available: true
        property bool asleep: false
        property var card: ({ name: "NVIDIA GeForce RTX 3050", driver: "620.85", use: 13, heat: 62, memoryUsed: 1536, memoryTotal: 6144, power: 11, clock: 637, fan: -1 })
    }
    QtObject {
        id: fakeSession
        property string userName: "ana"
        property string realName: "Ana Reis"
        property string hostName: "desk"
        property string picture: ""
        property var actions: ["lock", "sleep", "logout", "shutdown"]
        property var ran: []
        function run(key) { ran = ran.concat([key]) }
    }
    property var pressed: []
    property var volumeSteps: 0
    Component {
        id: islandComp
        Island { x: 700; systemControls: false; onVolumeStep: steps => tc.volumeSteps += steps }
    }
    function playing(props) {
        const press = name => () => { tc.pressed = tc.pressed.concat([name]) }
        const player = Object.assign({ playbackStatus: L.Status.Playing, track: "Evaluasi", artist: "Hindia", artUrl: "", identity: "Brave", canGoNext: true, canGoPrevious: true,
                                       position: 0, length: 241000000, PlayPause: press("pause"), Next: press("next"), Previous: press("previous"), updatePosition() {} }, props)
        return createTemporaryObject(islandComp, tc, { player: player })
    }
    QtObject {
        id: fakeClaude
        property string assistant: "claude"
        property string name: "Claude"
        property string tint: "#d97757"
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
            assistants: [fakeClaude]
            tray: fakeTray
            weather: fakeWeather
            gpu: fakeGpu
            session: fakeSession
        }
    }

    function make(ids, props) {
        const bar = createTemporaryObject(barComp, tc, Object.assign({ addons: on(A.parse(""), ids) }, props || {}))
        waitForRendering(bar)
        return bar
    }
    function pod(bar, name) { return findChild(bar, "addonPod-" + name) }
    function settled(item) { tryVerify(() => item.height === 32 || !item.visible, 1000); return item }

    function test_straight_corners() {
        const bar = make(["date"], { place: "edges", square: true })
        const block = settled(pod(bar, "left0"))
        const outline = findChild(block, "podShape")
        compare(outline.r, L.RECT_RADIUS)
        compare([outline.ear, outline.topR], [0, 0])
        compare(bar.blocksTop, 0)
        bar.togglePopup(block.chips[0])
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(popup.corner, L.RECT_RADIUS)
        bar.closePopup()
    }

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
    function test_a_height_of_their_own_data() {
        const out = []
        for (const pill of [false, true])
            for (const height of [20, 32, 80])
                out.push({ tag: (pill ? "pill " : "notch ") + height, pill: pill, height: height })
        return out
    }
    function test_a_height_of_their_own(d) {
        // Beside an island 50 high.
        const list = A.setOption(on(A.parse(""), ["date", "tray", "battery", "music", "system", "session", "profile", "todo"]), "tray", "size", 28)
        const bar = make([], { pill: d.pill, barHeight: d.height, height: 700, islandRect: Qt.rect(700, d.pill ? 6 : 0, 200, 50), addons: list, island: playing({}) })
        const pods = ["left0", "left1", "right0", "right1", "right2", "right3"].map(n => pod(bar, n)).filter(p => p && !p.empty)
        verify(pods.length >= 4)
        tryVerify(() => pods.every(p => p.height === d.height))
        for (const p of pods) {
            compare(p.mapToItem(bar, 0, 0).y, d.pill ? 6 : 0)
            for (const chip of p.chips.filter(c => !c.empty)) {
                const seen = drawn(chip)
                verify(seen.length > 0, chip.addon.id)
                for (const item of seen) {
                    const y = item.mapToItem(p, 0, 0).y
                    verify(y >= -0.5 && y + item.height <= d.height + 0.5, chip.addon.id + " " + item + " " + y + " " + item.height)
                    verify(Math.abs(y + item.height / 2 - d.height / 2) <= 1, chip.addon.id + " " + item + " " + y + " " + item.height)
                }
            }
        }
        const chip = findChild(bar, "addon-date")
        bar.togglePopup(chip)
        const popup = findChild(bar, "addonPopup")
        compare(popup.cardTop, (d.pill ? 6 : 0) + d.height + 8)
    }
    function test_search_asks_for_the_island() {
        const bar = make(["search"], { openOnHover: true, island: playing({}) })
        const right = settled(pod(bar, "right0"))
        const chip = findChild(bar, "addon-search")
        verify(right.visible && chip.visible)
        let asked = 0
        bar.searchRequested.connect(() => asked++)
        // Pointing at it isn't enough: the search takes the keyboard.
        mouseMove(chip, chip.width / 2 - 2, 16)
        mouseMove(chip, chip.width / 2, 16)
        wait(bar.hoverMs + 100)
        compare(asked, 0)
        mouseClick(chip)
        compare(asked, 1)
        verify(!bar.popupOpen)
    }
    function test_popups_open_under_the_pointer() {
        const bar = make(["date", "battery"], { openOnHover: true, joined: true, height: 700 })
        const popup = findChild(bar, "addonPopup")
        const date = findChild(bar, "addon-date")
        const battery = findChild(bar, "addon-battery")
        const over = chip => { mouseMove(chip, chip.width / 2 - 2, 16); mouseMove(chip, chip.width / 2, 16) }
        const away = () => mouseMove(bar, 5, 650)
        away()
        // Passing by isn't resting.
        over(date)
        away()
        wait(bar.hoverMs + 100)
        verify(!bar.popupOpen)
        over(date)
        tryCompare(bar, "popupAddon", "date")
        // A click out of habit keeps it, and the next one closes it for good.
        mouseClick(date)
        compare(bar.popupAddon, "date")
        wait(Qt.styleHints.mouseDoubleClickInterval + 50)
        mouseClick(date)
        verify(!bar.popupOpen)
        wait(bar.hoverMs + 100)
        verify(!bar.popupOpen)
        // On to the next one, and closed once the pointer is gone.
        over(battery)
        tryCompare(bar, "popupAddon", "battery")
        over(date)
        tryCompare(bar, "popupAddon", "date")
        tryCompare(popup, "grown", 1)
        // Going into it keeps it.
        mouseMove(popup, popup.width / 2, 60)
        verify(!bar.peeking)
        wait(600)
        verify(bar.popupOpen)
        away()
        tryVerify(() => !bar.popupOpen)

        bar.openOnHover = false
        over(date)
        wait(bar.hoverMs + 100)
        verify(!bar.popupOpen)
    }
    function test_a_popup_from_hovering_leaves_the_keyboard() {
        const bar = make(["date"], { openOnHover: true, height: 700 })
        const popup = findChild(bar, "addonPopup")
        const chip = findChild(bar, "addon-date")
        bar.peek(() => bar.togglePopup(chip))
        verify(bar.popupOpen && bar.peeking)
        bar.togglePopup(chip)
        verify(bar.popupOpen && !bar.peeking)
        bar.closePopup()
        // Opened by a click, it isn't a peek.
        bar.togglePopup(chip)
        verify(!bar.peeking)
    }
    function test_a_menu_opens_under_the_pointer() {
        const list = on(A.parse(""), ["menu"])
        const bar = make([], { addons: list, app: fakeApp, height: 700, openOnHover: true })
        let title
        tryVerify(() => (title = findChild(bar, "menuTitle-app")) !== null)
        mouseMove(bar, 5, 650)
        mouseMove(title, 4, 10)
        mouseMove(title, 6, 10)
        tryCompare(bar, "popupPart", "app")
        mouseClick(title)
        compare(bar.popupPart, "app")
        verify(bar.popupOpen)
    }
    function test_taller_popups() {
        compare(A.popupHeight(A.popup("notes"), 1, 900), 334)
        compare(A.popupHeight(A.popup("notes"), 1.5, 900), 501)
        // Up to the end of the window, and never less than usual.
        compare(A.popupHeight(A.popup("notes"), 2, 500), 500)
        compare(A.popupHeight(A.popup("notes"), 2, 200), 334)
        compare(A.popupHeight(A.popup("timer"), 2, 900), 334)

        const bar = make(["todo", "timer"], { height: 700, popupStretch: 1.5 })
        const popup = findChild(bar, "addonPopup")
        bar.togglePopup(findChild(bar, "addon-todo"))
        tryCompare(popup, "grown", 1)
        compare(popup.height, 501 + 2 * popup.padding)
        // It follows the slider, and stays inside the window.
        bar.popupStretch = 2
        verify(popup.height > 541)
        compare(popup.y + popup.height, bar.height - 8)
        bar.togglePopup(findChild(bar, "addon-timer"))
        tryCompare(popup, "height", 334 + 2 * popup.padding)
    }
    function test_popup_height_setting() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.reset()
        const item = createTemporaryObject(pageComp, tc, { prefs: prefs })
        const slider = findChild(item, "addonsPopupHeight")
        compare(slider.value, 100)
        slider.value = 150
        slider.moved()
        compare(prefs.addons.popupHeight, 150)
        prefs.reset()
        compare(prefs.addons.popupHeight, 100)
    }
    // The texts, icons and pictures that show in an item.
    function drawn(item) {
        let out = []
        for (const c of item.children) {
            if (!c.visible || c.opacity === 0 || c.width <= 0)
                continue
            if ((typeof c.text === "string" && c.text !== "" && c.contentHeight > 0) || (c.isMask !== undefined && c.source !== undefined) || c.fallbackIcon !== undefined)
                out.push(c)
            else
                out = out.concat(drawn(c))
        }
        return out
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
    function test_joins_into_a_top_bar_and_comes_apart_data() { return [{ tag: "island", pill: false }, { tag: "edges", pill: true }] }
    function test_joins_into_a_top_bar_and_comes_apart(d) {
        const bar = make(["date", "battery"], { place: d.tag, pill: d.pill, stripHeight: 40 })
        const left = settled(pod(bar, "left0")), right = settled(pod(bar, "right0"))
        const from = left.mapToItem(bar, 0, 0)
        const strip = findChild(bar, "topBar")
        verify(!strip.visible)
        bar.topBar = true
        tryCompare(bar, "joinedUp", true)
        compare(strip.height, 40)
        // The blocks are at the bar's ends, as tall as the bar, and have no outline of their own.
        tryCompare(left, "height", 40)
        compare(left.mapToItem(bar, 0, 0), Qt.point(bar.gap, 0))
        compare(right.mapToItem(bar, right.width, 0), Qt.point(1600 - bar.gap, 0))
        verify(!findChild(left, "podShape").visible)
        // All of the bar takes the clicks, not what's below it.
        compare(bar.shapes[0].rect, Qt.rect(0, 0, 1600, 40))
        let asked = 0
        bar.doubleClicked.connect(() => asked++)
        mouseDoubleClickSequence(strip, 400, 20)
        compare(asked, 1)
        bar.topBar = false
        tryCompare(strip, "visible", false)
        tryCompare(left, "height", 32)
        tryVerify(() => left.mapToItem(bar, 0, 0) === from || Qt.point(from.x, from.y) === left.mapToItem(bar, 0, 0))
        verify(findChild(left, "podShape").visible)
    }
    function test_the_top_bar_folds_behind_a_full_screen_app() {
        const bar = make(["date"], { topBar: true })
        tryCompare(bar, "stripBottom", 32)
        bar.folded = true
        tryCompare(bar, "stripBottom", 0)
        tryCompare(bar.shapes, "length", 0)
        bar.folded = false
        tryCompare(bar, "stripBottom", 32)
    }
    function test_a_block_opens_out_below_the_top_bar() {
        const bar = make(["claude"], { topBar: true })
        const block = pod(bar, "left0") || pod(bar, "right0")
        tryCompare(bar, "joinedUp", true)
        mouseMove(block, block.width / 2, 16)
        tryCompare(block, "expanded", true)
        const outline = findChild(block, "podShape")
        tryVerify(() => outline.visible && outline.y === 32 && outline.ear === bar.earSize)
        compare(outline.topR, 0)
        mouseMove(bar, 5, 400)
    }
    function test_no_corners_below_a_see_through_bar() {
        const bar = make([], { topBar: true })
        const strip = findChild(bar, "topBar")
        tryCompare(strip, "corner", bar.cornerRadius)
        bar.fillOpacity = 0.8
        compare(strip.corner, 0)
        bar.fillOpacity = 1
        bar.roundScreen = false
        compare(strip.corner, 0)
    }
    function test_joined_makes_one_block_per_side() {
        const bar = make(["claude", "date", "battery"], { joined: true })
        settled(pod(bar, "left0"))
        verify(!pod(bar, "left1"))
        verify(findChild(pod(bar, "left0"), "addon-claude"))
        verify(findChild(pod(bar, "left0"), "addon-date"))
    }
    function test_the_date_takes_the_weather_in() {
        let list = on(A.parse(""), ["date", "weather"])
        verify(A.withDate(list, "weather"))
        verify(A.withDate(list, "clock"))
        compare(A.blocks(list, "right", false), [])
        list = A.setOption(list, "date", "weather", false)
        compare(A.blocks(list, "right", false), [["weather"]])
        // Switched off, the date takes nothing from the island.
        verify(!A.withDate(on(A.parse(""), ["weather"]), "clock"))

        const bar = make(["date"])
        bar.now = new Date(2026, 11, 22, 13, 5)
        const block = settled(pod(bar, "left0"))
        compare(findChild(block, "addonTime").text, "13:05")
        verify(findChild(block, "addonTemperature").visible)
        const wide = block.width
        bar.addons = A.setOption(bar.addons, "date", "weather", false)
        tryVerify(() => block.width < wide)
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
    function labels(item) {
        const out = []
        const walk = i => { if (i.visible) { if (i.text !== undefined && i.font !== undefined && i.text !== "") out.push(i.text); for (const c of i.children) walk(c) } }
        walk(item)
        return out
    }
    function test_more_about_the_computer() {
        const list = on(A.parse(""), ["system"]).map(a => a.id === "system" ? Object.assign({}, a, { options: { cpu: true, memory: false, heat: false, clock: true, disk: true, network: true, uptime: true } }) : a)
        const bar = make([], { addons: list })
        const found = labels(settled(pod(bar, "right0")))
        for (const text of ["12%", "3.2 GHz", "61%", "2.4 MB/s", "88 KB/s", "On for 2 h"])
            verify(found.includes(text), text + " in " + found)
        verify(!found.includes("RAM"))
    }
    function test_the_graphics_card() {
        const bar = make(["gpu"])
        const block = settled(pod(bar, "right0"))
        compare(labels(block), ["GPU", "13%", "62°"])
        // The very edge counts too.
        mouseClick(block, 3, 16)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        const found = labels(popup)
        verify(found.includes("GeForce RTX 3050") && found.includes("Memory") && found.includes("11 W"), found)
        // This one doesn't tell its fan's speed.
        verify(!found.includes("Fan"))
        fakeGpu.asleep = true
        compare(labels(block), ["GPU asleep"])
        fakeGpu.asleep = false
    }
    function test_session_asks_before_closing_everything() {
        fakeSession.ran = []
        const bar = make(["session"])
        const block = settled(pod(bar, "right0"))
        mouseClick(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        const press = name => { const i = findChild(popup, name); mouseMove(i, 20, 15); mouseClick(i, 20, 15) }
        press("session-shutdown")
        compare(fakeSession.ran, [])
        tryCompare(findChild(popup, "session-shutdown"), "height", 76)
        press("sessionNo-shutdown")
        compare(fakeSession.ran, [])
        tryCompare(findChild(popup, "session-shutdown"), "height", 36)
        press("session-shutdown")
        tryCompare(findChild(popup, "session-shutdown"), "height", 76)
        press("sessionYes-shutdown")
        compare(fakeSession.ran, ["shutdown"])
        verify(!bar.popupOpen)
        tryCompare(popup, "visible", false)
        mouseClick(block)
        tryCompare(popup, "grown", 1)
        press("session-lock")
        compare(fakeSession.ran, ["shutdown", "lock"])
    }
    function test_the_profile() {
        const bar = make(["profile"], { addons: A.setOption(A.setOption(on(A.parse(""), ["profile"]), "profile", "nickname", "nina"), "profile", "nick", true) })
        const block = settled(pod(bar, "right0"))
        compare(labels(block), ["Ana Reis", "@nina"])
        mouseClick(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(labels(popup), ["Ana Reis", "@nina", "ana@desk", "On for 2 h"])
    }
    // The card on its way out must not read the options of the addon that takes its place.
    function test_from_the_profile_to_another_addon() {
        failOnWarning(/TypeError/)
        const bar = make(["profile", "session"])
        mouseClick(settled(pod(bar, "right0")))
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        mouseClick(settled(pod(bar, "right1")))
        tryVerify(() => findChild(popup, "session-lock") !== null)
        mouseClick(pod(bar, "right0"))
        tryVerify(() => labels(popup).includes("ana@desk"))
    }
    function test_the_music() {
        pressed = []
        volumeSteps = 0
        const island = playing({})
        const bar = make(["music"], { island: island })
        const block = settled(pod(bar, "left0"))
        compare(findChild(block, "addonSong").text, "Evaluasi  ·  Hindia")
        mouseClick(findChild(block, "addonPlayPause"))
        compare(pressed, ["pause"])
        verify(!bar.popupOpen)
        const song = findChild(block, "addonSong")
        mouseWheel(song, 5, 5, 0, 120)
        verify(volumeSteps > 0)
        mouseClick(song)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        verify(bar.wantsSong)
        // Nothing playing: no block, and no popup left behind.
        island.player = null
        tryCompare(block, "visible", false)
    }
    Component {
        id: lyricsFake
        QtObject {
            property bool enabled: true
            property bool wanted: false
            property string state: "synced"
            property var lines: [{ ms: 0, text: "First line" }, { ms: 60000, text: "Second line" }]
            property string plain: ""
        }
    }
    function test_the_line_being_sung() {
        const island = playing({})
        island.lyrics = createTemporaryObject(lyricsFake, tc)
        const bar = make(["music"], { island: island })
        const song = findChild(settled(pod(bar, "left0")), "addonSong")
        verify(bar.wantsLyrics)
        tryCompare(song, "text", "First line")
        const wide = song.width
        island.songClock.moveTo(61000000)
        tryCompare(song, "text", "Second line")
        compare(song.width, wide)
        bar.addons = A.setOption(bar.addons, "music", "lyrics", false)
        verify(!bar.wantsLyrics)
        compare(song.text, "Evaluasi  ·  Hindia")
    }
    function test_the_island_drops_the_music_only_while_the_block_has_it() {
        const island = playing({})
        tryCompare(island, "activity", "music")
        island.musicMoved = true
        tryVerify(() => !island.musicShown)
        island.musicMoved = false
        tryVerify(() => island.musicShown)
    }
    function test_a_panel_tab_on_its_own() {
        const island = playing(null)
        const bar = make(["mixer", "timer", "notes", "updates", "rosary"], { island: island })
        // No updates and no rosary: no blocks for them.
        settled(pod(bar, "right0"))
        compare([0, 1, 2, 3, 4].filter(i => { const p = pod(bar, "right" + i); return p && p.visible }).length, 3)
        island.updates = 4
        tryVerify(() => labels(bar).includes("4"))
        for (const id of ["timer", "mixer", "notes"]) {
            const chip = findChild(bar, "addon-" + id)
            mouseMove(chip, 5, 10)
            mouseClick(chip)
            const popup = findChild(bar, "addonPopup")
            tryCompare(popup, "grown", 1)
            compare(bar.popupAddon, id)
            verify(!findChild(popup, "tabs").visible)
            verify(popup.y + popup.height <= bar.height, id)
            compare(bar.wantsKeyboard, id === "notes")
            // Opened by pointing at it, it leaves the keys alone until it's used.
            bar.peeking = true
            verify(!bar.wantsKeyboard)
            bar.peeking = false
            compare(bar.wantsKeyboard, id === "notes")
            bar.closePopup()
            tryCompare(popup, "visible", false)
        }
        verify(!island.open)
    }

    function test_the_date_opens_its_own_popup() {
        const bar = make(["claude", "date"])
        const block = settled(pod(bar, "left1"))
        const popup = findChild(bar, "addonPopup")
        const claudeX = pod(bar, "left0").mapToItem(bar, 0, 0).x
        verify(!popup.visible)
        compare(bar.shapes.length, 2)
        mouseClick(block)
        tryCompare(popup, "grown", 1)
        // It takes clicks where it is, below the blocks, which stay where they were.
        compare(bar.shapes.length, 3)
        verify(popup.y > 32 && popup.height > 200 && popup.y + popup.height <= bar.height)
        compare(pod(bar, "left0").mapToItem(bar, 0, 0).x, claudeX)
        verify(findChild(popup, "agendaMonth"))
        verify(findChild(popup, "agendaNext"))

        // It stays while pointed at, a picked day included, and closes once left.
        const month = findChild(popup, "agendaMonth")
        const cell = month.cells[10]
        mouseMove(month, 100, 100)
        mouseMove(month, 110, 110)
        mouseClick(findChild(month, "day-" + cell.y + "-" + (cell.m + 1) + "-" + cell.d))
        verify(month.selected !== null)
        compare(findChild(popup, "agendaNext").day.getDate(), month.selected.d)
        wait(700)
        verify(bar.popupOpen)
        mouseMove(tc, 1500, 440)
        tryCompare(popup, "visible", false, 2000)

        // A second click closes it, and so does the island's panel.
        mouseClick(block)
        verify(bar.popupOpen)
        mouseClick(block)
        verify(!bar.popupOpen)
        mouseClick(block)
        bar.panelOpen = true
        verify(!bar.popupOpen)
    }
    function test_the_popup_stays_on_the_screen() {
        const bar = make(["date"], { place: "edges", pill: true })
        mouseClick(settled(pod(bar, "left0")))
        tryCompare(findChild(bar, "addonPopup"), "x", 8)
        bar.closePopup()
        bar.addons = A.change(bar.addons, "date", { side: "right" })
        const right = settled(pod(bar, "right0"))
        tryVerify(() => right.mapToItem(bar, right.width, 0).x === 1600 - bar.gap)
        mouseClick(right)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(popup.x + popup.width, 1592)
    }
    function test_the_popup_grows_out_of_its_block() {
        const bar = make(["gpu", "profile"])
        const block = settled(pod(bar, "right0"))
        const popup = findChild(bar, "addonPopup")
        mouseMove(block, 20, 16)
        mouseClick(block)
        // Under the block at first, then past its size and back, like the island.
        let widest = 0
        verify(popup.height < 60 && popup.width < block.width + 40)
        tryVerify(() => { widest = Math.max(widest, popup.width); return popup.grown === 1 }, 2000)
        verify(widest > popup.cardW)
        compare(popup.y, bar.barHeight + 8)
        // The other one's popup takes over from here, without closing first.
        const before = popup.width
        const other = settled(pod(bar, "right1"))
        mouseMove(other, 20, 16)
        mouseClick(other)
        compare(popup.grown, 1)
        verify(Math.abs(popup.width - before) < Math.abs(popup.plan.w + 40 - before))
        tryCompare(popup, "width", popup.plan.w + 40)
        bar.closePopup()
        tryVerify(() => popup.grown > 0 && popup.grown < 1)
        tryCompare(popup, "visible", false)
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
        tryVerify(() => block.height > 80 && findChild(block, "usageDetail").opacity === 1, 2000)
        // It grows away from the island.
        compare(block.mapToItem(bar, block.width, 0).x, right)
        fakeClaude.refreshed = 0
        mouseClick(block, block.width - 30, 16)
        compare(fakeClaude.refreshed, 1)
        mouseMove(tc, 1500, 400)
        tryCompare(block, "height", 32)
    }

    Component { id: detailComp; UsageDetail { x: 20; y: 100 } }
    function test_reset_times_never_run_into_the_name() {
        const accounts = [{ id: "1", name: "Work", status: "ok", limits: [{ key: "session", percent: 42, resetsAt: 7800 }] }]
        const detail = createTemporaryObject(detailComp, tc, { accounts: accounts, now: 0, width: 170 })
        const reset = findChild(detail, "usageReset")
        verify(reset.width < 120)
        const short = reset.contentWidth
        verify(short > 30 && short <= reset.width)
        // With room for it, the whole sentence.
        detail.width = 300
        tryVerify(() => reset.contentWidth > short)
    }

    // --- Hours, desktops and phone ---

    Component {
        id: hoursComp
        HoursSource { language: "en" }
    }
    function test_the_next_hour_and_the_days_list() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.reset()
        const at = (h, m) => new Date(2026, 11, 22, h, m)
        // The Hours on Home are off; the addon has its own switch.
        verify(!prefs.catholic.hours)
        const source = createTemporaryObject(hoursComp, tc, { prefs: prefs, now: () => at(15, 18) })
        const bar = make(["hours"], { hours: source, now: at(15, 18) })
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonHour").text, "Vespers 18:00")
        prefs.catholic.hourTimes = ["06:00", "07:00", "09:00", "12:00", "15:00", "17:30", "21:00"]
        compare(findChild(block, "addonHour").text, "Vespers 17:30")
        bar.now = at(17, 30)
        compare(findChild(block, "addonHour").text, "Compline 21:00")
        // After the last one, tomorrow's first.
        bar.now = at(22, 0)
        compare(findChild(block, "addonHour").text, "Office of Readings 06:00")
        source.language = "pt"
        compare(findChild(block, "addonHour").text, "Ofício das Leituras 06:00")
        source.language = "en"
        bar.now = at(15, 18)
        let opened = ""
        bar.linkRequested.connect(url => opened = url)
        press(block)
        tryVerify(() => findChild(bar, "hoursPopup"))
        // Opening it takes the real time.
        bar.now = at(15, 18)
        const card = findChild(bar, "hoursPopup")
        card.tick++
        compare(card.times.map(t => t.key), ["readings", "lauds", "sext", "vespers", "compline"])
        compare(card.nextKey, "vespers")
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        press(findChild(card, "hourRow-lauds"))
        compare(opened, "https://universalis.com/lauds.htm")
        verify(!bar.popupOpen)
        // None left to pray: no block.
        prefs.catholic.hoursOff = ["readings", "lauds", "terce", "sext", "none", "vespers", "compline"]
        tryVerify(() => bar.shapes.length === 0)
        prefs.reset()
    }

    QtObject {
        id: fakeDesktops
        property var desktops: []
        property string current: ""
        property var calls: []
        function activate(id) { calls = calls.concat([id]); current = id }
        function step(by) { calls = calls.concat([by]) }
    }
    function test_desktops_data() { return [{ tag: "dots" }, { tag: "numbers" }, { tag: "names" }] }
    function test_desktops(d) {
        fakeDesktops.desktops = [{ id: "a", name: "Work" }, { id: "b", name: "Mail" }, { id: "c", name: "A very long name for one desktop, indeed" }]
        fakeDesktops.current = "a"
        fakeDesktops.calls = []
        mouseMove(tc, 1500, 455)
        const bar = make([], { addons: A.setOption(on(A.parse(""), ["desktops"]), "desktops", "style", d.tag), desktops: fakeDesktops })
        const block = settled(pod(bar, "left0"))
        const glow = findChild(block, "desktopGlow")
        const mark = id => findChild(block, "desktop-" + id)
        tryVerify(() => glow.x === mark("a").x && glow.width === mark("a").width)
        wait(50)
        // It glides there rather than jumping.
        press(mark("c"))
        compare(fakeDesktops.calls, ["c"])
        verify(glow.x < mark("c").x)
        let between = false
        tryVerify(() => { between = between || (glow.x > mark("a").x && glow.x < mark("c").x); return glow.x === mark("c").x })
        verify(between)
        compare(glow.width, mark("c").width)
        mouseWheel(block, block.width / 2, 16, 0, -120)
        mouseWheel(block, block.width / 2, 16, 0, 120)
        compare(fakeDesktops.calls, ["c", 1, -1])
        fakeDesktops.desktops = [{ id: "c", name: "Play" }, { id: "d", name: "New" }]
        tryVerify(() => mark("d") && !mark("a") && glow.x === mark("c").x)
        fakeDesktops.desktops = []
        tryVerify(() => bar.shapes.length === 0)
    }

    QtObject {
        id: fakePrices
        property var rows: []
    }
    QtObject {
        id: fakeNews
        property bool on: true
        property string note: ""
        property var rows: []
    }
    function test_news_under_the_prices() {
        fakePrices.rows = [{ id: "a", name: "Gold", kind: "metal", logo: "", short: "Gold", symbol: "XAU", price: "$4", brief: "$4", change: 1, points: [], old: false, note: "", problem: "" }]
        fakeNews.rows = []
        fakeNews.note = "Looking for news…"
        const bar = make(["prices"], { prices: fakePrices, news: fakeNews })
        let opened = ""
        bar.linkRequested.connect(url => opened = url)
        press(settled(pod(bar, "right0")))
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(findChild(bar, "newsNote").text, "Looking for news…")
        fakeNews.note = ""
        fakeNews.rows = [{ title: "Gold <b>up</b>", link: "https://news.google.com/1", note: "Gold · S · 1 h ago" }]
        tryVerify(() => findChild(bar, "news-0") !== null)
        const entry = findChild(bar, "news-0")
        compare(findChild(entry, "newsHeadline").textFormat, Text.PlainText)
        tryVerify(() => entry.height > 0 && !popup.switching)
        mouseClick(entry)
        compare(opened, "https://news.google.com/1")
        tryCompare(popup, "open", false)
        fakePrices.rows = []
    }
    function test_prices() {
        const row = (id, name, price, more) => Object.assign({ id: id, name: name, kind: "us", logo: "", short: name, symbol: id, price: price, brief: price, change: 1.5, points: [[0, 1], [1, 2]], old: false, note: "", problem: "" }, more)
        fakePrices.rows = []
        const bar = make(["prices"], { prices: fakePrices })
        compare(bar.shapes.length, 0)
        fakePrices.rows = [row("a", "Gold", "$4,000"), row("b", "PETR4", "R$40", { old: true, note: "Price from 2 h ago" })]
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonPrice").text, "$4,000")
        press(block)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        const second = findChild(bar, "price-b")
        compare(findChild(second, "priceNow").text, "R$40")
        compare(findChild(second, "priceNote").text, "Price from 2 h ago")
        verify(findChild(second, "priceChart").visible)
        verify(!findChild(findChild(bar, "price-a"), "priceNote").visible)
    }

    QtObject {
        id: fakePhones
        property bool enabled: true
        property bool available: true
        property var devices: []
        property var calls: []
        function run(id, action) { calls = calls.concat([id + " " + action]) }
    }
    function test_phone() {
        const phone = (props) => Object.assign({ id: "p", name: "Phone", type: "phone", reachable: true, battery: 80, charging: false, actions: ["ring", "file"] }, props)
        const tablet = { id: "t", name: "Tablet", type: "tablet", reachable: false, battery: -1, charging: false, actions: [] }
        fakePhones.calls = []
        fakePhones.devices = [tablet]
        const bar = make(["phone"], { phones: fakePhones })
        compare(bar.shapes.length, 0)
        fakePhones.devices = [tablet, phone()]
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonPhone").text, "80%")
        const plain = String(findChild(block, "addonPhoneRing").tint)
        fakePhones.devices = [tablet, phone({ charging: true })]
        verify(String(findChild(block, "addonPhoneRing").tint) !== plain)
        press(block)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        const row = findChild(bar, "phone-p")
        compare(findChild(row, "phoneState").text, "80%, charging")
        compare(findChild(findChild(bar, "phone-t"), "phoneState").text, "Out of reach")
        verify(findChild(row, "phoneAction-ring"))
        verify(!findChild(row, "phoneAction-clipboard"))
        verify(!findChild(findChild(bar, "phone-t"), "phoneAction-ring"))
        press(findChild(row, "phoneAction-ring"))
        compare(fakePhones.calls, ["p ring"])
        verify(bar.popupOpen)
        press(findChild(row, "phoneAction-file"))
        compare(fakePhones.calls, ["p ring", "p file"])
        verify(!bar.popupOpen)
        fakePhones.devices = []
        tryVerify(() => bar.shapes.length === 0)
    }

    QtObject {
        id: fakeBluetooth
        property bool available: true
        property bool powered: true
        property bool canPair: true
        property var paired: []
        property var calls: []
        function toggle(path) { calls = calls.concat([path]) }
        function setPowered(on) { calls = calls.concat([on ? "on" : "off"]) }
        function pair() { calls = calls.concat(["pair"]) }
    }
    function test_what_the_bluetooth_block_shows() {
        const d = (name, connected, battery) => ({ path: "/" + name, name: name, icon: "audio-headset", connected: connected, battery: battery, busy: false, failed: false })
        const all = { always: true, percent: true, name: false }
        const shown = (paired, options, more) => A.bluetoothShown(Object.assign({ available: true, powered: true, paired: paired }, more), options || all)
        compare(A.bluetoothShown(null, all), null)
        compare(shown([d("Buds", true, 80)], all, { available: false }), null)
        // The one that runs out first, with the others counted.
        const least = shown([d("Buds", true, 80), d("Mouse", true, 12), d("Pad", true, -1), d("Far", false, 5)])
        compare([least.name, least.battery, least.more], ["Mouse", 12, 2])
        compare(shown([d("Pad", true, -1)]).battery, -1)
        verify(shown([d("Far", false, -1)]).dim)
        compare(shown([d("Far", false, -1)], { always: false }), null)
        verify(shown([], all, { powered: false }).dim)
        compare(A.bluetoothState(d("Buds", true, 80)), "80%")
        compare(A.bluetoothState(d("Pad", true, -1)), "Connected")
        compare(A.bluetoothState(d("Far", false, -1)), "")
        compare(A.bluetoothState(Object.assign(d("Far", false, -1), { busy: true })), "Connecting…")
        compare(A.bluetoothState(Object.assign(d("Far", false, -1), { failed: true })), "Couldn't connect")
    }
    function test_bluetooth() {
        const d = (path, props) => Object.assign({ path: path, name: "Device " + path, icon: "audio-headset", connected: false, battery: -1, busy: false, failed: false }, props)
        fakeBluetooth.calls = []
        fakeBluetooth.powered = true
        fakeBluetooth.available = false
        const bar = make(["bluetooth"], { bluetooth: fakeBluetooth })
        compare(bar.shapes.length, 0)
        fakeBluetooth.available = true
        fakeBluetooth.paired = [d("a", { connected: true, battery: 60 }), d("b")]
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonBluetoothBattery").text, "60%")
        verify(!findChild(block, "addonBluetoothMore").visible)
        press(block)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        const row = findChild(bar, "bluetooth-b")
        press(row)
        compare(fakeBluetooth.calls, ["b"])
        fakeBluetooth.paired = [d("a", { connected: true, battery: 60 }), d("b", { busy: true })]
        // The same row, still under the pointer.
        compare(findChild(bar, "bluetooth-b"), row)
        compare(findChild(row, "rowState").text, "Connecting…")
        press(findChild(bar, "bluetoothPower"))
        compare(fakeBluetooth.calls, ["b", "off"])
        fakeBluetooth.powered = false
        verify(findChild(bar, "bluetoothNone").visible)
        verify(!findChild(bar, "bluetoothPair").visible)
        fakeBluetooth.powered = true
        tryVerify(() => findChild(bar, "bluetoothPair").visible)
        press(findChild(bar, "bluetoothPair"))
        compare(fakeBluetooth.calls, ["b", "off", "pair"])
        verify(!bar.popupOpen)
    }

    QtObject {
        id: fakeNetwork
        property bool available: true
        property bool hasWifi: true
        property bool wifiOn: true
        property bool wifiBlocked: false
        property bool scanning: false
        property string way: "wifi"
        property string internet: "full"
        property string importError: ""
        property QtObject neighbours: QtObject {
            property bool installed: false
            property var fresh: []
            property int refreshed: 0
            property var opened: []
            function refresh() { ++refreshed }
            function open(page) { opened = opened.concat([page]) }
        }
        property var wifi: []
        property var wired: []
        property var vpns: []
        property var prompt: ({})
        property var calls: []
        function called(what) { calls = calls.concat([what]) }
        function scan() {}
        function cancelPrompt() { prompt = {} }
        function clearImportError() {}
        function toggleWifi(name) { called("wifi " + name); prompt = { name: name, minimum: 8, wrong: false } }
        function join(password) { called("join " + password); prompt = {} }
    }
    function test_what_the_network_block_shows() {
        const net = more => Object.assign({ name: "Home", strength: 90, security: "password", known: true, connected: true, busy: false, failed: false }, more)
        const port = more => Object.assign({ path: "p", name: "eth0", plugged: true, connected: true, busy: false, failed: false, speed: 1000 }, more)
        const all = more => Object.assign({ available: true, hasWifi: true, wifiOn: true, way: "wifi", internet: "full", wifi: [net()], wired: [], vpns: [] }, more)
        compare(A.networkShown(null), null)
        compare(A.networkShown(all({ available: false })), null)
        compare(A.networkShown(all()), { icon: "qrc:/data/network/wifi-4.svg", name: "Home", vpn: false, dim: false })
        compare(A.networkShown(all({ way: "wired", vpns: [{ connected: true }] })), { icon: "qrc:/data/network/cable.svg", name: "Cable", vpn: true, dim: false })
        verify(A.networkShown(all({ way: "", wifi: [] })).dim)
        // The panel's button.
        const button = (more, on) => { const b = A.networkButton(more ? all(more) : null, on); return [b.icon.slice(18, -4), b.on, b.label, b.hint.slice(-5)] }
        compare(button(null, true), ["wifi-4", true, "Wi-Fi", ""])
        compare(button(null, false), ["wifi-off", false, "Wi-Fi", ""])
        compare(button({ hasWifi: true }, true), ["wifi-4", true, "Network · Home", " off)"])
        compare(button({ hasWifi: true, way: "", wifi: [] }, true), ["wifi-0", true, "Network", " off)"])
        compare(button({ hasWifi: true, way: "", wifi: [] }, false), ["wifi-off", false, "Network", "i on)"])
        compare(button({ hasWifi: true, way: "wired" }, false), ["cable", true, "Network · Cable", "i on)"])
        compare(button({ hasWifi: false, way: "" }, true), ["cable-off", false, "Network", ""])
        compare(A.signalIcon(-1), "qrc:/data/network/wifi-0.svg")

        compare(A.wifiState(net(), false), "Connected")
        compare(A.wifiState(net(), true), "Disconnect")
        compare(A.wifiState(net({ connected: false }), false), "Saved")
        compare(A.wifiState(net({ connected: false, strength: -1 }), false), "Out of reach")
        compare(A.wifiState(net({ connected: false, busy: true }), true), "Connecting…")
        compare(A.wifiState(net({ connected: false, failed: true }), false), "Couldn't connect")
        compare(A.portState(port({ connected: false, plugged: false }), true), "No cable")
        compare(A.speedText(2500), "2.5 Gb/s")
        compare(A.speedText(100), "100 Mb/s")

        compare(A.networkSummary("wifi", all(), null), "Home")
        compare(A.networkSummary("wifi", all({ internet: "portal" }), null), "Needs a sign-in")
        compare(A.networkSummary("wifi", all({ wifiOn: false, wifi: [] }), null), "Off")
        compare(A.networkSummary("wired", all(), null), "No port")
        compare(A.networkSummary("wired", all({ wired: [port()], way: "wired" }), null), "1 Gb/s")
        compare(A.networkSummary("vpn", all(), null), "None yet")
        compare(A.networkSummary("vpn", all({ vpns: [{ name: "a", connected: true }, { name: "b", connected: true }] }), null), "2 connected")
        compare(A.networkSummary("proxy", all(), { mode: "manual", http: "", socks: "h:1" }), "h:1")
        compare(A.networkSummary("proxy", all(), { mode: "off" }), "Off")
    }
    // Waldrich Network: a dot on the block, and a line that opens its window. Without it, nothing.
    function test_network_devices() {
        compare(A.newDevices(null), 0)
        compare(A.newDevices({ available: true }), 0)
        fakeNetwork.available = true
        fakeNetwork.prompt = {}
        fakeNetwork.wifi = []
        const island = playing(null)
        island.network = fakeNetwork
        const bar = make(["network"], { network: fakeNetwork, island: island })
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        verify(!findChild(block, "addonNetworkNew").visible)
        press(block)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        const more = findChild(bar, "networkMore")
        verify(!more.visible)
        verify(fakeNetwork.neighbours.refreshed > 0)
        fakeNetwork.neighbours.installed = true
        tryVerify(() => more.visible)
        compare(findChild(bar, "networkMoreText").text, "Traffic and devices…")
        tryVerify(() => more.y >= 180)
        verify(280 <= more.parent.parent.height, "it fits below the four, with Proxy")
        press(more)
        fakeNetwork.neighbours.fresh = ["Espressif Inc. · 192.0.2.50"]
        verify(findChild(block, "addonNetworkNew").visible)
        compare(findChild(bar, "networkMoreText").text, "1 new device…")
        press(more)
        fakeNetwork.neighbours.fresh = ["a", "b"]
        compare(findChild(bar, "networkMoreText").text, "2 new devices…")
        compare(fakeNetwork.neighbours.opened, ["traffic", "devices"])
        fakeNetwork.neighbours.installed = false
        fakeNetwork.neighbours.fresh = []
    }
    function test_network() {
        const n = (name, more) => Object.assign({ name: name, strength: 80, security: "password", minimum: 8, known: false, connected: false, busy: false, failed: false, address: "" }, more)
        fakeNetwork.available = false
        fakeNetwork.calls = []
        fakeNetwork.wifi = [n("Home", { connected: true, known: true }), n("New")]
        const island = playing(null)
        island.network = fakeNetwork
        const bar = make(["network"], { network: fakeNetwork, island: island })
        compare(bar.shapes.length, 0)
        fakeNetwork.available = true
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        verify(!findChild(block, "addonNetworkVpn").visible)
        fakeNetwork.vpns = [{ path: "v", name: "Company", kind: "OpenVPN", external: false, connected: true, busy: false, failed: false }]
        tryVerify(() => findChild(block, "addonNetworkVpn").visible)
        press(block)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        // The panel's own tab, password and all.
        press(findChild(bar, "wifi-New"))
        const field = findChild(bar, "wifiPassword")
        tryVerify(() => field.activeFocus)
        verify(bar.wantsKeyboard)
        for (const c of "12345678")
            keyClick(c)
        verify(bar.popupOpen)
        keyClick(Qt.Key_Return)
        compare(fakeNetwork.calls, ["wifi New", "join 12345678"])
        tryVerify(() => !bar.wantsKeyboard)
    }

    QtObject {
        id: fakeScreens
        property bool needsTool: false
        property var displays: []
        property int refreshed: 0
        property var calls: []
        function refresh() { ++refreshed }
        function setPercent(id, percent) {
            calls = calls.concat([id + " " + percent])
            displays = displays.map(d => d.id === id ? Object.assign({}, d, { percent: percent }) : d)
        }
        function step(steps) { calls = calls.concat(["step " + steps]) }
    }
    QtObject {
        id: fakeNight
        property bool available: true
        property bool on: false
        property int warmth: 40
        property bool tinting: on
        property bool paused: false
        property real nextChange: 0
        property var calls: []
        function refresh() {}
        function setOn(v) { on = v }
        function setWarmth(w) { warmth = w; on = true }
        function step(steps) { calls = calls.concat([steps]) }
    }
    function test_what_the_light_addons_say() {
        compare(A.brightnessText([{ percent: 80 }, { percent: -1 }, { percent: 60 }]), "80% · 60%")
        compare(A.screensMissing(null), "")
        compare(A.screensMissing({ needsTool: false, displays: [{}] }), "")
        verify(A.screensMissing({ needsTool: true, displays: [{}] }).includes("ddcutil"))
        verify(A.screensMissing({ needsTool: false, displays: [] }) !== "")
        const at = new Date(2026, 0, 1, 18, 5).getTime()
        const state = p => A.nightState(Object.assign({ on: true, paused: false, tinting: true, nextChange: 0 }, p), false)
        compare(state({ on: false }), "Off")
        compare(state({}), "On")
        compare(state({ nextChange: at }), "On until " + L.clockTime(new Date(at), false))
        compare(state({ tinting: false, nextChange: at }), "Starts at " + L.clockTime(new Date(at), false))
        compare(state({ tinting: false, paused: true }), "Paused")
    }
    function test_brightness() {
        fakeScreens.displays = []
        fakeScreens.calls = []
        const bar = make(["brightness"], { screens: fakeScreens })
        compare(bar.shapes.length, 0)
        fakeScreens.displays = [{ id: "a", name: "Laptop", internal: true, percent: 80 }, { id: "b", name: "Desk", internal: false, percent: 60 }, { id: "c", name: "Mute", internal: false, percent: -1 }]
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonBrightness").text, "80% · 60%")
        const chip = findChild(bar, "addon-brightness")
        mouseWheel(chip, chip.width / 2, chip.height / 2, 0, 120)
        compare(fakeScreens.calls, ["step 1"])
        const before = fakeScreens.refreshed
        press(block)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        compare(fakeScreens.refreshed, before + 1)
        compare(findChild(findChild(bar, "screen-c"), "screenPercent").text, "No answer")
        verify(!findChild(findChild(bar, "screen-c"), "screenSlider").enabled)
        const slider = findChild(findChild(bar, "screen-b"), "screenSlider")
        // The other half isn't here.
        verify(!findChild(bar, "nightSwitch").visible)
        fakeScreens.calls = []
        mousePress(slider, slider.width * 0.25, slider.height / 2)
        compare(fakeScreens.calls, ["b 25"])
        // Still held, with the pointer far away: the popup stays, and so does the slider.
        mouseMove(bar, 20, 440)
        wait(700)
        verify(bar.popupOpen)
        compare(findChild(findChild(bar, "screen-b"), "screenSlider"), slider)
        mouseRelease(bar, 20, 440)
        tryVerify(() => !bar.popupOpen)
    }
    Component {
        id: logsMock
        QtObject {
            property var failures: []
            property int fresh: 0
            property var log: []
            function open(user, unit) { log.push((user ? "user " : "system ") + unit) }
            function forget() { log.push("forget") }
        }
    }
    function test_failures() {
        const logs = createTemporaryObject(logsMock, tc)
        const one = props => Object.assign({ user: false, unit: "backup.service", name: "backup", reason: "It ended with code 1.", at: Date.now() - 300000, times: 1, old: false, seen: false, running: false }, props)
        const bar = make(["failures"], { island: playing({}), logs: logs })
        // Nothing, or only what was there before: no block.
        compare(bar.shapes.length, 0)
        logs.failures = [one({ old: true, at: 0 })]
        compare(bar.shapes.length, 0)
        logs.failures = [one({ times: 6 }), one({ user: true, unit: "photo.service", name: "<b>photo</b>", running: true }), one({ unit: "old.service", old: true, at: 0 })]
        logs.fresh = 2
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonFailures").text, "2")
        press(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        press(findChild(popup, "failure"))
        compare(logs.log, ["system backup.service"])
        tryCompare(popup, "visible", false)
        press(settled(pod(bar, "right0")))
        tryCompare(popup, "grown", 1)
        press(findChild(popup, "failuresClear"))
        compare(logs.log[1], "forget")
    }
    Component {
        id: storeMock
        QtObject {
            property var state: ({})
            property var log: []
            function open(page) { log.push(page) }
            function look() { log.push("look") }
        }
    }
    function test_store() {
        const store = createTemporaryObject(storeMock, tc)
        const now = props => Object.assign({ count: 0, packages: 0, apps: 0, firmware: 0, checking: false, problem: "", active: false, asking: false, title: "", percent: -1, restart: false }, props)
        const bar = make(["store"], { island: playing({}), store: store })
        compare(bar.shapes.length, 0) // without the app
        store.state = now({})
        compare(bar.shapes.length, 0) // nothing waits
        store.state = now({ count: 13, packages: 12, apps: 1 })
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonStore").text, "13")
        press(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(findChild(popup, "storeWhat").text, "12 packages of the system\n1 Flatpak app")
        press(findChild(popup, "storeLook"))
        compare(store.log, ["look"])
        press(findChild(popup, "storeOpen"))
        compare(store.log[1], "updates")
        tryCompare(popup, "visible", false)
        store.state = now({ count: 13, packages: 12, apps: 1, active: true, percent: 42, title: "<b>The system" })
        compare(findChild(block, "addonStore").text, "42%")
        press(settled(pod(bar, "right0")))
        tryCompare(popup, "grown", 1)
        compare(findChild(popup, "storeJob").text, "<b>The system")
        verify(!findChild(popup, "storeWhat").visible)
        press(findChild(popup, "storeOpen"))
        compare(store.log[2], "job")
        store.state = now({ restart: true }) // done, and that is all that is left to say
        tryVerify(() => bar.shapes.length === 1)
        compare(findChild(block, "addonStore").visible, false)
    }
    Component {
        id: backupMock
        QtObject {
            property var state: ({})
            property var log: []
            function open(page) { log.push(page) }
            function backup() { log.push("now") }
            function stop() { log.push("stopped") }
        }
    }
    function test_backup() {
        const link = createTemporaryObject(backupMock, tc)
        const now = props => Object.assign({ made: true, good: 0, late: false, say: "", waitsSay: "", target: "<b>Blue disk", percent: -1, kind: "", bytes: 0, total: 0 }, props)
        const bar = make(["backup"], { island: playing({}), backup: link })
        compare(bar.shapes.length, 0) // without the app
        link.state = now({ made: false })
        compare(bar.shapes.length, 0) // not set up
        link.state = now({ good: new Date(2026, 11, 24, 12, 5).getTime() })
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        bar.now = new Date(2026, 11, 24, 15, 30)
        compare(findChild(block, "addonBackup").text, "3 h")
        press(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        bar.now = new Date(2026, 11, 24, 15, 30) // the bar sets it each minute
        compare(findChild(popup, "backupWhen").text, "24 Dec, 12:05 · 3 h ago")
        verify(!findChild(popup, "backupWrong").visible)
        compare(findChild(popup, "backupPlace").text, "<b>Blue disk")
        press(findChild(popup, "backupNow"))
        compare(link.log, ["now"])
        link.state = now({ good: 1, kind: "backup", percent: 42 })
        compare(findChild(block, "addonBackup").text, "42%")
        compare(findChild(popup, "backupWhen").text, "Backing up · 42%")
        press(findChild(popup, "backupNow"))
        compare(link.log[1], "stopped")
        link.state = now({ late: true, say: "<b>The disk isn't connected." })
        compare(findChild(block, "addonBackup").text, "Never")
        compare(findChild(popup, "backupWhen").text, "No complete backup yet")
        compare(findChild(popup, "backupWrong").text, "<b>The disk isn't connected.")
        verify(findChild(popup, "backupWrong").visible)
        verify(!findChild(popup, "backupRestore").visible) // nothing to bring back
        link.state = now({ good: 1, waitsSay: "The disk isn't connected." })
        compare(findChild(popup, "backupWaits").text, "The disk isn't connected.")
        verify(!findChild(popup, "backupWrong").visible) // it may be in a drawer all week
        press(findChild(popup, "backupRestore"))
        compare(link.log[2], "restore")
        tryCompare(popup, "visible", false)
    }
    Component {
        id: firewallMock
        QtObject {
            property var state: ({})
            property bool asking: false
            property var log: []
            function open(page) { log.push("open " + page) }
            function turn(on) { log.push("turn " + on) }
            function keep() { log.push("keep") }
            function undo() { log.push("undo") }
        }
    }
    function test_firewall() {
        const link = createTemporaryObject(firewallMock, tc)
        const now = props => Object.assign({ installed: true, answers: true, set: true, on: true, works: true, said: "", until: 0, mine: false }, props)
        const bar = make(["firewall"], { island: playing({}), firewall: link })
        compare(bar.shapes.length, 0) // without the app
        link.state = now({ installed: false, answers: false, set: false, on: false, works: false })
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        const icon = findChild(block, "addonFirewallIcon"), label = findChild(block, "addonFirewall")
        compare(String(icon.source), "security-low-symbolic")
        press(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        const at = name => findChild(popup, name)
        compare(at("firewallSaid").text, "Its engine isn't installed")
        verify(!at("firewallSwitch").visible) // it could turn nothing on
        compare(at("firewallOpen").text, "Set it up…")
        link.state = now({ on: false, works: false })
        compare(label.text, "Off")
        compare(at("firewallSaid").text, "Off: it closes nothing")
        press(at("firewallSwitch"))
        compare(link.log, ["turn true"])
        link.asking = true
        compare(at("firewallSaid").text, "Waiting for the password…")
        link.asking = false
        link.state = now({ until: Date.now() + 20000, mine: true })
        tryVerify(() => /^(19|20) s$/.test(label.text))
        verify(at("firewallTrial").visible && /^It goes back by itself in (19|20) s\.$/.test(at("firewallTrial").text))
        verify(!at("firewallSwitch").visible)
        wait(50)
        press(at("firewallKeep"))
        press(at("firewallUndo"))
        compare(link.log.slice(1), ["keep", "undo"])
        link.state = now({ until: Date.now() + 20000 }) // begun in the window, that answers it
        verify(!at("firewallKeep").visible)
        link.state = now({ blocked: { port: 22, service: "SSH", from: "<b>192.0.2.7", at: Date.now() - 300000 } })
        compare(label.visible, false) // just the icon
        compare(String(icon.source), "security-high-symbolic")
        verify(!at("firewallTrial").visible && !at("firewallWrong").visible)
        bar.now = new Date()
        compare(at("firewallBlocked").text, "Kept out: SSH, from <b>192.0.2.7 · 5 min ago")
        press(at("firewallSwitch"))
        compare(link.log[3], "turn false")
        link.state = now({ works: false, said: "Somebody removed its rules." })
        compare(String(icon.source), "security-low-symbolic")
        compare(String(icon.color), "#ff9f0a")
        compare(at("firewallSaid").text, "On, but it doesn't protect")
        verify(at("firewallWrong").visible)
        wait(50)
        press(at("firewallPrograms"))
        compare(link.log[4], "open programs")
        tryCompare(popup, "visible", false)
    }
    Component {
        id: gamesMock
        QtObject {
            property var state: ({})
            property var log: []
            property real at: 10000000
            function clock() { return at }
            function open(page) { log.push("open " + page) }
            function start(key) { log.push("start " + key) }
            function hold(on) { log.push("hold " + on) }
        }
    }
    function test_games() {
        const link = createTemporaryObject(gamesMock, tc)
        const now = props => Object.assign({ running: [], recent: [], hold: false, holding: false }, props)
        const bar = make(["games"], { island: playing({}), games: link })
        compare(bar.shapes.length, 0) // without the app
        link.state = now({})
        compare(bar.shapes.length, 0) // nothing played yet
        const last = Date.now() - 3 * 86400000
        link.state = now({ recent: [{ key: "steam:70", name: "<b>Half", last: last }, { key: "gog:9", name: "Nine", last: last }] })
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonGames").visible, false) // just the icon
        press(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(findChild(popup, "gameName"), null)
        compare(findChild(popup, "gameHolding").text, "While a game runs")
        press(findChild(popup, "gameHold"))
        compare(link.log, ["hold true"])
        link.state = now({ running: [{ key: "x:1", name: "", from: 10000000 - 3900000 }], hold: true, holding: true })
        compare(findChild(block, "addonGames").text, "1 h 05 min")
        compare(findChild(popup, "gameName").text, "A game") // a hidden one
        compare(findChild(popup, "gameTime").text, "1 h 05 min")
        compare(findChild(popup, "gameHolding").text, "Held until the game ends")
        link.at += 60000
        bar.now = new Date() // the bar sets it each minute
        compare(findChild(block, "addonGames").text, "1 h 06 min")
        compare(findChild(popup, "gameTime").text, "1 h 06 min")
        press(findChild(popup, "gameHold"))
        compare(link.log[1], "hold false")
        link.state = now({ running: [{ key: "x:1", name: "X", from: 0 }], hold: true }) // Plasma's own switch ended it
        compare(findChild(popup, "gameHolding").text, "They come through now")
        link.state = now({ recent: [{ key: "steam:70", name: "<b>Half", last: last }] })
        tryVerify(() => findChild(popup, "gameRecent") !== null)
        wait(50)
        press(findChild(popup, "gameRecent"))
        compare(link.log[2], "start steam:70")
        tryCompare(popup, "visible", false)
        press(block)
        tryCompare(popup, "grown", 1)
        press(findChild(popup, "gamesOpen"))
        compare(link.log[3], "open all")
    }
    Component {
        id: disksMock
        QtObject {
            property var disks: []
            property var log: []
            function open(path) { log.push(path) }
            function look() { log.push("look") }
        }
    }
    function test_disks() {
        const disks = createTemporaryObject(disksMock, tc)
        const one = (path, free, props) => Object.assign({ path: path, name: path.slice(1) || "Computer", size: 500e9, used: 500e9 - free, free: free, level: 0, removable: false, readOnly: false }, props)
        const bar = make(["disks"], { island: playing({}), disks: disks })
        compare(bar.shapes.length, 0) // without the app
        disks.disks = [one("/image", 0, { readOnly: true, level: 0 }), one("/usb", 1e9, { removable: true })]
        compare(bar.shapes.length, 0) // nothing that can fill up by itself
        disks.disks = [one("/", 90e9), one("/<b>data", 60e9), one("/usb", 1e9, { removable: true })]
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonDisks").text, "60 GB")
        disks.disks = [one("/", 9e9, { level: 1 }), one("/<b>data", 1.204e12, { size: 2e12 }), one("/usb", 1e9, { size: 32e9, removable: true, level: 2 })]
        compare(findChild(block, "addonDisks").text, "1 GB")
        press(settled(pod(bar, "right0")))
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        compare(disks.log, ["look"])
        compare(findChild(findChild(popup, "disk"), "diskFree").text, "9 GB of 500 GB")
        compare(L.diskSize(1.204e12) + " of " + L.diskSize(2e12) + ", " + L.diskSize(4.2e6), "1.2 TB of 2 TB, 4 MB")
        press(findChild(popup, "disk"))
        compare(disks.log[1], "/")
        tryCompare(popup, "visible", false)
        press(settled(pod(bar, "right0")))
        tryCompare(popup, "grown", 1)
        press(findChild(popup, "disksClean"))
        compare(disks.log[3], "cleanup")
    }
    function test_jobs() {
        const island = playing({})
        const job = props => Object.assign({ startMs: 0, title: "Extracting Files", descriptionValue1: "/home/ana/a.zip", percent: 40, key: ":1.5 /job" }, props)
        const bar = make(["jobs"], { island: island })
        compare(bar.shapes.length, 0)
        island.jobs = { shown: [job({ waldrichCancel: "/a/Job1" }), job({ title: "Copying", descriptionValue2: "/home/ana/b.iso" })], count: 2, percent: 55 }
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonJobs").text, "2 · 55%")
        press(block)
        const popup = findChild(bar, "addonPopup")
        tryCompare(popup, "grown", 1)
        const asked = []
        island.jobCancelRequested.connect(j => asked.push(j.waldrichCancel))
        press(findChild(popup, "jobCancel"))
        compare(asked, ["/a/Job1"])
        // All of them ended while it's open.
        island.jobs = { shown: [], count: 0, percent: 0 }
        verify(findChild(popup, "jobsNone").visible)
    }
    function test_night_light() {
        fakeNight.available = false
        fakeNight.on = false
        fakeNight.warmth = 40
        const bar = make(["nightlight"], { night: fakeNight })
        compare(bar.shapes.length, 0)
        fakeNight.available = true
        tryVerify(() => bar.shapes.length === 1)
        const block = settled(pod(bar, "right0"))
        compare(findChild(block, "addonNight").text, "Off")
        press(block)
        tryCompare(findChild(bar, "addonPopup"), "grown", 1)
        press(findChild(bar, "nightSwitch"))
        verify(fakeNight.on)
        compare(findChild(block, "addonNight").text, "40%")
        compare(findChild(bar, "nightState").text, "On")
        fakeNight.on = false
        const slider = findChild(bar, "nightSlider")
        mouseClick(slider, slider.width * 0.75, slider.height / 2)
        compare(fakeNight.warmth, 75)
        verify(fakeNight.on)
        compare(findChild(bar, "nightWarmth").text, "75%")
    }
    Component { id: homeComp; HomePanel { width: 824; height: 380; showQuickButtons: false } }
    function test_screens_tab_of_the_panel() {
        fakeScreens.displays = []
        fakeNight.available = false
        const panel = createTemporaryObject(homeComp, tc, { screens: fakeScreens, night: fakeNight })
        verify(!panel.tabKeys.includes("screens"))
        fakeNight.available = true
        fakeScreens.displays = [{ id: "b", name: "Desk", internal: false, percent: 60 }]
        verify(panel.tabKeys.includes("screens"))
        panel.tab = "screens"
        tryVerify(() => findChild(panel, "screen-b") !== null)
        verify(findChild(panel, "nightSwitch").visible)
        verify(panel.fitHeight > 100 && panel.fitHeight < 200)
        const slider = findChild(panel, "screenSlider")
        mouseClick(slider, slider.width / 2, slider.height / 2)
        compare(fakeScreens.displays[0].percent, 50)
        // Nothing left to change: back to Home.
        fakeNight.available = false
        fakeScreens.displays = []
        compare(panel.tab, "home")
    }

    // --- Settings ---

    QtObject {
        id: fakeCodex
        property string assistant: "codex"
        property string name: "Codex"
        property string tint: "#19a784"
        property bool available: true
        property var accounts: [{ id: "codex", name: "Codex", plan: "Free", status: "ok", readAt: 1, limits: [{ key: "window", minutes: 43200, percent: 5, resetsAt: 0 }] }]
        function refresh(force) {}
    }
    function test_order_and_choice_of_assistants() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.reset()
        const item = createTemporaryObject(pageComp, tc, { prefs: prefs, assistants: [fakeClaude, fakeCodex], phones: fakePhones })
        const options = () => A.parse(prefs.addons.list).find(a => a.id === "claude").options
        findChild(item, "arranger").use("claude")
        const bar = make([], { assistants: [fakeClaude, fakeCodex], addons: A.parse(prefs.addons.list) })
        const names = () => findChild(bar, "addon-claude").accounts.map(a => a.name)
        compare(names(), ["Work", "Codex"])
        verify(!findChild(item, "accountUp-1").enabled)
        findChild(item, "accountUp-codex:codex").clicked()
        compare(options().order, ["codex:codex", "1"])
        bar.addons = A.parse(prefs.addons.list)
        compare(names(), ["Codex", "Work"])
        const pick = findChild(item, "addonPick-1")
        pick.toggle()
        pick.toggled()
        compare(options().hidden, ["1"])
        bar.addons = A.parse(prefs.addons.list)
        compare(names(), ["Codex"])
        prefs.reset()
    }
    function test_choosing_prices() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.reset()
        fakePrices.rows = [{ id: "crypto:BTC", problem: "Not found" }]
        const item = createTemporaryObject(pageComp, tc, { prefs: prefs, prices: fakePrices })
        findChild(item, "arranger").use("prices")
        const symbols = () => A.parse(prefs.addons.list).find(a => a.id === "prices").options.items.map(i => i.kind + ":" + i.symbol)
        compare(symbols(), ["crypto:BTC"])
        compare(findChild(item, "priceProblem-crypto:BTC").text, "Not found")
        const add = (kind, text) => {
            const box = findChild(item, "priceKind")
            box.currentIndex = box.indexOfValue(kind)
            findChild(item, "priceSymbol").text = text
            findChild(item, "priceAdd").clicked()
        }
        const key = findChild(item, "priceKey-brapi")
        verify(!key.visible)
        add("metal", "gold bar")
        verify(findChild(item, "priceWrong").visible)
        add("b3", "petr4.sa")
        verify(!findChild(item, "priceWrong").visible)
        add("us", "aapl")
        add("us", "AAPL")
        compare(symbols(), ["crypto:BTC", "b3:PETR4", "us:AAPL"])
        verify(key.visible)
        key.text = " mine "
        key.editingFinished()
        compare(prefs.prices.brapi, "mine")
        findChild(item, "priceUp-us:AAPL").clicked()
        findChild(item, "priceRemove-crypto:BTC").clicked()
        compare(symbols(), ["us:AAPL", "b3:PETR4"])
        // The key is the user's own data, and isn't in the addon's options.
        verify(!prefs.addons.list.includes("mine"))
        prefs.reset()
        compare(prefs.prices.brapi, "mine")
        prefs.prices.brapi = ""
        fakePrices.rows = []
    }
    function test_settings_say_why_the_phone_is_missing() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.reset()
        fakePhones.available = false
        fakePhones.devices = []
        const item = createTemporaryObject(pageComp, tc, { prefs: prefs, phones: fakePhones })
        findChild(item, "arranger").use("phone")
        const note = findChild(item, "phoneMissing")
        verify(note.visible && note.text.includes("isn't installed"))
        fakePhones.available = true
        const device = (id, name) => ({ id: id, name: name, type: "phone", reachable: true, battery: 50, charging: false, actions: [] })
        fakePhones.devices = [device("x", "One"), device("y", "Two")]
        verify(!note.visible)
        const choice = findChild(item, "addonOption-phone-device")
        choice.currentIndex = 2
        choice.activated(2)
        compare(A.parse(prefs.addons.list).find(a => a.id === "phone").options.device, "y")
        fakePhones.devices = []
        prefs.reset()
    }

    Component { id: prefsComp; Prefs { location: tc.file } }
    Component { id: pageComp; AddonsSettings { width: 520 } }

    function page() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.reset()
        const item = createTemporaryObject(pageComp, tc, { prefs: prefs, tray: fakeTray, assistants: [fakeClaude], gpu: fakeGpu, session: fakeSession })
        waitForRendering(item)
        return { prefs, item }
    }
    function test_switching_on_and_choosing_icons() {
        const { prefs, item } = page()
        verify(!findChild(item, "addonPick-one"))
        findChild(item, "arranger").use("tray")
        verify(A.isOn(A.parse(prefs.addons.list), "tray"))
        const pick = findChild(item, "addonPick-one")
        verify(pick.checked)
        pick.toggle()
        pick.toggled()
        compare(A.parse(prefs.addons.list).find(a => a.id === "tray").options.hidden, ["one"])
        prefs.reset()
        verify(!A.isOn(A.parse(prefs.addons.list), "tray"))
        verify(!findChild(item, "addonPick-one"))
    }
    function test_profile_and_session_options() {
        const { prefs, item } = page()
        const board = findChild(item, "arranger")
        board.use("profile")
        const options = id => A.parse(prefs.addons.list).find(a => a.id === id).options
        const field = findChild(item, "addonOption-profile-nickname")
        field.text = "nina"
        field.editingFinished()
        compare(options("profile").nickname, "nina")
        // The first one of its side has none before it.
        const joined = findChild(item, "addonJoined")
        verify(!joined.visible)
        board.use("session")
        // Only what this computer can do is offered.
        verify(!findChild(item, "addonPick-hibernate"))
        const sleep = findChild(item, "addonPick-sleep")
        sleep.toggle()
        sleep.toggled()
        verify(options("session").hidden.includes("sleep"))
        verify(joined.visible)
        joined.toggle()
        joined.toggled()
        compare(A.blocks(A.parse(prefs.addons.list), "right", false), [["profile", "session"]])
    }
    // Drags a card by its middle to the middle of the board's x, y.
    function dragCard(item, id, x, y) {
        const board = findChild(item, "arranger"), card = findChild(item, "addonCard-" + id)
        wait(250)
        const a = card.mapToItem(tc, card.width / 2, card.height / 2), b = board.mapToItem(tc, x, y)
        mousePress(tc, a.x, a.y)
        for (let i = 1; i <= 8; ++i)
            mouseMove(tc, a.x + (b.x - a.x) * i / 8, a.y + (b.y - a.y) * i / 8)
        return () => mouseRelease(tc, b.x, b.y)
    }
    function test_dragging() {
        const { prefs, item } = page()
        const board = findChild(item, "arranger")
        prefs.addons.list = JSON.stringify(on(A.parse(""), ["claude", "date", "tray", "battery"]))
        const ids = side => A.used(A.parse(prefs.addons.list), side).map(a => a.id)
        const slot = i => A.CARD.head + i * A.CARD.pitch + A.CARD.h / 2
        const left = board.layout.column / 2, right = board.width - left
        // Within a side: the other one makes room before it's let go, and nothing is saved yet.
        let release = dragCard(item, "date", left, slot(0))
        compare(board.held, "date")
        compare(ids("left"), ["claude", "date"])
        tryCompare(findChild(item, "addonCard-claude"), "y", A.CARD.head + A.CARD.pitch)
        release()
        compare(ids("left"), ["date", "claude"])
        compare(board.held, "")
        tryCompare(findChild(item, "addonCard-date"), "y", A.CARD.head)
        // To the other side, between two.
        dragCard(item, "claude", right, slot(1))()
        compare(ids("left"), ["date"])
        compare(ids("right"), ["battery", "claude", "tray"])
        compare(board.current, "claude")
        // Out of use, and back.
        dragCard(item, "battery", left, board.layout.below + 60)()
        compare(ids("right"), ["claude", "tray"])
        dragCard(item, "battery", left, slot(1))()
        compare(ids("left"), ["date", "battery"])
        compare(findChild(item, "addonChosen").text, "Battery")
    }
    function test_clicks_and_keys_on_the_cards() {
        const { prefs, item } = page()
        const board = findChild(item, "arranger")
        const ids = side => A.used(A.parse(prefs.addons.list), side).map(a => a.id)
        const card = id => findChild(item, "addonCard-" + id)
        wait(100)
        // One not in use starts with a click, wherever on it.
        press(card("battery"))
        compare(ids("right"), ["battery"])
        compare(findChild(item, "addonChosen").text, "Battery")
        wait(250)
        press(card("tray"))
        wait(250)
        // Another click on the one picked puts its options away.
        press(card("tray"))
        compare(board.current, "")
        compare(board.room, 0)
        compare(ids("right"), ["battery", "tray"])
        wait(250)
        // The cross takes it out; the rest of the card only picks it.
        press(card("battery"))
        compare(ids("right"), ["battery", "tray"])
        mouseClick(card("battery"), card("battery").width - 14, 18)
        compare(ids("right"), ["tray"])
        verify(!findChild(item, "addonChosen").visible)
        board.use("battery")
        card("tray").forceActiveFocus()
        compare(ids("right"), ["battery", "tray"])
        keyClick(Qt.Key_Up)
        compare(ids("right"), ["tray", "battery"])
        keyClick(Qt.Key_Left)
        compare(ids("left"), ["tray"])
        keyClick(Qt.Key_Delete)
        compare(ids("left"), [])
        keyClick(Qt.Key_Return)
        compare(ids("left"), ["tray"])
    }
}
