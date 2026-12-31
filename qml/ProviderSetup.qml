import QtQuick
import Island
import "sidebar.js" as S

// Who answers in the left sidebar, for the assistant and for whatever else asks a provider. It's chosen once,
// and kept with the assistant's options, whether or not that part is on.
Item {
    id: setup
    required property var prefs
    readonly property var options: S.parse(prefs.sidebars.leftParts, "left").find(p => p.id === "assistant").options
    function setOption(key, value) { prefs.sidebars.leftParts = JSON.stringify(S.setOption(S.parse(prefs.sidebars.leftParts, "left"), "assistant", key, value)) }
    readonly property string provider: options.provider
    // service.once(text, instructions) is one answer to one text.
    readonly property Assistant service: Assistant {
        provider: setup.provider
        address: setup.provider === "ollama" ? setup.options.ollamaAddress : setup.provider === "openai" ? setup.options.openaiAddress : ""
        model: setup.provider ? setup.options[setup.provider + "Model"] || "" : ""
        keys: setup.options.keys
        onKeysEdited: keys => setup.setOption("keys", keys)
    }
    // Another one than before.
    readonly property string who: provider + " " + service.address
    // Claude Code may have been installed meanwhile.
    function look() { if (provider === "claude") service.changed() }
}
