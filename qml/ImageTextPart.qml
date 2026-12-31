import QtQuick

// Text from an image in a sidebar: where the picture comes from, and the words in it to change and copy.
Column {
    id: part
    // ImageTextHub.
    required property var hub
    // The translator is there to pass it on to.
    property bool translates: false
    signal copyRequested(string text)
    signal translateRequested(string text)
    signal typingWanted()
    readonly property bool dropping: hub.dropping
    spacing: 10

    PartHead {
        width: parent.width
        title: "Text from an image"
        noteName: "imageReads"
        note: part.hub.missing ? "" : part.hub.reads.join(", ")
        CopyButton {
            objectName: "imageCopy"
            visible: part.hub.text !== ""
            onClicked: part.copyRequested(part.hub.text)
        }
    }
    Rectangle {
        id: target
        width: parent.width
        height: inside.implicitHeight + 24
        radius: 14
        color: part.dropping ? Qt.alpha(palette.accent, 0.18) : "transparent"
        border.color: part.dropping ? palette.accent : Qt.alpha(palette.windowText, 0.16)
        opacity: part.hub.missing ? 0.6 : 1
        Column {
            id: inside
            x: 14
            y: 12
            width: parent.width - 28
            spacing: 10
            Text {
                objectName: "imageNote"
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: part.hub.missing || (part.dropping ? "Let go to read it" : part.hub.doing === "picking" ? "Mark a part of the screen, Esc to cancel"
                    : part.hub.doing === "reading" ? "Reading…" : part.hub.problem || "Drop a picture here, or take one. It's read on this computer.")
                color: part.hub.problem && !part.hub.doing && !part.dropping ? "#ff9f0a" : palette.placeholderText
                font.pixelSize: 12
            }
            Flow {
                visible: part.hub.missing === ""
                width: parent.width
                spacing: 6
                Pill {
                    objectName: "imageScreen"
                    visible: part.hub.doing === ""
                    height: 30
                    text: "Part of the screen"
                    onClicked: part.hub.fromScreen()
                }
                Pill {
                    objectName: "imageClipboard"
                    visible: part.hub.doing === ""
                    height: 30
                    text: "Clipboard"
                    onClicked: part.hub.fromClipboard()
                }
                Pill {
                    objectName: "imageCancel"
                    visible: part.hub.doing !== ""
                    height: 30
                    text: "Cancel"
                    onClicked: part.hub.cancel()
                }
            }
        }
        DropArea {
            id: drop
            objectName: "imageDrop"
            anchors.fill: parent
            enabled: part.hub.missing === ""
            onContainsDragChanged: part.hub.dropping = containsDrag
            keys: ["text/uri-list"]
            onDropped: event => {
                if (!event.urls.length)
                    return
                event.accept(Qt.CopyAction)
                part.hub.fromFile(event.urls[0])
            }
        }
    }
    TextArea {
        id: area
        objectName: "imageText"
        visible: part.hub.text !== ""
        width: parent.width
        most: 240
        placeholder: "Text of the image"
        text: part.hub.text
        onEdited: text => part.hub.text = text
        onTypingWanted: part.typingWanted()
    }
    Connections {
        target: part.hub
        function onTextChanged() { if (area.text !== part.hub.text) area.text = part.hub.text }
    }
    Pill {
        objectName: "imageTranslate"
        visible: part.translates && part.hub.text !== ""
        height: 30
        text: "To the translator"
        onClicked: part.translateRequested(part.hub.text)
    }
}
