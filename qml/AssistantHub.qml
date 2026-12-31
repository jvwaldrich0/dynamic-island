import QtQuick
import Island
import "sidebar.js" as S

// The sidebar's assistant: the provider that was chosen and the conversation with it, which lasts while the
// island runs, or until a new one. Only there while its part is on (S.partOn).
Item {
    id: hub
    required property var prefs
    readonly property string side: S.SIDES.find(s => S.partOn(prefs, s, "assistant")) || "left"
    readonly property var options: S.parse(prefs.sidebars[side + "Parts"], side).find(p => p.id === "assistant").options
    function setOption(key, value) {
        prefs.sidebars[side + "Parts"] = JSON.stringify(S.setOption(S.parse(prefs.sidebars[side + "Parts"], side), "assistant", key, value))
    }
    readonly property string provider: options.provider
    readonly property Conversation talk: Conversation { source: hub.provider === "claude" ? claude.item : net }
    // For the translator and the like: service.once(text, instructions).
    readonly property Assistant service: Assistant {
        provider: hub.provider
        address: hub.provider === "ollama" ? hub.options.ollamaAddress : hub.provider === "openai" ? hub.options.openaiAddress : ""
        model: hub.provider ? hub.options[hub.provider + "Model"] || "" : ""
        keys: hub.options.keys
        onKeysEdited: keys => hub.setOption("keys", keys)
    }
    AssistantSource {
        id: net
        service: hub.service
        turns: () => hub.talk.list()
    }
    Loader {
        id: claude
        active: hub.provider === "claude"
        sourceComponent: ClaudeChat { talksOnly: true }
    }
    // Claude Code may have been installed meanwhile.
    function look() {
        if (claude.item) {
            claude.item.look()
            service.changed()
        }
    }
    // What was said to one provider isn't for the next one.
    readonly property string who: provider + " " + service.address
    onWhoChanged: {
        net.stop()
        talk.close()
    }
}
