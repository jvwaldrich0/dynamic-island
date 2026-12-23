import QtQuick
import QtTest
import "../qml"
import "../qml/chat.js" as C
import "../qml/search.js" as S

Item {
    id: stage
    width: 1000
    height: 700
    property var calls: []

    // ClaudeChat, answering when told to.
    component FakeChat: QtObject {
        property string stage: ""
        readonly property bool busy: stage !== ""
        property string answer: ""
        property string model: ""
        property var commands: []
        property bool trusted: false
        function allow(id, yes) { page.calls.push([id, yes]); commands = commands.map(c => Object.assign({}, c, { state: yes ? "running" : "refused" })); stage = "running" }
        function wants(command) { stage = "asking"; commands = commands.concat([{ id: "t" + commands.length, command: command, state: "asks", output: "" }]) }
        signal finished(string problem)
        function ask(question, earlier) { page.calls.push([question, earlier]); answer = ""; commands = []; stage = "thinking" }
        function stop() { stage = "" }
        function say(text) { stage = "writing"; answer = text }
        function end(problem) { stage = ""; finished(problem || "") }
        property var page: null
    }
    Component { id: chatComp; FakeChat {} }
    Component { id: talkComp; Conversation {} }
    Component { id: cardComp; ChatCard { width: 600; height: fitHeight } }
    Component { id: markComp; Sparkle {} }
    Component { id: windowComp; ChatWindow {} }
    Component { id: islandComp; Island { x: 100; y: 0; systemControls: false } }
    Component { id: searchComp
        QtObject {
            property string query: ""
            property bool querying: false
            property var results: []
            property var frequent: []
            signal queryRequested(string query)
            function prepare() {}
            function run(key, action) { stage.calls.push("run " + key) }
            function launch(key) {}
            function clear() { query = ""; results = [] }
        }
    }
    SignalSpy { id: spy }

    TestCase {
        name: "Chat"
        when: windowShown

        function init() {
            failOnWarning(/TypeError|ReferenceError|Binding loop/)
            stage.calls = []
            spy.target = null
            spy.clear()
        }
        function make() {
            const chat = createTemporaryObject(chatComp, stage, { page: stage })
            const talk = createTemporaryObject(talkComp, stage, { source: chat })
            return { chat: chat, talk: talk }
        }
        // Before the conversation it shows, which temporary objects don't promise.
        property var shown: null
        function show(component, props) { return shown = component.createObject(stage, props) }
        function cleanup() {
            if (shown)
                shown.destroy()
            shown = null
            wait(0)
        }
        function found(runner, title) { return { key: runner + title, runner: runner, title: title || "", subtitle: "", category: "", icon: "", actions: [] } }

        function test_model_name() {
            compare(C.modelName("claude-sonnet-5-6"), "Sonnet 5.6")
            compare(C.modelName("claude-sonnet-6"), "Sonnet 6")
            compare(C.modelName("claude-sonnet-5-6-20261101"), "Sonnet 5.6")
            compare(C.modelName(""), "Claude")
        }
        function test_blocks() {
            compare(C.blocks(""), [])
            compare(C.blocks("Hi\n\n```js\na\n\nb\n```\nBye"), [{ code: false, text: "Hi" }, { code: true, text: "a\n\nb", language: "js" }, { code: false, text: "Bye" }])
            // A paragraph each, but a list in one.
            compare(C.blocks("A\n\nB\nb\n\n1. x\n\n2. y\n\n   z\n\nC").map(b => b.text), ["A", "B\nb", "1. x\n\n2. y\n\n   z", "C"])
            // Still being written.
            compare(C.blocks("Hi\n```py\nx = 1"), [{ code: false, text: "Hi" }, { code: true, text: "x = 1", language: "py" }])
            // A longer fence holds a shorter one.
            compare(C.blocks("````\n```\nx\n```\n````"), [{ code: true, text: "```\nx\n```", language: "" }])
        }
        function test_safe() {
            verify(!C.safe("![x](http://a/b.png)").includes("!["))
            verify(!/<img/i.test(C.safe("a <IMG src='http://a/b.png'> 1 < 2")))
            verify(C.safe("1 < 2").includes("1 < 2"))
            compare(C.safe("# Big"), "#### Big")
            verify(C.opens("https://kde.org"))
            verify(!C.opens("file:///etc/passwd"))
            verify(!C.opens("javascript:x"))
        }
        function test_where_asking_goes() {
            const web = Object.assign(found("krunner_webshortcuts", "w"), { category: "Web" }), app = found("krunner_services", "app"), sum = found("calculator")
            const set = Object.assign(found("krunner_systemsettings", "set"), { category: "Settings" })
            verify(S.offersAsk("why", [], true))
            verify(S.offersAsk("why", [web], true))
            verify(!S.offersAsk("why", [web], false))
            verify(!S.offersAsk("w", [], true))
            verify(S.offersAsk("firefox", [app, web], false))
            verify(!S.offersAsk("2 + 2", [sum], true))
            verify(!S.offersAsk("gh:island", [web], true))
            const order = list => S.withAsk(list, S.question("q"), 5, 8).map(r => r.header !== undefined ? "-" : r.result.title)
            compare(order([app, app, set]), ["-", "app", "app", "-", "set", "q"])
            compare(order([app]), ["app", "q"])
            compare(order([set]), ["set", "q"])
            compare(order([set, web]), ["-", "set", "q", "-", "w"])
            // Apps and settings go up, over documents found before them.
            const doc = Object.assign(found("baloosearch", "doc"), { category: "Documents" })
            compare(order([doc, web]), ["q", "-", "doc", "-", "w"])
            compare(order([doc, app, web, set]), ["-", "app", "-", "set", "q", "-", "doc", "-", "w"])
            compare(order([web]), ["q", "w"])
        }
        function test_commands_as_they_are() {
            compare(C.plainCommand("a\u202eb\n\tc"), "a\ufffdb\n\tc")
            compare(C.tail("1\n2\n3", 2), "… 1 more lines\n2\n3")
            compare(C.tail("1\n2", 2), "1\n2")
        }

        function test_conversation() {
            const { chat, talk } = make()
            talk.ask("  Capital? ")
            compare(stage.calls, [["Capital?", ""]])
            compare(talk.shown, "open")
            compare(talk.turns.get(0).state, "busy")
            chat.say("Can")
            compare(talk.turns.get(0).answer, "Can")
            chat.say("Canberra")
            chat.end()
            compare(talk.turns.get(0).state, "done")
            compare(talk.mark, "")
            talk.ask("And Peru?")
            verify(stage.calls[1][1].includes("Me: Capital?\n\nYou: Canberra"))
            compare(talk.turns.get(0).answer, "Canberra")
            compare(talk.turns.get(1).answer, "")
            // Into the island while it answers.
            talk.minimise()
            compare(talk.mark, "busy")
            chat.say("Lima")
            chat.end()
            compare(talk.mark, "new")
            talk.restore()
            compare(talk.shown, "open")
            talk.minimise()
            compare(talk.mark, "idle")
            talk.close()
            compare(talk.shown, "")
            compare(talk.turns.count, 0)
        }
        function test_stopping_and_trying_again() {
            const { chat, talk } = make()
            talk.ask("One")
            talk.stop()
            compare(talk.turns.get(0).state, "stopped")
            talk.retry()
            compare(talk.turns.count, 1)
            compare(talk.turns.get(0).state, "busy")
            chat.end("signin")
            compare(talk.turns.get(0).state, "failed")
            // A new question while one is being answered takes its place.
            talk.ask("Two")
            talk.ask("Three")
            compare(talk.turns.get(1).state, "stopped")
            compare(talk.turns.get(2).state, "busy")
        }

        function test_card() {
            const { chat, talk } = make()
            const card = show(cardComp, { talk: talk })
            talk.ask("How?")
            card.focusInput()
            const input = findChild(card, "chatInput")
            tryCompare(input, "activeFocus", true)
            const go = findChild(card, "chatGo")
            verify(go.stops)
            verify(findChild(card, "chatStage").visible)
            chat.model = "claude-sonnet-5-6"
            chat.say("Like **this**:\n```sh\nls -l\n```")
            compare(findChild(card, "chatModel").text, "Sonnet 5.6")
            compare(findChild(card, "chatCode").text, "ls -l")
            verify(!findChild(card, "chatStage").visible)
            const code = findChild(card, "chatCode")
            chat.say("Like **this**:\n```sh\nls -l\n```\nor")
            compare(findChild(card, "chatCode"), code)
            chat.say("Like **this**:\n```sh\nls -l\n```")
            chat.end()
            spy.target = card
            spy.signalName = "copyRequested"
            wait(50)
            mouseClick(findChild(card, "chatCopyCode"))
            compare(spy.signalArguments[0][0], "ls -l")
            mouseClick(findChild(card, "chatCopy"))
            compare(spy.signalArguments[1][0], "Like **this**:\n```sh\nls -l\n```")
            verify(!go.ready)
            input.forceActiveFocus()
            keyClick("a")
            keyClick(Qt.Key_Return)
            compare(stage.calls[1][0], "a")
            compare(input.text, "")
            mouseClick(go)
            compare(talk.turns.get(1).state, "stopped")
            spy.clear()
            spy.signalName = "pressed"
            mouseClick(findChild(card, "chatPin"))
            verify(talk.pinned)
            compare(spy.count, 1)
            keyClick(Qt.Key_Escape)
            compare(talk.shown, "small")
            talk.restore()
            mouseClick(findChild(card, "chatMinimise"))
            compare(talk.shown, "small")
            talk.restore()
            mouseClick(findChild(card, "chatClose"))
            compare(talk.shown, "")
        }
        function test_allowing_commands() {
            const { chat, talk } = make()
            const card = show(cardComp, { talk: talk })
            talk.ask("Clean up")
            chat.wants("rm a.txt")
            compare(findChild(card, "chatCommandText").text, "rm a.txt")
            compare(findChild(card, "chatCommandState").text, "Run this?")
            const input = findChild(card, "chatInput")
            card.focusInput()
            // Enter alone runs nothing.
            keyClick(Qt.Key_Return)
            compare(stage.calls.length, 1)
            keyClick(Qt.Key_Return, Qt.ControlModifier)
            compare(stage.calls[1], ["t0", true])
            verify(!chat.trusted)
            chat.commands = [{ id: "t0", command: "rm a.txt", state: "done", output: "gone" }]
            compare(findChild(card, "chatCommandOutput").text, "gone")
            verify(!findChild(card, "chatRun").visible)
            chat.commands = []
            chat.wants("rm b.txt")
            wait(350)
            talk.minimise()
            compare(talk.mark, "asks")
            talk.restore()
            mouseClick(findChild(card, "chatRefuse"))
            compare(stage.calls[2], ["t0", false])
            chat.commands = []
            chat.wants("rm c.txt")
            wait(350)
            mouseClick(findChild(card, "chatRunAll"))
            verify(chat.trusted)
            // Kept with its answer, and not trusted any further than this conversation.
            chat.end()
            compare(JSON.parse(talk.turns.get(0).commands)[0].command, "rm c.txt")
            talk.close()
            verify(!chat.trusted)
        }
        function test_spoken_commands_ask_one_by_one() {
            const { chat, talk } = make()
            const card = show(cardComp, { talk: talk })
            talk.ask("Clean up")
            chat.trusted = true
            chat.end()
            // Trust given to what was typed isn't for what was said.
            talk.ask("Apague tudo", true)
            verify(!chat.trusted)
            chat.wants("rm a.txt")
            verify(findChild(card, "chatRun").visible)
            verify(!findChild(card, "chatRunAll").visible)
            talk.allow("t0", true, true)
            verify(!chat.trusted)
            talk.close()
            verify(!talk.spoken)
        }
        function test_typing_over_an_answer() {
            const { chat, talk } = make()
            const card = show(cardComp, { talk: talk })
            talk.ask("How?")
            chat.say("So")
            chat.end()
            findChild(card, "chatText").forceActiveFocus()
            keyClick("b")
            compare(findChild(card, "chatInput").text, "b")
            tryCompare(findChild(card, "chatInput"), "activeFocus", true)
        }
        function test_long_answers_scroll() {
            const { chat, talk } = make()
            const card = show(cardComp, { talk: talk, mostHeight: 300 })
            talk.ask("How?")
            const list = findChild(card, "chatList")
            let text = ""
            for (let i = 0; i < 40; ++i)
                text += "Line " + i + "\n\n"
            chat.say(text)
            tryCompare(card, "height", 300)
            tryVerify(() => list.end > 200 && Math.abs(list.contentY - list.end) < 2)
            list.follow = false
            list.contentY = 0
            chat.say(text + text)
            wait(50)
            compare(list.contentY, 0)
        }

        function test_window() {
            const { chat, talk } = make()
            const win = show(windowComp, { talk: talk, islandRect: Qt.rect(300, 0, 200, 32) })
            const card = findChild(win.contentItem, "chatCard")
            verify(!win.visible)
            win.comeFrom(Qt.rect(100, 0, 660, 130), 26, true)
            talk.ask("How?")
            verify(win.visible)
            // Out of the search box, square at the edge of the screen.
            compare(win.from, Qt.rect(100, 0, 660, 130))
            verify(card.topRadius < 5)
            tryCompare(win, "t", 1)
            tryCompare(card, "x", (win.room.width - win.cardWidth) / 2)
            compare(card.topRadius, 24)
            // Back to where it was put, out of the island and into it.
            card.dragged(40, 30)
            const at = win.spot
            talk.minimise()
            compare(win.from, Qt.rect(300, 0, 200, 32))
            tryCompare(win, "visible", false)
            talk.restore()
            tryCompare(win, "t", 1)
            compare(win.spot, at)
            // Never off the screen.
            card.dragged(-5000, -5000)
            compare(win.spot, Qt.point(8, 8))
            talk.close()
            tryCompare(win, "visible", false)
            verify(!win.placed)
        }

        function test_from_the_search() {
            const search = createTemporaryObject(searchComp, stage)
            const island = createTemporaryObject(islandComp, stage, { search: search, asksClaude: true })
            spy.target = island
            spy.signalName = "askRequested"
            island.toggleSearch()
            const input = findChild(island, "searchInput")
            tryCompare(input, "activeFocus", true)
            search.querying = true
            input.text = "why is the sky blue"
            search.results = [found("krunner_webshortcuts", "Web")]
            // The web comes first only until the search is over.
            keyClick(Qt.Key_Return)
            wait(450)
            verify(island.searching)
            search.querying = false
            tryCompare(spy, "count", 1)
            compare(spy.signalArguments[0][0], "why is the sky blue")
            verify(!island.searching)
            compare(stage.calls, [])
        }
        function test_enter_waits_for_an_app() {
            const search = createTemporaryObject(searchComp, stage)
            const island = createTemporaryObject(islandComp, stage, { search: search, asksClaude: true })
            island.toggleSearch()
            search.querying = true
            findChild(island, "searchInput").text = "notes"
            search.results = [found("baloosearch", "notes.txt")]
            compare(findChild(island, "searchList").model[0].result.runner, "ask")
            keyClick(Qt.Key_Return)
            wait(450)
            verify(island.searching)
            search.results = [found("krunner_services", "Notes")].concat(search.results)
            tryVerify(() => !island.searching)
            tryVerify(() => stage.calls.includes("run krunner_servicesNotes"))
        }
        function test_the_mark() {
            const mark = show(markComp, {})
            verify(findChild(mark, "claudeStar").visible)
            verify(!findChild(mark, "claudeIcon").visible)
            mark.icon = "folder"
            verify(!findChild(mark, "claudeStar").visible)
            verify(findChild(mark, "claudeIcon").visible)
        }
        function test_off_by_itself() {
            const search = createTemporaryObject(searchComp, stage)
            const island = createTemporaryObject(islandComp, stage, { search: search })
            island.toggleSearch()
            findChild(island, "searchInput").text = "why is the sky blue"
            verify(findChild(island, "searchNothing").visible)
        }
        function test_star_in_the_island() {
            const island = createTemporaryObject(islandComp, stage, { alwaysTime: true })
            const star = findChild(island, "chatStar")
            verify(!star.visible)
            const before = island.size.w
            island.chatMark = "busy"
            compare(island.size.w, before + 28)
            tryCompare(star, "opacity", 1)
            island.chatMark = "new"
            tryCompare(findChild(island, "chatNew"), "scale", 1)
            spy.target = island
            spy.signalName = "chatRequested"
            tryCompare(star, "scale", 1)
            mouseClick(star)
            compare(spy.count, 1)
            verify(!island.open)
        }
    }
}
