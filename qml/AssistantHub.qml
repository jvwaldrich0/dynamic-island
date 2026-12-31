import QtQuick
import Island

// The conversation of the sidebar's assistant, which lasts while the island runs, or until a new one. Only
// there while its part is on.
Item {
    id: hub
    // ProviderSetup.
    required property var setup
    readonly property string provider: setup.provider
    readonly property var service: setup.service
    readonly property Conversation talk: Conversation { source: hub.provider === "claude" ? claude.item : net }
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
    function look() { if (claude.item) claude.item.look() }
    // What was said to one provider isn't for the next one.
    readonly property string who: setup.who
    onWhoChanged: {
        net.stop()
        talk.close()
    }
}
