import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// Where a question for a Conversation is typed, with the button that sends it or stops the answer.
Rectangle {
    id: bar
    required property var talk
    property string placeholder
    // Whether Tab stops at it.
    property bool tabStop: false
    // The question went off.
    signal asked()
    // Pressed, in a window that may not have the keyboard.
    signal typingWanted()

    function take() { input.forceActiveFocus() }
    function add(text) {
        take()
        input.insert(input.length, text)
    }
    function send() {
        if (!input.text.trim())
            return
        const text = input.text
        input.clear()
        asked()
        talk.ask(text)
    }

    height: 42
    radius: 21
    color: palette.alternateBase
    border.width: 1
    border.color: Qt.alpha(palette.accent, input.activeFocus ? 0.7 : 0)
    Behavior on border.color { ColorAnimation { duration: Motion.ms(160) } }
    TextInput {
        id: input
        objectName: "chatInput"
        anchors.left: parent.left
        anchors.leftMargin: 18
        anchors.right: go.left
        anchors.rightMargin: 10
        height: parent.height
        verticalAlignment: TextInput.AlignVCenter
        focus: true
        clip: true
        activeFocusOnTab: bar.tabStop
        Accessible.name: bar.placeholder
        color: palette.windowText
        selectionColor: palette.accent
        selectedTextColor: palette.highlightedText
        font.pixelSize: 14
        onAccepted: bar.send()
        // Not Enter alone, which may be meant for what was being typed.
        Keys.onPressed: event => {
            if (!(event.modifiers & Qt.ControlModifier) || (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter))
                return
            event.accepted = true
            const asks = bar.talk.busy ? bar.talk.source.commands.find(c => c.state === "asks") : null
            if (asks)
                bar.talk.allow(asks.id, true, false)
        }
        Text {
            visible: !input.text && !input.preeditText
            anchors.verticalCenter: parent.verticalCenter
            text: bar.placeholder
            color: palette.placeholderText
            font: input.font
        }
        HoverHandler { cursorShape: Qt.IBeamCursor }
        TapHandler { onPressedChanged: if (pressed) bar.typingWanted() }
    }
    // Sends what's typed, or stops the answer being written.
    Rectangle {
        id: go
        objectName: "chatGo"
        readonly property bool stops: bar.talk.busy && !input.text.trim()
        readonly property bool ready: stops || input.text.trim() !== ""
        function press() { stops ? bar.talk.stop() : bar.send() }
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: ready ? palette.accent : palette.button
        scale: goArea.pressed ? 0.86 : ready ? 1 : 0.9
        Behavior on color { ColorAnimation { duration: Motion.ms(180) } }
        Behavior on scale { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutBack } }
        activeFocusOnTab: bar.tabStop && ready
        Accessible.role: Accessible.Button
        Accessible.name: stops ? "Stop" : "Send"
        Accessible.onPressAction: press()
        Keys.onPressed: event => { if (L.isPress(event)) press() }
        FocusRing {}
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 16
            height: 16
            source: go.stops ? "media-playback-stop" : "go-up"
            color: go.ready ? palette.highlightedText : palette.placeholderText
            isMask: true
        }
        MouseArea {
            id: goArea
            anchors.fill: parent
            enabled: go.ready
            cursorShape: Qt.PointingHandCursor
            onClicked: go.press()
        }
    }
}
