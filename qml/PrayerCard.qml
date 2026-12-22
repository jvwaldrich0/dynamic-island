import QtQuick
import "logic.js" as L

// Today's prayer times as a list under the timer, the next one in the accent colour; after the
// last one, tomorrow's. Used for the Islamic prayers and the Liturgy of the Hours.
Column {
    id: card

    property bool hour12: false

    // { day(offset), next(nowMs) } or null while prayer times are off.
    property var prayers: null
    property var now: () => new Date()
    property string title: "PRAYER TIMES"
    property string emptyText: "Set a city in Settings → Weather for prayer times"
    // Only the next one, when there's no room for the whole list.
    property bool onlyNext: false
    // The times can be clicked, to read that prayer.
    property bool clickable: false
    signal picked(string key)

    visible: prayers !== null
    spacing: 4

    property int tick: 0
    readonly property var next: { tick; return prayers ? prayers.next(now().getTime()) : null }
    readonly property string nextKey: next ? next.key : ""
    // Tomorrow's list once today's last prayer has passed.
    readonly property var times: {
        tick
        if (!prayers)
            return []
        const today = prayers.day(0)
        const list = next && today.length && next.ms > today[today.length - 1].ms ? prayers.day(1) : today
        return list.map(p => {
            const d = new Date(p.ms)
            return { key: p.key, name: p.name, time: L.clockTime(d, card.hour12) }
        }).filter(p => !card.onlyNext || p.key === card.nextKey)
    }

    Timer {
        interval: 60000
        repeat: true
        running: card.visible
        onTriggered: card.tick++
    }

    Text {
        text: card.title
        bottomPadding: 4
        color: palette.placeholderText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }

    Text {
        objectName: "prayerNoPlace"
        visible: card.times.length === 0
        width: card.width
        wrapMode: Text.Wrap
        text: card.emptyText
        color: palette.placeholderText
        font.pixelSize: 12
    }

    Repeater {
        model: card.times
        delegate: Item {
            required property var modelData
            readonly property bool isNext: modelData.key === card.nextKey
            objectName: "prayerRow-" + modelData.key
            width: card.width
            height: 18
            MouseArea {
                id: rowArea
                anchors.fill: parent
                enabled: card.clickable
                hoverEnabled: enabled
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: card.picked(modelData.key)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.name
                color: isNext ? palette.accent : rowArea.containsMouse ? palette.windowText : palette.placeholderText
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
