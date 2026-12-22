import QtQuick
import "logic.js" as L

// Who's at the computer, in the Profile addon's popup.
Column {
    id: card
    // A.profile()'s { name, nick, note, picture, account }.
    property var person: ({ name: "", nick: "", note: "", picture: "", account: "" })
    property real uptime: 0
    spacing: 12

    CoverArt {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 84
        height: 84
        radius: 42
        source: card.person.picture
        fallbackIcon: "user-identity"
    }
    component Line: Text {
        width: card.width
        horizontalAlignment: Text.AlignHCenter
        visible: text !== ""
        color: palette.placeholderText
        font.pixelSize: 12
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }
    Column {
        width: parent.width
        spacing: 3
        Line {
            objectName: "profileName"
            text: card.person.name
            color: palette.windowText
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }
        Line {
            text: card.person.nick
            color: palette.accent
            font.pixelSize: 13
        }
    }
    Line {
        text: card.person.note
        color: palette.windowText
    }
    Column {
        width: parent.width
        spacing: 3
        Line { text: card.person.account }
        Line { text: card.uptime > 0 ? L.uptimeText(card.uptime) : "" }
    }
}
