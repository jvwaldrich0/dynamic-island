import QtQuick
import QtTest
import "../qml"
import "../qml/addons.js" as A
import "../qml/chat.js" as C
import "../qml/sidebar.js" as S

// The assistant's part and its options, with a stand-in for the C++ service.
Item {
    id: stage
    width: 700
    height: 800
    property var log: []

    component Reply: QtObject {
        property string stage: "thinking"
        property string text: ""
        property var noted: () => {}
        signal finished(string problem)
        function stop() { noted() }
    }
    Component { id: replyComp; Reply {} }
    component Service: QtObject {
        property string address: "http://localhost:11434"
        property string model: "small"
        property string missing: ""
        property bool hasKey: false
        property var models: []
        property string modelsProblem: ""
        property bool lookingForModels: false
        property var last: null
        signal keySaved(string problem)
        function ask(messages) {
            stage.log.push(messages.map(m => m.role[0] + ":" + m.text).join("|"))
            last = replyComp.createObject(stage, { noted: () => stage.log.push("stopped") })
            return last
        }
        function lookForModels() { stage.log.push("look") }
        function setKey(key) { stage.log.push("key " + key.length) }
        function forgetKey() { stage.log.push("forget") }
    }
    component Hub: Item {
        id: hub
        property var options: S.entry("assistant").options
        function setOption(key, value) { options = Object.assign({}, options, { [key]: value }) }
        readonly property string provider: options.provider
        readonly property string who: provider + " " + service.address
        readonly property Service service: Service {}
        readonly property AssistantSource net: AssistantSource { service: hub.service; turns: () => hub.talk.list() }
        readonly property Conversation talk: Conversation { source: hub.net }
    }
    Component { id: partComp; Item { width: 344; height: 600; property alias hub: hub; property alias part: part; Hub { id: hub } AssistantPart { id: part; hub: hub; width: parent.width; height: implicitHeight } } }
    Component { id: optionsComp; Item { width: 500; height: 600; property alias hub: hub; property alias page: page; Hub { id: hub } AssistantSettings { id: page; hub: hub; width: parent.width } } }
    SignalSpy { id: spy }

    TestCase {
        id: tc
        name: "Assistant"
        when: windowShown
        function init() {
            stage.log = []
            failOnWarning(/ReferenceError|TypeError|Binding loop/)
        }

        // --- The part among the others ---

        function test_only_at_the_left_and_off() {
            for (const text of ["", "[]", JSON.stringify([{ id: "calendar", on: true }, { id: "todo", on: false }])]) {
                const mine = S.parse(text, "left").find(p => p.id === "assistant")
                verify(mine && !mine.on)
                compare(mine.options.provider, "")
                verify(!S.parse(text, "right").some(p => p.id === "assistant"))
            }
            const prefs = { sidebars: { left: true, right: true, leftParts: '[{"id":"assistant","on":true}]', rightParts: '[{"id":"assistant","on":true}]' } }
            verify(S.partOn(prefs, "left", "assistant") && !S.partOn(prefs, "right", "assistant"))
            prefs.sidebars.left = false
            verify(!S.partOn(prefs, "left", "assistant"))
            // None of the options could hold a key.
            verify(!Object.keys(S.entry("assistant").options).some(k => /key$|secret|token/i.test(k)))
        }
        function test_where_it_goes() {
            const says = (provider, address) => C.whereItGoes(provider, address)
            verify(says("ollama", "http://localhost:11434").includes("stays on this computer"))
            verify(says("ollama", "http://[::1]:11434").includes("stays on this computer"))
            verify(says("ollama", "http://localhost.example.com").includes("goes to the Ollama at localhost.example.com, without encryption"))
            verify(!says("ollama", "https://box.example.com").includes("without"))
            verify(says("openai", "https://api.example.com/v1").includes("api.example.com"))
            verify(says("anthropic", "").includes("Anthropic") && says("claude", "").includes("Claude Code"))
            compare(says("", ""), "")
            compare(C.whoAnswers("ollama", "small"), "Ollama · small")
            compare(C.whoAnswers("claude", "claude-sonnet-5-6"), "Claude Code · Sonnet 5.6")
        }

        // --- The conversation ---

        function make(missing) {
            const all = createTemporaryObject(partComp, stage)
            all.hub.setOption("provider", "ollama")
            all.hub.service.missing = missing || ""
            waitForRendering(all)
            return all
        }
        function type(all, text) {
            const input = findChild(all.part, "chatInput")
            input.forceActiveFocus()
            for (const c of text)
                keyClick(c)
            keyClick(Qt.Key_Return)
        }
        function test_a_conversation() {
            const all = make(), hub = all.hub
            verify(findChild(all.part, "assistantHint").text.includes("stays on this computer"))
            type(all, "hi")
            compare(stage.log, ["u:hi"])
            verify(hub.talk.busy)
            hub.service.last.text = "Hello **you**"
            compare(hub.talk.turns.get(0).answer, "Hello **you**")
            hub.service.last.finished("")
            verify(!hub.talk.busy)
            compare(hub.talk.turns.get(0).state, "done")
            // The next one takes along what was said.
            type(all, "and")
            compare(stage.log[1], "u:hi|a:Hello **you**|u:and")
            hub.service.last.finished("Overloaded")
            compare(hub.talk.turns.get(1).state, "failed")
            tryVerify(() => findChild(all.part, "chatList").turnsHeight > 0)
            // What failed isn't part of it.
            type(all, "x")
            compare(stage.log[2], "u:hi|a:Hello **you**|u:x")
            mouseClick(findChild(all.part, "chatGo"))
            compare(stage.log[3], "stopped")
            compare(hub.talk.turns.get(2).state, "stopped")
            mouseClick(findChild(all.part, "assistantNew"))
            compare(hub.talk.turns.count, 0)
        }
        function test_copy_and_links() {
            const all = make(), hub = all.hub
            spy.target = all.part
            type(all, "hi")
            hub.service.last.text = "See ![x](https://example.com/spy.png) <img src='https://example.com/spy.png'> [this](https://example.com)"
            hub.service.last.finished("")
            tryVerify(() => findChild(all.part, "chatText") !== null)
            const text = findChild(all.part, "chatText")
            verify(!text.getFormattedText(0, text.length).includes("<img"))
            spy.signalName = "linkRequested"
            spy.clear()
            text.linkActivated("file:///etc/passwd")
            compare(spy.count, 0)
            text.linkActivated("https://example.com")
            compare(spy.count, 1)
            spy.signalName = "copyRequested"
            spy.clear()
            wait(400)
            mouseClick(findChild(all.part, "chatCopy"))
            compare(spy.count, 1)
            verify(spy.signalArguments[0][0].startsWith("See !["))
        }
        function test_it_grows_and_then_scrolls() {
            const all = make(), before = all.part.implicitHeight
            verify(before < 160)
            type(all, "hi")
            all.hub.service.last.text = "line\n\n".repeat(80)
            tryCompare(all.part, "implicitHeight", all.part.tallest)
            tryVerify(() => { const l = findChild(all.part, "chatList"); return l.contentY > 100 && Math.abs(l.contentY - l.end) < 1 })
        }
        function test_not_set_up() {
            const all = make("Choose a model.")
            compare(findChild(all.part, "assistantHint").text, "Choose a model.")
            verify(!findChild(all.part, "chatInput").enabled)
            spy.target = all.part
            spy.signalName = "settingsRequested"
            spy.clear()
            mouseClick(findChild(all.part, "assistantSetUp"))
            compare(spy.count, 1)
        }

        // --- Its options ---

        function test_nothing_is_chosen_first() {
            const all = createTemporaryObject(optionsComp, stage)
            waitForRendering(all)
            const radio = key => findChild(all.page, "assistantProvider-" + key)
            for (const p of C.PROVIDERS)
                verify(radio(p.key) && !radio(p.key).checked)
            verify(!findChild(all.page, "assistantWhere").visible && !findChild(all.page, "assistantModel").visible)
            compare(stage.log, [])
            mouseClick(radio("ollama"))
            compare(all.hub.provider, "ollama")
            verify(findChild(all.page, "assistantAddress").visible && !findChild(all.page, "assistantKey").visible)
            compare(findChild(all.page, "assistantAddress").text, "http://localhost:11434")
            tryVerify(() => stage.log.includes("look"))
            all.hub.service.models = ["small:latest", "big:7b"]
            const model = findChild(all.page, "assistantModel")
            compare(model.count, 2)
            wait(20)
            // A list isn't a choice.
            compare(model.editText, "")
            model.activated(1)
            compare(all.hub.options.ollamaModel, "big:7b")
            all.hub.service.modelsProblem = "Ollama isn't running at localhost:11434."
            compare(findChild(all.page, "assistantProblem").text, "Ollama isn't running at localhost:11434.")
        }
        function test_the_key_only_goes_to_the_service() {
            const all = createTemporaryObject(optionsComp, stage)
            all.hub.setOption("provider", "anthropic")
            waitForRendering(all)
            verify(!findChild(all.page, "assistantAddress").visible)
            const key = findChild(all.page, "assistantKey")
            compare(key.echoMode, TextInput.Password)
            key.text = "sk-made-up"
            mouseClick(findChild(all.page, "assistantKeySave"))
            verify(stage.log.includes("key 10"))
            compare(key.text, "")
            verify(!JSON.stringify(all.hub.options).includes("sk-"))
            all.hub.service.keySaved("The wallet is shut.")
            compare(findChild(all.page, "assistantProblem").text, "The wallet is shut.")
            all.hub.service.hasKey = true
            all.hub.service.keySaved("")
            verify(!key.visible && findChild(all.page, "assistantKeyKept").visible)
            verify(stage.log.includes("look"))
            mouseClick(findChild(all.page, "assistantKeyForget"))
            verify(stage.log.includes("forget"))
        }
        function test_off_there_is_nothing_to_choose() {
            const all = createTemporaryObject(optionsComp, stage)
            all.page.hub = null
            verify(!findChild(all.page, "assistantProvider-ollama"))
        }
    }
}
