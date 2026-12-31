import QtQuick
import "chat.js" as C
import "translate.js" as T

// The translator in a sidebar: a text, the two languages, and the translation below.
Column {
    id: part
    // TranslatorHub.
    required property var hub
    signal copyRequested(string text)
    signal settingsRequested()
    signal typingWanted()
    function take() { input.take() }
    // "from", "to" or "", the language being chosen.
    property string choosing: ""
    spacing: 10

    PartHead {
        width: parent.width
        title: "Translator"
        note: C.whoAnswers(part.hub.setup.provider, "")
    }
    Row {
        id: pair
        spacing: 6
        Pill {
            objectName: "translateFrom"
            height: 30
            selected: part.choosing === "from"
            text: T.name(part.hub.from) || "Any language"
            toolTip: "The language of the text"
            onClicked: part.choosing = part.choosing === "from" ? "" : "from"
        }
        ControlButton {
            objectName: "translateSwap"
            anchors.verticalCenter: parent.verticalCenter
            enabled: part.hub.from !== ""
            iconName: "document-swap-symbolic"
            iconSize: 16
            toolTip: enabled ? "The other way round" : "Choose the first language to turn them round"
            onClicked: part.hub.swap()
        }
        Pill {
            objectName: "translateTo"
            height: 30
            selected: part.choosing === "to"
            text: T.name(part.hub.to)
            toolTip: "The language to translate into"
            onClicked: part.choosing = part.choosing === "to" ? "" : "to"
        }
    }
    Flow {
        objectName: "translateLanguages"
        visible: part.choosing !== ""
        width: parent.width
        spacing: 5
        Repeater {
            model: part.choosing === "" ? [] : (part.choosing === "from" ? [["", "Any language"]] : []).concat(T.LANGUAGES)
            delegate: Pill {
                required property var modelData
                objectName: "language-" + modelData[0]
                height: 26
                text: modelData[1]
                selected: (part.choosing === "from" ? part.hub.from : part.hub.to) === modelData[0]
                onClicked: {
                    part.hub.optionPicked(part.choosing, modelData[0])
                    part.choosing = ""
                }
            }
        }
    }
    TextArea {
        id: input
        objectName: "translateText"
        width: parent.width
        least: 64
        placeholder: "Text to translate"
        sends: true
        text: part.hub.text
        onEdited: text => part.hub.text = text
        onSent: if (!part.hub.missing) part.hub.translate()
        onTypingWanted: part.typingWanted()
    }
    // Typing breaks the binding, so what comes from outside is put in by hand.
    Connections {
        target: part.hub
        function onTextChanged() { if (input.text !== part.hub.text) input.text = part.hub.text }
    }
    Text {
        objectName: "translateNote"
        visible: text !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: part.hub.problem ? C.problemText(part.hub.problem) : part.hub.missing ? part.hub.missing
            : part.hub.result || part.hub.busy ? "" : C.whereItGoes(part.hub.setup.provider, part.hub.setup.service.address, "When you press Translate, the text ")
        color: part.hub.problem ? "#ff9f0a" : palette.placeholderText
        font.pixelSize: 12
    }
    Rectangle {
        visible: part.hub.result !== ""
        width: parent.width
        height: words.implicitHeight + 24
        radius: 14
        color: palette.base
        border.color: Qt.alpha(palette.windowText, 0.08)
        TextEdit {
            id: words
            objectName: "translateResult"
            x: 14
            y: 12
            width: parent.width - 28 - copy.width
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            text: part.hub.result
            color: palette.windowText
            selectionColor: palette.accent
            selectedTextColor: palette.highlightedText
            font.pixelSize: 14
        }
        CopyButton {
            id: copy
            objectName: "translateCopy"
            anchors.right: parent.right
            anchors.rightMargin: 8
            y: 7
            onClicked: part.copyRequested(part.hub.result)
        }
    }
    Pill {
        objectName: "translateGo"
        readonly property bool setsUp: part.hub.missing !== "" && !part.hub.busy
        height: 30
        primary: !setsUp
        opacity: setsUp || part.hub.busy || part.hub.text.trim() !== "" ? 1 : 0.5
        text: part.hub.busy ? "Stop" : setsUp ? "Set it up" : "Translate"
        onClicked: part.hub.busy ? part.hub.stop() : setsUp ? part.settingsRequested() : part.hub.translate()
    }
}
