import QtQuick
import "logic.js" as L

// The Firewall addon's popup: whether it protects, the switch, the answer to a change on trial, who was kept out last, and the way to
// Waldrich Firewall, where the rules are.
Column {
    id: card
    // FirewallLink.state, and whether it waits for the password.
    property var now: ({})
    property bool asking: false
    property date clock: new Date()
    // Seconds that are left of a trial.
    property int seconds: 0
    Timer {
        running: !!card.now.until
        interval: 250
        repeat: true
        triggeredOnStart: true
        onTriggered: card.seconds = L.secondsTo(card.now.until, Date.now())
    }
    // "on", "off", "keep" and "undo", or a page of its window: "firewall", "rules" or "programs".
    signal picked(string what)
    spacing: 8

    component Action: Text {
        id: action
        property string what
        color: area.containsMouse ? palette.windowText : palette.accent
        font.pixelSize: 12
        Accessible.name: text
        Accessible.role: Accessible.Button
        Accessible.onPressAction: card.picked(what)
        MouseArea {
            id: area
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.picked(action.what)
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
        height: 34
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: "Firewall"
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Text {
                objectName: "firewallSaid"
                text: card.asking ? "Waiting for the password…" : L.firewallSaid(card.now)
                color: L.firewallKind(card.now) === "trouble" ? "#ff9f0a" : palette.placeholderText
                font.pixelSize: 11
            }
        }
        SlideSwitch {
            objectName: "firewallSwitch"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !!card.now.installed && !!card.now.answers && !card.now.until
            opacity: card.asking ? 0.5 : 1
            on: !!card.now.on
            accent: palette.accent
            onToggled: card.picked(on ? "off" : "on")
        }
    }
    Note {
        objectName: "firewallTrial"
        visible: !!card.now.until
        text: "It goes back by itself in " + card.seconds + " s."
    }
    Row {
        visible: !!card.now.until && !!card.now.mine
        spacing: 18
        Action {
            objectName: "firewallKeep"
            what: "keep"
            text: "It works, keep it"
        }
        Action {
            objectName: "firewallUndo"
            what: "undo"
            text: "Go back"
        }
    }
    Note {
        objectName: "firewallWrong"
        visible: text !== ""
        text: card.now.said || ""
        color: "#ff9f0a"
    }
    Note {
        objectName: "firewallBlocked"
        readonly property var last: card.now.blocked || null
        visible: last !== null
        text: last ? "Kept out: " + (last.service || "port " + last.port) + ", from " + last.from + " · " + L.agoText(last.at, card.clock.getTime()) : ""
    }
    Row {
        spacing: 18
        Action {
            objectName: "firewallOpen"
            what: "firewall"
            text: card.now.set ? "Open Waldrich Firewall" : "Set it up…"
        }
        Action {
            objectName: "firewallPrograms"
            what: "programs"
            text: "Who gets in…"
        }
    }
}
