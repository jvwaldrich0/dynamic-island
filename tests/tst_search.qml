import QtQuick
import QtTest
import "../qml"
import "../qml/search.js" as S

Item {
    id: stage
    width: 1000
    height: 600

    function result(key, category, props) {
        return Object.assign({ key: key, runner: "krunner_services", title: key, subtitle: "", category: category, icon: "", actions: [] }, props || {})
    }
    property var calls: []

    // AppSearch, answering when told to.
    component FakeSearch: QtObject {
        property string query: ""
        property bool querying: false
        property var results: []
        property var frequent: []
        property var recent: []
        property string note: ""
        signal queryRequested(string query)
        function prepare() { stage.calls.push("prepare") }
        function run(key, action) { stage.calls.push("run " + key + " " + action) }
        function launch(key) { stage.calls.push("launch " + key) }
        function clear() { stage.calls.push("clear"); query = ""; results = [] }
    }
    Component { id: searchComp; FakeSearch {} }
    Component { id: islandComp; Island { x: 100; y: 0; systemControls: false } }

    TestCase {
        name: "Search"
        when: windowShown

        function init() {
            failOnWarning(/TypeError|ReferenceError|Binding loop/)
            stage.calls = []
            mouseMove(stage, 990, 590)
        }
        function apps(n) {
            const list = []
            for (let i = 0; i < n; ++i)
                list.push({ key: "app" + i, title: "App " + i, icon: "" })
            return list
        }
        function make(props) {
            const search = createTemporaryObject(searchComp, stage, props || {})
            const island = createTemporaryObject(islandComp, stage, { search: search })
            island.toggleSearch()
            const input = findChild(island, "searchInput")
            verify(input)
            tryCompare(input, "activeFocus", true)
            return { island: island, search: search, input: input }
        }
        function picked(island) {
            const list = findChild(island, "searchList")
            return S.first(list.model) < 0 ? "" : (list.model[list.parent.at].result || {}).key
        }

        Component { id: voiceComp
            QtObject {
                property string state: ""
                property real level: 0
                property bool there: true
                property var calls: []
                signal heard(string text)
                signal failed(string problem)
                function available() { return there }
                property var names: []
                function start(words) { calls.push("start"); names = words; state = "listening" }
                function finish() { calls.push("finish"); state = "writing" }
                function cancel() { calls.push("cancel"); state = "" }
                function hear(text) { state = ""; heard(text) }
            }
        }
        SignalSpy { id: asked; signalName: "askRequested" }
        function speak(props) {
            const voice = createTemporaryObject(voiceComp, stage)
            const search = createTemporaryObject(searchComp, stage, { frequent: apps(3) })
            const island = createTemporaryObject(islandComp, stage, Object.assign({ search: search, voice: voice, asksClaude: true }, props || {}))
            asked.target = island
            asked.clear()
            island.toggleVoice()
            return { voice: voice, search: search, island: island, input: findChild(island, "searchInput"), note: findChild(island, "searchNothing") }
        }
        function test_speaking() {
            const { voice, search, island, note } = speak()
            compare(voice.calls, ["start"])
            compare(voice.names, ["App 0", "App 1", "App 2"])
            verify(!findChild(island, "searchApps").visible)
            // Again: no waiting for the pause; and again while it's written down: nothing.
            island.toggleVoice()
            island.toggleVoice()
            compare(voice.calls, ["start", "finish"])
            voice.hear("Abra o Spotify.")
            compare(findChild(island, "searchInput").text, "Abra o Spotify.")
            compare(search.query, "")
            compare(asked.count, 0)
            tryCompare(asked, "count", 1)
            compare(asked.signalArguments[0][0], "Abra o Spotify.")
            compare(asked.signalArguments[0][1], true)
            verify(!island.searching)
        }
        function test_speaking_cancelled() {
            const { voice, island, input } = speak()
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_Escape)
            verify(!island.searching)
            compare(voice.state, "")
            verify(voice.calls.includes("cancel"))
            // While it shows what it heard, too.
            island.toggleVoice()
            voice.hear("Apague tudo")
            keyClick(Qt.Key_Escape)
            wait(900)
            compare(asked.count, 0)
        }
        function test_typing_while_it_listens() {
            const { voice, search, input } = speak()
            tryCompare(input, "activeFocus", true)
            keyClick("k")
            compare(voice.state, "")
            compare(search.query, "k")
            input.text = ""
            // Correcting what it heard makes it a search.
            voice.hear("ab")
            keyClick("c")
            wait(900)
            compare(asked.count, 0)
            compare(search.query, "abc")
        }
        function test_speaking_that_cant() {
            const { voice, island, input, note } = speak()
            voice.hear("")
            compare(note.text, "Didn't hear anything")
            // Enter opens nothing that isn't on show.
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_Return)
            verify(island.searching)
            island.toggleVoice()
            compare(voice.state, "listening")
            island.searching = false

            const off = speak({ asksClaude: false })
            compare(off.voice.calls, [])
            verify(off.note.text.startsWith("Turn on"))
            off.island.searching = false
            off.voice.there = false
            off.island.asksClaude = true
            off.island.toggleVoice()
            compare(off.voice.calls.includes("start"), false)
            verify(off.note.text !== "" )
        }

        function test_rows() {
            const r = stage.result
            compare(S.rows([], 5, 8), [])
            // One kind has no heading.
            compare(S.rows([r("a", "Apps"), r("b", "Apps")], 5, 8).map(x => x.header || x.result.key), ["a", "b"])
            compare(S.rows([r("a", "Apps"), r("s", "Settings"), r("b", "Apps")], 5, 8).map(x => x.header || x.result.key), ["Apps", "a", "b", "Settings", "s"])
            const many = []
            for (let i = 0; i < 20; ++i)
                many.push(r("a" + i, "Apps"))
            compare(S.rows(many, 5, 8).length, 8)
            compare(S.rows(many.concat([r("s", "Settings")]), 5, 8).length, 8)
        }
        function test_moving() {
            const r = stage.result
            const rows = S.rows([r("a", "Apps", { actions: [{}, {}] }), r("s", "Settings")], 5, 8)
            compare(S.first(rows), 1)
            compare(S.next(rows, 1, 1), 3)
            compare(S.next(rows, 3, 1), 1)
            compare(S.next(rows, 1, -1), 3)
            compare(S.next([], 0, 1), -1)
            compare(S.nextStop(rows, 1, -1, 1), { at: 1, action: 0 })
            compare(S.nextStop(rows, 1, 1, 1), { at: 3, action: -1 })
            compare(S.nextStop(rows, 3, -1, -1), { at: 1, action: 1 })
            compare(S.gridMove(12, 6, 11, 1, 0), 0)
            compare(S.gridMove(12, 6, 2, 0, 1), 8)
            compare(S.gridMove(8, 6, 4, 0, 1), 4)
            compare(S.gridMove(0, 6, 0, 1, 0), -1)
            // With a list below: into it, along it and back.
            compare(S.gridMove(12, 6, 8, 0, 1, 3), 12)
            compare(S.gridMove(8, 6, 4, 0, 1, 3), 8)
            compare(S.gridMove(12, 6, 11, 1, 0, 3), 12)
            compare(S.gridMove(12, 6, 13, 0, 1, 3), 14)
            compare(S.gridMove(12, 6, 14, 0, 1, 3), 14)
            compare(S.gridMove(12, 6, 13, 0, -1, 3), 12)
            compare(S.gridMove(12, 6, 12, 0, -1, 3), 6)
            compare(S.gridMove(0, 6, 0, 0, -1, 3), 0)
        }

        function test_opens_and_closes() {
            const { island, search } = make({ frequent: apps(12) })
            compare(island.mode, "search")
            verify(island.wantsKeyboard)
            compare(stage.calls, ["prepare"])
            tryCompare(island, "width", 660)
            tryCompare(island, "height", 58 + 2 * 92 + 12)
            keyClick(Qt.Key_Escape)
            verify(!island.searching)
            verify(!island.wantsKeyboard)
            tryVerify(() => stage.calls.includes("clear"))
            island.toggleSearch()
            island.toggleSearch()
            verify(!island.searching)
        }
        function test_takes_the_panels_place() {
            const { island } = make({})
            island.open = true
            verify(!island.searching)
            island.toggleSearch()
            verify(!island.open)
            compare(island.mode, "search")
        }
        function test_an_app_from_the_grid() {
            const { island } = make({ frequent: apps(12) })
            keyClick(Qt.Key_Right)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Return)
            verify(!island.searching)
            tryVerify(() => stage.calls.includes("launch app7"))
        }
        function test_what_was_used_last() {
            const { island, search } = make({ frequent: apps(12) })
            const recent = []
            for (let i = 0; i < 5; ++i)
                recent.push(stage.result("r" + i, "Notepad"))
            search.recent = recent
            // Below the apps, as many as fit without scrolling.
            const list = findChild(island, "searchList")
            compare(list.model.length, 1 + 3)
            compare(list.y, 58 + 4 + 2 * 92)
            tryCompare(island, "height", 58 + 2 * 92 + 26 + 3 * 46 + 12)
            verify(findChild(island, "searchApps").visible)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Down)
            tryVerify(() => findChild(island, "searchRow2").current)
            keyClick(Qt.Key_Return)
            verify(!island.searching)
            tryVerify(() => stage.calls.includes("run r1 -1"))
        }
        function test_only_what_was_used_last() {
            const { island, search } = make({ recent: [stage.result("r0", "Notepad")] })
            verify(!findChild(island, "searchNothing").visible)
            tryCompare(island, "height", 58 + 26 + 46 + 12)
            mouseClick(findChild(island, "searchRow1"), 200, 20)
            tryVerify(() => stage.calls.includes("run r0 -1"))
        }
        function test_no_apps_yet() {
            const { island } = make({})
            verify(findChild(island, "searchNothing").visible)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Return)
            verify(island.searching)
        }
        function test_the_best_result_runs() {
            const { island, search, input } = make({ frequent: apps(12) })
            keyClick(Qt.Key_K)
            compare(search.query, "k")
            verify(!findChild(island, "searchApps").visible)
            search.results = [stage.result("konsole", "Apps"), stage.result("keys", "Settings")]
            compare(picked(island), "konsole")
            keyClick(Qt.Key_Return)
            // After the keyboard has been given back, and before what was found is let go.
            verify(!stage.calls.includes("clear"))
            tryVerify(() => stage.calls.includes("clear"))
            compare(stage.calls, ["prepare", "run konsole -1", "clear"])
        }
        // Enter comes with the last letter, before that letter's results do.
        function test_enter_waits_for_what_was_typed() {
            const { island, search } = make({})
            search.results = [stage.result("old", "Apps")]
            keyClick(Qt.Key_K)
            search.querying = true
            keyClick(Qt.Key_Return)
            verify(island.searching)
            search.results = [stage.result("new", "Apps")]
            search.querying = false
            tryVerify(() => !island.searching)
            tryVerify(() => stage.calls.includes("clear"))
            compare(stage.calls.filter(c => c.startsWith("run")), ["run new -1"])
        }
        // A result picked by hand stays picked while slower ones come in above it.
        function test_the_pick_stays() {
            const { island, search } = make({})
            keyClick(Qt.Key_K)
            search.results = [stage.result("a", "Apps"), stage.result("b", "Apps")]
            keyClick(Qt.Key_Down)
            compare(picked(island), "b")
            search.results = [stage.result("z", "Files"), stage.result("a", "Apps"), stage.result("b", "Apps")]
            compare(picked(island), "b")
            search.results = [stage.result("z", "Files"), stage.result("a", "Apps")]
            compare(picked(island), "z")
            // Another letter starts from the top again.
            search.results = [stage.result("a", "Apps"), stage.result("b", "Apps")]
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_O)
            search.results = [stage.result("b", "Apps"), stage.result("c", "Apps")]
            compare(picked(island), "b")
        }
        function test_actions() {
            const { island, search } = make({})
            keyClick(Qt.Key_K)
            search.results = [stage.result("a", "Apps", { actions: [{ text: "New window", icon: "" }] }), stage.result("b", "Apps")]
            keyClick(Qt.Key_Tab)
            verify(findChild(island, "searchAction0"))
            keyClick(Qt.Key_Return)
            tryVerify(() => stage.calls.includes("run a 0"))
        }
        function test_a_sum_is_copied() {
            const { island, search } = make({})
            keyClick(Qt.Key_7)
            search.results = [stage.result("84", "Calculator", { runner: "calculator", actions: [{ text: "Copy", icon: "" }] })]
            keyClick(Qt.Key_Return)
            tryVerify(() => stage.calls.includes("run 84 0"))
        }
        function test_what_leads_goes_before_claude() {
            const near = (key, category, on) => stage.result(key, category, { runner: "files", near: on })
            const ask = S.question("budget")
            const keys = list => list.map(r => r.header !== undefined ? "#" + r.header : r.result.key)
            // An app that only fits loosely isn't what was meant.
            compare(keys(S.withAsk([near("budget.ods", "Files", true), stage.result("Slack", "Apps", { near: false })], ask, 5, 8)), ["#Files", "budget.ods", "ask", "#Apps", "Slack"])
            // Those of one kind stay together.
            compare(keys(S.withAsk([stage.result("Budget", "Apps", { near: true }), near("x", "Files", false), stage.result("Slack", "Apps", { near: false })], ask, 5, 8)),
                    ["#Apps", "Budget", "Slack", "ask", "#Files", "x"])
        }
        function test_why_files_are_missing() {
            const { island, search, input } = make()
            search.note = "The file index is off"
            input.text = "plan"
            compare(findChild(island, "searchNothing").text, "Nothing found. The file index is off")
            search.results = [stage.result("Slack", "Apps", { near: false })]
            const list = findChild(island, "searchList")
            compare(list.model.map(r => r.note || r.result.key), ["Slack", "The file index is off"])
            // It can't be picked.
            keyClick(Qt.Key_Down)
            compare(picked(island), "Slack")
            // With what was looked for found, there's nothing to explain.
            search.results = [stage.result("Plan", "Apps", { near: true })]
            compare(list.model.length, 1)
            search.results = []
            input.text = "p"
            compare(findChild(island, "searchNothing").text, "Nothing found")
        }

        function test_nothing_found() {
            const { island, search } = make({ frequent: apps(12) })
            search.querying = true
            keyClick(Qt.Key_K)
            const nothing = findChild(island, "searchNothing")
            verify(!nothing.visible)
            const before = island.sizes.search.h
            compare(before, 58 + 2 * 92 + 12)
            search.querying = false
            verify(nothing.visible)
            compare(nothing.text, "Nothing found")
            keyClick(Qt.Key_Return)
            verify(island.searching)
        }
        // A list appearing under a pointer at rest doesn't take the pick away from the keys.
        function test_the_pointer() {
            const { island, search } = make({})
            tryCompare(island, "width", 660)
            keyClick(Qt.Key_K)
            search.results = [stage.result("a", "Apps"), stage.result("b", "Apps"), stage.result("c", "Apps")]
            tryCompare(island, "height", 58 + 3 * 46 + 12)
            const row = findChild(island, "searchRow2")
            mouseMove(row, 200, 20)
            compare(picked(island), "a")
            mouseMove(row, 210, 24)
            compare(picked(island), "c")
            mouseClick(row, 210, 24)
            tryVerify(() => stage.calls.includes("run c -1"))
        }
    }
}
