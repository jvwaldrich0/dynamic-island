import QtQuick
import "logic.js" as L

// The Last backup addon's popup: when it was, what is wrong, a backup now, and the way to Waldrich Backup, where files are brought back.
Column {
    id: card
    // BackupLink.state.
    property var now: ({})
    property date clock: new Date()
    property bool hour12: false
    // "backup" and "stop", or a page of its window: "overview" or "restore".
    signal picked(string page)
    readonly property bool busy: !!now.kind
    spacing: 8

    component Action: Text {
        id: action
        property string page
        color: area.containsMouse ? palette.windowText : palette.accent
        font.pixelSize: 12
        Accessible.name: text
        Accessible.role: Accessible.Button
        Accessible.onPressAction: card.picked(page)
        MouseArea {
            id: area
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.picked(action.page)
        }
    }
    component Note: Text {
        width: parent.width
        textFormat: Text.PlainText
        color: palette.placeholderText
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    Item {
        width: parent.width
        height: 18
        Text {
            text: "Last backup"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Action {
            objectName: "backupNow"
            anchors.right: parent.right
            visible: card.busy || !!card.now.made
            page: card.busy ? "stop" : "backup"
            text: card.busy ? "Stop" : "Back up now"
        }
    }
    Text {
        objectName: "backupWhen"
        width: parent.width
        text: {
            const at = card.now.good
            if (card.busy)
                return L.backupJob(card.now).title + (card.now.percent >= 0 ? " · " + card.now.percent + "%" : "…")
            return !card.now.made ? "Backups aren't set up" : at > 0 ? L.shortDate(at) + ", " + L.clockTime(new Date(at), card.hour12) + " · " + L.agoText(at, card.clock.getTime()) : "No complete backup yet"
        }
        color: palette.windowText
        font.pixelSize: 13
        font.weight: Font.DemiBold
        wrapMode: Text.Wrap
    }
    Rectangle {
        visible: card.busy
        width: parent.width
        height: 5
        radius: 2.5
        color: Qt.alpha(palette.windowText, 0.15)
        Rectangle {
            width: parent.width * Math.max(0, Math.min(100, card.now.percent ?? 0)) / 100
            height: parent.height
            radius: parent.radius
            color: palette.accent
        }
    }
    Note {
        objectName: "backupWrong"
        visible: !card.busy && text !== ""
        text: card.now.say || (card.now.late ? "There is no recent backup" : "")
        color: "#ff9f0a"
    }
    Note {
        objectName: "backupWaits"
        visible: !card.busy && text !== ""
        text: card.now.waitsSay || ""
    }
    Note {
        objectName: "backupPlace"
        visible: text !== ""
        text: card.now.target || ""
        wrapMode: Text.NoWrap
        elide: Text.ElideMiddle
    }
    Row {
        spacing: 18
        Action {
            objectName: "backupOpen"
            page: "overview"
            text: card.now.made ? "Open Waldrich Backup" : "Set it up…"
        }
        Action {
            objectName: "backupRestore"
            visible: !!card.now.made && card.now.good > 0
            page: "restore"
            text: "Get files back…"
        }
    }
}
