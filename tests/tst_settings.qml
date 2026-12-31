import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "Settings"
    when: windowShown

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-settings-test-" + Date.now() + ".conf"

    Component {
        id: prefsComp
        Prefs { location: tc.file }
    }
    Component {
        id: winComp
        // Tall enough that the whole Alerts page fits without scrolling.
        SettingsWindow { page: 2; visible: true; height: 1600 }
    }

    function make() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.history.known = JSON.stringify([{ key: "org.telegram.desktop", name: "Telegram", icon: "", kind: "apps" }])
        prefs.history.off = []
        prefs.history.apps = true
        prefs.history.save = true
        const win = createTemporaryObject(winComp, tc, { prefs: prefs })
        waitForRendering(win.contentItem)
        return { prefs, win }
    }

    function test_limits_of_the_alerts() {
        const { prefs, win } = make()
        compare([prefs.limits.cpu, prefs.limits.memory, prefs.limits.heat], [95, 90, 95])
        const memory = findChild(win.contentItem, "limit-memory")
        compare(memory.value, 90)
        memory.moved(80)
        compare(prefs.limits.memory, 80)
        compare(memory.value, 80)
        // The busy processor doesn't warn until asked to.
        const cpu = findChild(win.contentItem, "limit-cpu")
        verify(!prefs.show.cpu && !cpu.enabled)
        prefs.show.cpu = true
        verify(cpu.enabled)
        prefs.reset()
        compare(prefs.limits.memory, 90)
        verify(!prefs.show.cpu)
    }

    function test_whats_playing_is_off_until_asked_for() {
        const { prefs, win } = make()
        win.page = 1
        const box = findChild(win.contentItem, "recognitionSwitch"), source = findChild(win.contentItem, "recognitionSource")
        verify(!prefs.recognition.enabled && !prefs.recognition.microphone && !source.visible)
        verify(findChild(win.contentItem, "recognitionNote").text.includes("Shazam"))
        box.toggle()
        box.toggled()
        verify(prefs.recognition.enabled && source.visible)
        source.activated(1)
        verify(prefs.recognition.microphone)
        prefs.reset()
        verify(!prefs.recognition.enabled && !prefs.recognition.microphone)
    }

    function test_tabs_can_be_switched_off() {
        const { prefs, win } = make()
        win.page = win.pages.findIndex(p => p.label === "Panel icons")
        const box = key => findChild(win.contentItem, "tabOn-" + key)
        const picker = findChild(win.contentItem, "settingsTabPicker")
        for (const t of L.PANEL_TABS)
            if (t.key !== "rosary")
                verify(box(t.key).checked, t.key)
        // Home stays, and the Rosary has its own switch.
        verify(!box("home").enabled)
        compare(box("rosary"), null)
        prefs.panel.pinned = '["home","notes","music"]'
        for (const key of ["notes", "network"]) {
            box(key).toggle()
            box(key).toggled()
        }
        compare(L.tabsOff(prefs.panel.tabsOff), ["notes", "network"])
        verify(!picker.items.some(t => t.key === "notes"))
        // It keeps its place for when it's back.
        picker.picked(["music", "home"])
        compare(JSON.parse(prefs.panel.pinned), ["music", "home", "notes"])
        box("notes").toggle()
        box("notes").toggled()
        compare(L.tabsOff(prefs.panel.tabsOff), ["network"])
        verify(picker.items.some(t => t.key === "notes"))
        // Not saving them takes the tab too, and the choice made here is kept.
        prefs.history.save = false
        verify(!box("notifications").enabled && !box("notifications").checked)
        verify(findChild(win.contentItem, "tabsNote").text.includes("saving them is off"))
        prefs.history.save = true
        verify(box("notifications").enabled && box("notifications").checked)
        prefs.reset()
        compare(L.tabsOff(prefs.panel.tabsOff), [])
    }

    function test_files_without_the_index_can_be_switched_off() {
        const { prefs, win } = make()
        win.page = 1
        const box = findChild(win.contentItem, "searchFiles")
        verify(box.checked && prefs.search.files)
        box.toggle()
        box.toggled()
        verify(!prefs.search.files)
    }

    Component {
        id: keysComp
        QtObject {
            property var searchKeys: []
            property var listKeys: []
            property var sideKeys: ({})
            property var taken: []
            function holder(key) { return listKeys.includes(key) ? "" : "“Walk” in Plasma" }
            function takeListKey(key) { taken = taken.concat([key]); listKeys = [key] }
        }
    }
    function test_the_list_of_shortcuts() {
        const { prefs, win } = make()
        const keys = createTemporaryObject(keysComp, tc)
        win.shortcuts = keys
        win.page = win.pages.findIndex(p => p.label === "Shortcuts")
        const at = name => findChild(win.contentItem, name)
        verify(prefs.shortcuts.enabled && at("shortcutsSwitch").checked)
        verify(at("listKeys").text.startsWith("None"))
        // Whose Meta+Tab is, is said before it's given.
        verify(at("listKeyHolder").visible && at("listKeyHolder").text.includes("“Walk” in Plasma"))
        compare(keys.taken, [])
        at("takeListKey").clicked()
        compare(keys.taken, ["Meta+Tab"])
        compare(at("listKeys").text, "Meta+Tab")
        verify(!at("takeListKey").visible && !at("listKeyHolder").visible)
        let asked = 0
        win.shortcutsRequested.connect(() => asked++)
        at("shortcutsOpen").clicked()
        compare(asked, 1)
        at("shortcutsSwitch").toggle()
        at("shortcutsSwitch").toggled()
        verify(!prefs.shortcuts.enabled && !at("shortcutsOpen").enabled)
        prefs.reset()
    }

    function test_the_dock_is_reached_when_it_is_installed() {
        const { win } = make()
        win.page = win.pages.findIndex(p => p.label === "General")
        const button = findChild(win.contentItem, "dockSettings")
        let asked = 0
        win.dockSettingsRequested.connect(() => asked++)
        verify(!button.visible)
        win.hasDock = true
        button.clicked()
        compare(asked, 1)
    }

    function test_picking_a_notification_sound() {
        const { prefs, win } = make()
        let played = 0
        win.chimeRequested.connect(() => played++)
        const button = key => findChild(win.contentItem, "chimeSound-" + key)
        for (const s of L.SOUNDS)
            verify(button(s.key), s.key)
        verify(button(prefs.defaults.chime.sound).picked)
        mouseClick(button("waterdrop"))
        compare(prefs.chime.sound, "waterdrop")
        compare(played, 1)
        verify(button("waterdrop").checked && !button("glass").checked)
        mouseClick(button("waterdrop"))
        compare(played, 2)
        verify(button("waterdrop").checked)
        // None is silent, and there's nothing to listen to.
        mouseClick(button(""))
        compare(prefs.chime.sound, "")
        compare(played, 2)
        verify(!findChild(win.contentItem, "chimeTry").enabled)
        prefs.chime.file = "file:///home/me/ding.ogg"
        prefs.chime.sound = "own"
        compare(button("own").text, "ding.ogg")
        prefs.chime.sound = prefs.defaults.chime.sound
        prefs.chime.file = ""
    }

    QtObject {
        id: keys
        property var searchKeys: []
        function takeSearchKey(key) { searchKeys = searchKeys.concat([key]) }
    }
    function test_asking_claude() {
        const { prefs, win } = make()
        win.page = 1
        const chat = Qt.createQmlObject("import QtQuick; QtObject { property bool available: false }", win)
        win.chat = chat
        const ask = findChild(win.contentItem, "searchAsk")
        const note = findChild(win.contentItem, "searchAskNote")
        verify(ask && !ask.enabled && !ask.checked)
        verify(note.text.startsWith("Needs Claude Code"))
        chat.available = true
        verify(ask.enabled)
        ask.toggle()
        ask.toggled()
        verify(prefs.search.ask)
        const terminal = findChild(win.contentItem, "searchTerminal")
        verify(terminal.enabled && !terminal.checked)
        prefs.search.ask = false
        verify(!terminal.enabled)
        win.chat = null
        chat.destroy()
    }

    function test_top_bar() {
        const { prefs, win } = make()
        win.page = 0
        const on = findChild(win.contentItem, "topBarOn"), corners = findChild(win.contentItem, "topBarCorners")
        verify(on.checked)
        verify(corners.enabled)
        on.toggle()
        on.toggled()
        compare(prefs.topBar.enabled, false)
        verify(!corners.enabled)
        prefs.topBar.enabled = true
        verify(corners.enabled)
    }

    function test_style_and_sizes() {
        const { prefs, win } = make()
        win.page = 0
        const rect = findChild(win.contentItem, "lookRect")
        rect.toggle()
        rect.toggled()
        compare(prefs.style.look, "rect")
        verify(!findChild(win.contentItem, "topBarCorners").enabled)
        verify(findChild(win.contentItem, "notificationDetach").enabled)
        const reset = findChild(win.contentItem, "resetSizes")
        verify(!reset.enabled)
        let shown = 0
        win.openSizePicked.connect(() => shown++)
        findChild(win.contentItem, "openWidth").moved(1000)
        findChild(win.contentItem, "openHeight").moved(500)
        compare([prefs.shape.openWidth, prefs.shape.openHeight, shown], [1000, 500, 2])
        reset.clicked()
        compare([prefs.shape.openWidth, prefs.shape.openHeight], [860, 420])
        prefs.reset()
        compare(prefs.style.look, "notch")
    }

    function test_search_keys() {
        const { win } = make()
        win.shortcuts = keys
        win.page = 1
        const label = findChild(win.contentItem, "searchKeys")
        compare(label.text, "No key opens it")
        const alt = findChild(win.contentItem, "takeSearchKey-Alt+Space")
        alt.clicked()
        compare(label.text, "Opens with Alt+Space")
        verify(!alt.visible)
        const meta = findChild(win.contentItem, "takeSearchKey-Meta")
        tryCompare(meta, "visible", true)
        meta.clicked()
        compare(label.text, "Opens with Alt+Space or Meta")
        verify(!meta.visible)
    }
    function test_app_switch_edits_off_list() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), ["org.telegram.desktop"])
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), [])
    }

    function test_kind_off_disables_its_apps() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.enabled)
        mouseClick(findChild(win.contentItem, "historyKind-apps"))
        compare(prefs.history.apps, false)
        verify(!box.enabled)
        prefs.history.apps = true
        mouseClick(findChild(win.contentItem, "historySave"))
        compare(prefs.history.save, false)
        verify(!box.enabled)
        verify(!findChild(win.contentItem, "historyKind-apps").enabled)
    }

    function test_notification_options() {
        const { prefs, win } = make()
        prefs.style.look = "notch"
        const fit = findChild(win.contentItem, "notificationFit")
        verify(fit.checked && findChild(win.contentItem, "notificationWidth").enabled)
        mouseClick(fit)
        compare(prefs.notification.fit, false)
        verify(!findChild(win.contentItem, "notificationWidth").enabled)
        const detach = findChild(win.contentItem, "notificationDetach")
        mouseClick(detach)
        compare(prefs.notification.detach, false)
        let asked = 0
        win.notificationRequested.connect(() => asked++)
        mouseClick(findChild(win.contentItem, "notificationTry"))
        compare(asked, 1)
        // It floats already.
        prefs.style.look = "pill"
        verify(!detach.enabled)
        prefs.reset()
        verify(prefs.notification.fit && prefs.notification.detach)
    }

    function test_urgent_app_switch() {
        const { prefs, win } = make()
        prefs.fullScreen.urgent = []
        prefs.fullScreen.allNotifications = false
        const box = findChild(win.contentItem, "urgentApp-org.telegram.desktop")
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.fullScreen.urgent), ["org.telegram.desktop"])
        prefs.fullScreen.allNotifications = true
        verify(!box.enabled)
    }

    function test_lyric_source_switch() {
        const { prefs, win } = make()
        prefs.behaviour.lyricSourcesOff = []
        win.page = 1
        waitForRendering(win.contentItem)
        const box = findChild(win.contentItem, "lyricSource_qq")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.behaviour.lyricSourcesOff), ["qq"])
        prefs.behaviour.lyrics = false
        verify(!box.enabled)
        prefs.behaviour.lyrics = true
        prefs.behaviour.lyricSourcesOff = []
    }

    function test_keep_for_days() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyDays")
        compare(box.currentValue, 7)
        prefs.history.days = 30
        compare(box.currentText, "30 days")
    }

    function test_search_finds_and_reveals_a_setting() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        keyClick(Qt.Key_L); keyClick(Qt.Key_O); keyClick(Qt.Key_G); keyClick(Qt.Key_I); keyClick(Qt.Key_N)
        compare(win.query, "login")
        const hit = win.results.find(r => r.label === "Start at login")
        verify(hit !== undefined)
        compare(hit.pageTitle, "General")
        const row = findChild(win.contentItem, "searchResult" + win.results.indexOf(hit))
        verify(row)
        mouseClick(row)
        compare(win.pages[win.page].label, "General")
        compare(win.query, "")
    }

    function test_search_matches_words_in_any_order_and_page_names() {
        const { win } = make()
        win.query = "brightness volume"
        verify(win.results.some(r => r.pageTitle === "Alerts" && r.label.indexOf("Volume and brightness") === 0))
        // A page's name counts as part of each of its settings.
        win.query = "weather fahrenheit"
        verify(win.results.length > 0)
        verify(win.results.every(r => r.pageTitle === "Weather"))
    }

    function test_search_nothing_matches() {
        const { win } = make()
        win.query = "zzqx"
        compare(win.results.length, 0)
        verify(findChild(win.contentItem, "searchEmpty").visible)
        // One letter isn't a search yet.
        win.query = "a"
        compare(win.results.length, 0)
        verify(!findChild(win.contentItem, "searchEmpty").visible)
    }

    function test_search_enter_opens_first_result() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        win.query = "tour"
        verify(win.results.length > 0)
        const first = win.results[0]
        keyClick(Qt.Key_Return)
        compare(win.page, first.page)
    }

    function test_cover_tint_switch() {
        const { prefs, win } = make()
        win.page = 0
        const box = findChild(win.contentItem, "coverTint")
        verify(box.checked)
        mouseClick(box)
        compare(prefs.style.coverTint, false)
    }

    function test_theme_settings() {
        const { prefs, win } = make()
        win.page = 0
        const picker = findChild(win.contentItem, "themePicker")
        compare(picker.currentValue, "dark")
        prefs.style.theme = "light"
        compare(picker.currentValue, "light")
        // The tests share one settings file; start from the defaults.
        prefs.style.translucent = false
        prefs.style.opacity = -1
        const box = findChild(win.contentItem, "translucent")
        verify(!box.checked)
        // Blur only matters once the island lets something show through.
        verify(!box.enabled)
        prefs.style.opacity = 70
        verify(box.enabled)
        mouseClick(box)
        compare(prefs.style.translucent, true)
    }

    function test_island_colour_and_opacity() {
        const { prefs, win } = make()
        win.page = 0
        prefs.style.color = ""
        verify(findChild(win.contentItem, "islandColor0").current)
        mouseClick(findChild(win.contentItem, "islandColor3"))
        compare(prefs.style.color, "#0b1f33")
        verify(findChild(win.contentItem, "islandColor3").current)
        mouseClick(findChild(win.contentItem, "islandColor0"))
        compare(prefs.style.color, "")
        // Opacity: unset shows 100%, or the old see-through 78%.
        prefs.style.opacity = -1
        prefs.style.translucent = false
        compare(findChild(win.contentItem, "islandOpacity").value, 100)
        prefs.style.translucent = true
        compare(findChild(win.contentItem, "islandOpacity").value, 78)
        // Without KWin's blur settings passed in, the strength row stays hidden.
        compare(findChild(win.contentItem, "blurStrength").visible, false)
    }

    function test_google_account() {
        const { prefs, win } = make()
        win.page = 4
        const state = findChild(win.contentItem, "googleState"), enter = findChild(win.contentItem, "googleSignIn"), leave = findChild(win.contentItem, "googleSignOut")
        const calls = []
        const google = over => Object.assign({ hasClient: false, signedIn: false, needsSignIn: false, busy: false, email: "", error: "",
            signIn: () => calls.push("in"), signOut: () => calls.push("out"), cancel: () => calls.push("cancel") }, over)
        compare(enter.visible, false)
        win.google = google({})
        compare(enter.visible, true)
        compare(leave.visible, false)
        win.google = google({ hasClient: true, busy: true })
        compare(enter.visible, false)
        leave.clicked()
        win.google = google({ hasClient: true, signedIn: true, email: "me@example.com" })
        compare(state.text, "me@example.com")
        compare(enter.visible, false)
        leave.clicked()
        win.google = google({ hasClient: true, needsSignIn: true, error: "<b>no</b>" })
        compare(enter.text, "Sign in again")
        compare(findChild(win.contentItem, "googleError").textFormat, Text.PlainText)
        enter.clicked()
        compare(calls, ["cancel", "out", "in"])
    }

    function test_holiday_settings() {
        const { prefs, win } = make()
        win.page = 4
        const picker = findChild(win.contentItem, "holidayCountry")
        prefs.calendar.holidays = "auto"
        compare(picker.currentValue, "auto")
        prefs.calendar.holidays = "indian"
        compare(picker.currentText, "India")
        prefs.calendar.holidays = ""
        compare(picker.currentText, "None")
        compare(findChild(win.contentItem, "observances").enabled, false)
        prefs.calendar.holidays = "usa"
        compare(findChild(win.contentItem, "observances").enabled, true)
        prefs.calendar.holidays = "auto"
    }

    function test_time_and_width_settings() {
        const { prefs, win } = make()
        win.page = 0
        const always = findChild(win.contentItem, "alwaysTime")
        verify(always.checked)
        always.toggle()
        always.toggled()
        verify(!prefs.shape.alwaysTime)
        for (const key of ["idleWidth", "compactWidth"]) {
            const row = findChild(win.contentItem, key)
            compare(row.to, 760)
            row.moved(700)
            compare(prefs.shape[key], 700)
        }
        prefs.reset()
        verify(prefs.shape.alwaysTime)
    }

    function test_catholic_settings() {
        const { prefs, win } = make()
        win.country = "BR"
        win.page = win.pages.findIndex(p => p.label === "Catholic prayer")
        const find = name => findChild(win.contentItem, name)
        compare(find("catholicLanguage").currentText, "Automatic (Português)")
        verify(!find("rosaryEnabled").checked)
        verify(!find("hourOn-lauds").enabled)
        mouseClick(find("rosaryEnabled"))
        mouseClick(find("hoursEnabled"))
        verify(prefs.catholic.rosary)
        verify(prefs.catholic.hours)
        verify(find("hourOn-lauds").enabled)
        verify(!find("hourOn-terce").checked)
        mouseClick(find("hourOn-terce"))
        mouseClick(find("hourOn-lauds"))
        compare(L.toList(prefs.catholic.hoursOff), ["none", "lauds"])
        const vespers = find("hourTime-vespers")
        compare(vespers.text, "18:00")
        vespers.forceActiveFocus()
        vespers.text = "7:45"
        keyClick(Qt.Key_Return)
        compare(L.toList(prefs.catholic.hourTimes)[5], "07:45")
        compare(L.toList(prefs.catholic.hourTimes)[6], "21:00")
        prefs.reset()
        verify(!prefs.catholic.hours)
        compare(L.toList(prefs.catholic.hoursOff), ["terce", "none"])
    }
}
