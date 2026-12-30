import QtQuick
import "addons.js" as A
import "logic.js" as L

// The Free space addon's popup: every disk, and a click shows what takes the room there in Waldrich Cleaner.
Column {
    id: card
    // DisksLink.disks.
    property var disks: []
    property real maxHeight: 600
    // A disk's folder, or "cleanup".
    signal picked(string path)
    spacing: 6

    Item {
        width: parent.width
        height: 18
        Text {
            text: "Free space"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Text {
            objectName: "disksClean"
            anchors.right: parent.right
            text: "Clean up…"
            color: cleanArea.containsMouse ? palette.windowText : palette.accent
            font.pixelSize: 12
            MouseArea {
                id: cleanArea
                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.picked("cleanup")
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
                model: card.disks
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    objectName: "disk"
                    width: list.width
                    height: 46
                    radius: 10
                    color: area.containsMouse ? palette.button : "transparent"
                    Text {
                        id: left
                        objectName: "diskFree"
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        y: 8
                        text: L.diskSize(row.modelData.free) + " of " + L.diskSize(row.modelData.size)
                        color: row.modelData.level ? A.diskColor(row.modelData.level) : palette.placeholderText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        x: 8
                        y: 7
                        width: left.x - x - 8
                        text: row.modelData.name
                        textFormat: Text.PlainText
                        color: palette.windowText
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                    }
                    Rectangle {
                        x: 8
                        y: 31
                        width: parent.width - 16
                        height: 5
                        radius: 2.5
                        color: Qt.alpha(palette.windowText, 0.15)
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, 1 - row.modelData.free / Math.max(1, row.modelData.size)))
                            height: parent.height
                            radius: parent.radius
                            color: row.modelData.level ? A.diskColor(row.modelData.level) : palette.accent
                        }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.picked(row.modelData.path)
                    }
                }
            }
        }
    }
}
