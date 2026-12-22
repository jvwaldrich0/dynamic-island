import QtQuick
import "catholic.js" as C
import "logic.js" as L

// Today's Liturgy of the Hours as a list, the next one in the accent colour; after the last one,
// tomorrow's. A click asks for that hour's text.
Column {
    id: card

    property bool hour12: false

    // HoursSource, or null while the Hours are off.
    property var hours: null
    property var now: () => new Date()
    readonly property var words: C.LABELS[hours ? hours.language : "en"] || C.LABELS.en
    signal picked(string key)

    visible: hours !== null
    spacing: 4

    property int tick: 0
    readonly property var next: { tick; return hours ? hours.next(now().getTime()) : null }
    readonly property string nextKey: next ? next.key : ""
    // Tomorrow's list once today's last one has passed.
    readonly property var times: {
        tick
        if (!hours)
            return []
        const today = hours.day(0)
        const list = next && today.length && next.ms > today[today.length - 1].ms ? hours.day(1) : today
        return list.map(p => {
            const d = new Date(p.ms)
            return { key: p.key, name: p.name, time: L.clockTime(d, card.hour12) }
        })
    }

    Timer {
        interval: 60000
        repeat: true
        running: card.visible
        onTriggered: card.tick++
    }

    Text {
        objectName: "hoursTitle"
        text: card.words.hours
        bottomPadding: 4
        color: palette.placeholderText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }

    Text {
        objectName: "hoursNone"
        visible: card.times.length === 0
        width: card.width
        wrapMode: Text.Wrap
        text: card.words.noHours
        color: palette.placeholderText
        font.pixelSize: 12
    }

    Repeater {
        model: card.times
        delegate: Item {
            required property var modelData
            readonly property bool isNext: modelData.key === card.nextKey
            objectName: "hourRow-" + modelData.key
            width: card.width
            height: 18
            MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.picked(modelData.key)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.name
                color: isNext ? palette.accent : rowArea.containsMouse ? palette.windowText : palette.placeholderText
                Behavior on color { ColorAnimation { duration: 150 } }
                font.pixelSize: 13
                font.weight: isNext ? Font.DemiBold : Font.Normal
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.time
                color: isNext ? palette.accent : palette.windowText
                font.pixelSize: 13
                font.weight: isNext ? Font.DemiBold : Font.Medium
                font.features: { "tnum": 1 }
            }
        }
    }
}
