import QtQuick
import org.kde.kirigami as Kirigami

// Dictation in a sidebar: a button that opens the microphone, and the text to change and copy.
Column {
    id: part
    // DictationHub.
    required property var hub
    // The translator is there to pass it on to.
    property bool translates: false
    signal copyRequested(string text)
    signal translateRequested(string text)
    signal typingWanted()
    readonly property bool listening: hub.doing === "listening"
    spacing: 10

    PartHead {
        width: parent.width
        title: "Dictation"
        noteName: "dictationState"
        note: part.listening ? "The microphone is on" : part.hub.doing === "writing" ? "Writing it down…" : ""
        CopyButton {
            objectName: "dictationCopy"
            visible: part.hub.text !== ""
            onClicked: part.copyRequested(part.hub.text)
        }
        ControlButton {
            objectName: "dictationClear"
            visible: part.hub.text !== ""
            iconName: "edit-clear-all"
            iconSize: 15
            iconColor: palette.placeholderText
            toolTip: "Clear"
            onClicked: part.hub.text = ""
        }
    }
    // Before what comes and goes, so that Stop is where Speak was.
    Row {
        spacing: 8
        Rectangle {
            id: mic
            objectName: "dictationMic"
            // Not to be missed while it's on.
            readonly property color red: "#ff453a"
            function press() { part.listening ? part.hub.stop() : part.hub.start() }
            enabled: part.hub.missing === "" && part.hub.doing !== "writing"
            opacity: enabled ? 1 : 0.5
            width: label.implicitWidth + 50
            height: 30
            radius: 15
            color: part.listening ? red : palette.accent
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: label.text
            Accessible.onPressAction: press()
            Keys.onPressed: event => {
                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                    event.accepted = true
                    press()
                }
            }
            FocusRing {}
            // Grows with the voice.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Math.round(6 * part.hub.level)
                z: -1
                visible: part.listening
                radius: height / 2
                color: Qt.alpha(mic.red, 0.35)
            }
            Kirigami.Icon {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 15
                height: 15
                source: part.listening ? "media-playback-stop" : "audio-input-microphone-symbolic"
                color: palette.highlightedText
                isMask: true
            }
            Text {
                id: label
                x: 36
                anchors.verticalCenter: parent.verticalCenter
                text: part.listening ? "Stop" : part.hub.doing ? "Writing…" : "Speak"
                color: palette.highlightedText
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: mic.press()
            }
        }
        Pill {
            objectName: "dictationTranslate"
            visible: part.translates && part.hub.text !== ""
            height: 30
            text: "To the translator"
            onClicked: part.translateRequested(part.hub.text)
        }
    }
    TextArea {
        id: area
        objectName: "dictationText"
        visible: part.hub.text !== ""
        width: parent.width
        placeholder: "What you say"
        text: part.hub.text
        onEdited: text => part.hub.text = text
        onTypingWanted: part.typingWanted()
    }
    Connections {
        target: part.hub
        function onTextChanged() { if (area.text !== part.hub.text) area.text = part.hub.text }
    }
    Text {
        objectName: "dictationNote"
        visible: text !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: part.hub.missing || part.hub.problem || (part.hub.text || part.hub.doing ? "" : "Speak Portuguese, for now. It's written down on this computer after a pause, and the sound isn't kept.")
        color: part.hub.problem && !part.hub.missing ? "#ff9f0a" : palette.placeholderText
        font.pixelSize: 12
    }
}
