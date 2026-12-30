import QtQuick
import "logic.js" as L

// One running job: its name, how far it is, and a button to stop it when its app takes that.
Item {
    id: row
    // One of JobsModel.summary's.
    property var job: ({})
    // The only one there is: it tells the sizes and the speed instead of what it does.
    property bool alone: false
    signal cancelled()
    height: 42

    JobTile { id: tile; y: 2 }
    Column {
        anchors.left: tile.right
        anchors.leftMargin: 10
        anchors.right: percent.left
        anchors.rightMargin: 10
        spacing: 3
        Text {
            width: parent.width
            text: L.jobName(row.job)
            textFormat: Text.PlainText
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            readonly property string timeLeft: L.jobTimeLeft(row.job)
            width: parent.width
            text: row.alone && row.job.totalBytes > 0
                  ? L.formatSize(row.job.processedBytes || 0) + " of " + L.formatSize(row.job.totalBytes)
                    + (row.job.speed > 0 ? " · " + L.formatSize(row.job.speed) + "/s" : "") + (timeLeft ? " · " + timeLeft + " left" : "")
                  : L.jobVerb(row.job) + (timeLeft ? " · " + timeLeft + " left" : "")
            textFormat: Text.PlainText
            color: palette.placeholderText
            font.pixelSize: 11
            elide: Text.ElideRight
        }
        Rectangle {
            width: parent.width
            height: 3
            radius: 1.5
            color: palette.button
            Rectangle {
                width: parent.width * (row.job.percent || 0) / 100
                height: parent.height
                radius: 1.5
                color: palette.accent
            }
        }
    }
    Text {
        id: percent
        anchors.right: stop.visible ? stop.left : parent.right
        anchors.rightMargin: stop.visible ? 4 : 0
        y: 4
        text: (row.job.percent || 0) + "%"
        color: palette.placeholderText
        font.pixelSize: 12
        font.features: { "tnum": 1 }
    }
    ControlButton {
        id: stop
        objectName: "jobCancel"
        visible: !!row.job.waldrichCancel
        anchors.right: parent.right
        anchors.rightMargin: -6
        iconName: "dialog-close-symbolic"
        iconSize: 14
        onClicked: row.cancelled()
        Accessible.name: "Cancel"
        Accessible.role: Accessible.Button
    }
}
