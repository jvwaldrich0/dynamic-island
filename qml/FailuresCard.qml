import QtQuick
import "logic.js" as L

// The Failed services addon's popup: what failed, and a click opens its log in Vitro Logs.
Column {
    id: card
    // LogsLink.failures.
    property var failures: []
    property real now: Date.now()
    property real maxHeight: 600
    signal picked(var failure)
    signal cleared()
    spacing: 6

    Item {
        width: parent.width
        height: 18
        Text {
            objectName: "failuresTitle"
            text: card.failures.length ? "Failed services" : "Nothing failed"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Text {
            objectName: "failuresClear"
            visible: card.failures.length > 0
            anchors.right: parent.right
            text: "Clear"
            color: clearArea.containsMouse ? palette.windowText : palette.accent
            font.pixelSize: 12
            MouseArea {
                id: clearArea
                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.cleared()
            }
        }
    }
    Flickable {
        width: parent.width
        height: Math.min(list.height, card.maxHeight - 24)
        contentHeight: list.height
        interactive: contentHeight > height
        clip: interactive
        Column {
            id: list
            width: parent.width
            Repeater {
                model: card.failures
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    objectName: "failure"
                    width: list.width
                    height: 44
                    radius: 10
                    color: area.containsMouse ? palette.button : "transparent"
                    Rectangle {
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        // Running again: it isn't broken now.
                        color: row.modelData.running ? "#ff9f0a" : "#ff453a"
                        opacity: row.modelData.old || row.modelData.seen ? 0.5 : 1
                    }
                    Text {
                        id: when
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        y: 6
                        // When it failed isn't known for the ones from before.
                        text: row.modelData.at ? L.ago(row.modelData.at, card.now) : ""
                        color: palette.placeholderText
                        font.pixelSize: 11
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        x: 26
                        y: 5
                        width: when.x - x - 8
                        text: row.modelData.unit.replace(/\.service$/, "") + (row.modelData.times > 1 ? " · " + row.modelData.times + "×" : "")
                        textFormat: Text.PlainText
                        color: palette.windowText
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                    }
                    Text {
                        x: 26
                        y: 23
                        width: parent.width - x - 8
                        text: row.modelData.running ? "Running again" : row.modelData.reason
                        textFormat: Text.PlainText
                        color: palette.placeholderText
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.picked(row.modelData)
                    }
                }
            }
        }
    }
}
