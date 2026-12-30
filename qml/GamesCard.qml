import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// The Games addon's popup: the game that runs and for how long, whether notices are held meanwhile, and the ones played last, to start again.
Column {
    id: card
    // GamesLink.state, and its clock() at the last minute.
    property var now: ({})
    property real at: 0
    property date clock: new Date()
    signal started(string key)
    signal opened(string page)
    signal holdPicked(bool on)
    readonly property var running: now.running || []
    readonly property var recent: now.recent || []
    spacing: 8

    component Heading: Text {
        color: palette.placeholderText
        font.pixelSize: 12
    }

    Heading {
        visible: card.running.length > 0
        text: "Playing"
    }
    Repeater {
        model: card.running
        delegate: Item {
            id: game
            required property var modelData
            width: card.width
            height: 20
            Text {
                objectName: "gameName"
                anchors.left: parent.left
                anchors.right: time.left
                anchors.rightMargin: 10
                text: L.gameName(game.modelData)
                textFormat: Text.PlainText
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                id: time
                objectName: "gameTime"
                anchors.right: parent.right
                text: L.playTime(card.at - game.modelData.from)
                color: palette.windowText
                font.pixelSize: 13
                font.features: { "tnum": 1 }
            }
        }
    }
    Item {
        width: parent.width
        height: 34
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: "Hold notices"
                color: palette.windowText
                font.pixelSize: 13
            }
            Text {
                objectName: "gameHolding"
                text: card.now.holding ? "Held until the game ends" : card.running.length && card.now.hold ? "They come through now" : "While a game runs"
                color: palette.placeholderText
                font.pixelSize: 11
            }
        }
        SlideSwitch {
            objectName: "gameHold"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            on: !!card.now.hold
            accent: palette.accent
            onToggled: card.holdPicked(!on)
        }
    }
    Heading {
        visible: card.recent.length > 0
        text: "Played last"
    }
    Column {
        width: parent.width
        Repeater {
            model: card.recent
            delegate: Rectangle {
                id: row
                required property var modelData
                objectName: "gameRecent"
                width: parent.width
                height: 32
                radius: 9
                color: area.containsMouse ? Qt.alpha(palette.windowText, 0.1) : "transparent"
                activeFocusOnTab: true
                Accessible.name: "Play " + modelData.name
                Accessible.role: Accessible.Button
                Accessible.onPressAction: card.started(modelData.key)
                Kirigami.Icon {
                    id: play
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: "media-playback-start"
                    color: area.containsMouse ? palette.accent : palette.windowText
                    isMask: true
                }
                Text {
                    anchors.left: play.right
                    anchors.leftMargin: 8
                    anchors.right: when.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    color: palette.windowText
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                Text {
                    id: when
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: L.ago(row.modelData.last, card.clock.getTime())
                    color: palette.placeholderText
                    font.pixelSize: 11
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.started(row.modelData.key)
                }
            }
        }
    }
    Text {
        objectName: "gamesOpen"
        text: "Open Waldrich Games"
        color: open.containsMouse ? palette.windowText : palette.accent
        font.pixelSize: 12
        Accessible.name: text
        Accessible.role: Accessible.Button
        Accessible.onPressAction: card.opened("all")
        MouseArea {
            id: open
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.opened("all")
        }
    }
}
