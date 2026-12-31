import QtQuick
import "chat.js" as C

// The assistant in a sidebar: its conversation, and a line to ask.
Item {
    id: part
    // AssistantHub.
    required property var hub
    property string claudeIcon: ""
    // The most it grows to.
    property int tallest: 420
    signal copyRequested(string text)
    signal linkRequested(string url)
    signal settingsRequested()
    signal typingWanted()

    readonly property var talk: hub.talk
    function take() { if (input.enabled) input.take() }
    readonly property bool empty: talk.turns.count === 0
    readonly property string missing: hub.service.missing
    readonly property real wanted: empty ? hint.implicitHeight : list.turnsHeight + 8
    implicitHeight: head.height + 10 + Math.min(wanted, tallest - head.height - 62) + 10 + input.height

    Item {
        id: head
        width: parent.width
        height: 28
        Text {
            id: title
            anchors.verticalCenter: parent.verticalCenter
            text: "Assistant"
            color: palette.windowText
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
        Text {
            objectName: "assistantWho"
            anchors.left: title.right
            anchors.leftMargin: 10
            anchors.right: fresh.left
            anchors.rightMargin: 6
            anchors.baseline: title.baseline
            text: C.whoAnswers(part.hub.provider, part.talk.source ? part.talk.source.model : "")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: palette.placeholderText
            font.pixelSize: 12
        }
        ControlButton {
            id: fresh
            objectName: "assistantNew"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !part.empty
            iconName: "list-add"
            iconSize: 15
            toolTip: "New conversation; this one is forgotten"
            onClicked: part.talk.close()
        }
    }
    Column {
        id: hint
        visible: part.empty
        y: head.height + 10
        width: parent.width
        spacing: 12
        Text {
            objectName: "assistantHint"
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: part.missing || C.whereItGoes(part.hub.provider, part.hub.service.address)
            color: palette.placeholderText
            font.pixelSize: 13
        }
        Pill {
            objectName: "assistantSetUp"
            visible: part.missing !== ""
            height: 30
            text: "Set it up"
            onClicked: part.settingsRequested()
        }
    }
    ChatList {
        id: list
        y: head.height + 10
        width: parent.width
        height: input.y - 10 - y
        side: 0
        talk: part.talk
        claudeIcon: part.claudeIcon
        onCopyRequested: text => part.copyRequested(text)
        onLinkRequested: url => part.linkRequested(url)
        onTyped: text => input.add(text)
    }
    ChatInput {
        id: input
        width: parent.width
        anchors.bottom: parent.bottom
        talk: part.talk
        tabStop: true
        enabled: part.missing === "" || !part.empty
        opacity: enabled ? 1 : 0.5
        placeholder: part.empty ? "Ask something" : "Ask something else"
        onAsked: list.follow = true
        onTypingWanted: part.typingWanted()
    }
}
