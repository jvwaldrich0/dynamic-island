import QtQuick
import "addons.js" as A

// The Updates addon's popup: what waits, what is being done, and the way to Waldrich Store, which shows the list before anything changes.
Column {
    id: card
    // StoreLink.state.
    property var now: ({})
    // "updates", "job", or "look" to ask the sources.
    signal picked(string page)
    spacing: 8

    component Action: Text {
        id: action
        property string page
        color: area.containsMouse ? palette.windowText : palette.accent
        font.pixelSize: 12
        MouseArea {
            id: area
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.picked(action.page)
        }
    }

    Item {
        width: parent.width
        height: 18
        Text {
            text: "Updates"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Action {
            objectName: "storeLook"
            anchors.right: parent.right
            visible: !card.now.active
            enabled: !card.now.checking
            page: "look"
            text: card.now.checking ? "Looking…" : "Look now"
        }
    }
    Column {
        width: parent.width
        spacing: 6
        visible: !!card.now.active
        Text {
            objectName: "storeJob"
            width: parent.width
            text: card.now.title || ""
            textFormat: Text.PlainText
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Rectangle {
            visible: !card.now.asking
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
        Text {
            visible: !!card.now.asking
            text: "Waiting for your password"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }
    Text {
        objectName: "storeWhat"
        visible: !card.now.active
        width: parent.width
        text: A.waiting(card.now) || "Everything is up to date"
        color: palette.windowText
        font.pixelSize: 13
        wrapMode: Text.Wrap
        lineHeight: 1.3
    }
    Text {
        objectName: "storeRestart"
        visible: !!card.now.restart && !card.now.active
        width: parent.width
        text: "The computer has to restart to finish the last update"
        color: "#ff9f0a"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }
    Text {
        visible: !!card.now.problem && !card.now.active
        width: parent.width
        text: "Not all of the sources answered"
        color: palette.placeholderText
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }
    Action {
        objectName: "storeOpen"
        page: card.now.active ? "job" : "updates"
        text: card.now.active ? "Show it in Waldrich Store" : card.now.count > 0 ? "See the list…" : "Open Waldrich Store"
    }
}
