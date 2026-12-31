import QtQuick

// "Deleted · Undo" for a few seconds after something is removed.
Rectangle {
    id: bar
    objectName: "undoBar"
    property var pending: null
    property int ms: 6000
    // undo() puts it back; expire(), if given, runs once undo is no longer offered.
    function offer(text, undo, expire) {
        finish()
        pending = { text: text, undo: undo, expire: expire || null }
        timer.restart()
    }
    function finish() {
        const p = pending
        pending = null
        timer.stop()
        if (p && p.expire)
            p.expire()
    }
    function run() {
        const p = pending
        pending = null
        timer.stop()
        if (p)
            p.undo()
    }
    Timer {
        id: timer
        interval: bar.ms
        onTriggered: bar.finish()
    }

    visible: opacity > 0
    opacity: bar.pending ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
    width: undoRow.implicitWidth + 28
    height: 34
    radius: 17
    color: palette.button
    border.color: palette.dark
    Row {
        id: undoRow
        anchors.centerIn: parent
        spacing: 14
        Text {
            objectName: "undoText"
            anchors.verticalCenter: parent.verticalCenter
            text: bar.pending ? bar.pending.text : ""
            color: palette.windowText
            font.pixelSize: 12
        }
        Text {
            objectName: "undoButton"
            anchors.verticalCenter: parent.verticalCenter
            text: "Undo"
            color: undoArea.containsMouse ? Qt.lighter(palette.accent, 1.2) : palette.accent
            font.pixelSize: 12
            font.weight: Font.DemiBold
            MouseArea {
                id: undoArea
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: bar.run()
            }
        }
    }
}
