import QtQuick
import "logic.js" as L

// "What's playing?" in a corner of the Music tab: the button, how the listening goes, and the answer.
Item {
    id: card
    // SongFinder, null while it's off in the settings.
    property var finder: null
    // With a player there, the button is only its icon.
    property bool small: false
    signal copyRequested(string text)
    signal linkRequested(string url)

    readonly property string doing: finder ? finder.state : ""
    readonly property bool found: finder !== null && finder.title !== ""
    readonly property string words: !finder ? "" : finder.problem || asked && finder.missing || ""
    property bool asked: false
    readonly property bool grown: doing !== "" || found || words !== ""
    function close() {
        asked = false
        finder.clear()
    }
    // Only while it can be seen.
    onVisibleChanged: if (!visible && doing) finder.stop()
    Component.onDestruction: if (finder && doing) finder.stop()

    visible: finder !== null
    width: grown ? 250 : button.width
    height: grown ? box.height : button.height

    Pill {
        id: button
        objectName: "songFind"
        visible: !card.grown
        anchors.right: parent.right
        height: 30
        iconName: "edit-find-symbolic"
        text: card.small ? "" : "What's playing?"
        toolTip: card.finder && card.finder.microphone ? "What's playing? Listens to the microphone for ten seconds and asks Shazam" : "What's playing? Listens to this computer for ten seconds and asks Shazam"
        onClicked: {
            card.asked = true
            card.finder.start()
        }
    }
    Rectangle {
        id: box
        visible: card.grown
        width: parent.width
        height: inside.implicitHeight + 24
        radius: 16
        color: palette.alternateBase
        border.color: Qt.alpha(palette.windowText, 0.1)
        Column {
            id: inside
            x: 14
            y: 12
            width: parent.width - 28
            spacing: 8
            Text {
                objectName: "songTitle"
                width: parent.width - (close.visible ? close.width : 0)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: card.doing === "listening" ? (card.finder.microphone ? "Listening to the microphone…" : "Listening to this computer…") : card.doing === "asking" ? "Asking Shazam…"
                    : card.found ? card.finder.title : "What's playing?"
                color: palette.windowText
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
            Text {
                objectName: "songArtist"
                visible: text !== ""
                width: parent.width
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 5
                elide: Text.ElideRight
                text: card.doing ? "" : card.found ? card.finder.artist : card.words
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Rectangle {
                visible: card.doing !== ""
                width: parent.width
                height: 4
                radius: 2
                color: palette.button
                Rectangle {
                    objectName: "songProgress"
                    width: parent.width * (card.finder ? card.finder.progress : 0)
                    height: parent.height
                    radius: 2
                    // As dictation shows it.
                    color: card.doing === "listening" ? "#ff453a" : palette.accent
                }
            }
            Row {
                spacing: 6
                Pill {
                    objectName: "songStop"
                    visible: card.doing !== ""
                    height: 28
                    text: "Stop"
                    onClicked: card.finder.stop()
                }
                Pill {
                    objectName: "songSearch"
                    visible: card.found && !card.doing
                    height: 28
                    text: "Search"
                    toolTip: "Searches the web for it, with DuckDuckGo"
                    onClicked: card.linkRequested(L.songSearch(card.finder.title, card.finder.artist))
                }
                Pill {
                    objectName: "songPage"
                    visible: card.found && !card.doing && card.finder.link !== ""
                    height: 28
                    text: "Shazam"
                    toolTip: card.finder ? card.finder.link : ""
                    onClicked: card.linkRequested(card.finder.link)
                }
                CopyButton {
                    objectName: "songCopy"
                    visible: card.found && !card.doing
                    onClicked: card.copyRequested([card.finder.title, card.finder.artist].filter(t => t).join(" – "))
                }
                Pill {
                    objectName: "songAgain"
                    visible: !card.doing && !card.found
                    height: 28
                    text: "Try again"
                    onClicked: card.finder.start()
                }
            }
        }
        ControlButton {
            id: close
            objectName: "songClose"
            visible: card.doing === ""
            anchors.right: parent.right
            anchors.rightMargin: 6
            y: 6
            iconName: "window-close-symbolic"
            iconSize: 13
            iconColor: palette.placeholderText
            toolTip: "Close"
            onClicked: card.close()
        }
    }
}
