import QtQuick
import "market.js" as K

// The Market prices addon on its block: one price and the day's change, taking turns when there
// are several. It's as wide as the widest of them, so the blocks beside it stay put.
Item {
    id: ticker
    // K.rows of the source.
    property var rows: []
    property var options: ({})
    // Whoever holds the turn: a hidden bar, a pointer on the block or an open popup.
    property bool held: false
    readonly property var there: rows.filter(r => r.points.length > 0 || r.price !== "–")
    // Without any price yet, the names hold the place and the popup says why.
    readonly property var all: there.length ? there : rows
    readonly property var shown: options.rotate ? all : all.slice(0, 1)
    readonly property bool empty: shown.length === 0
    property int turn: 0
    readonly property int at: shown.length ? turn % shown.length : 0
    implicitWidth: {
        let widest = 0
        for (let i = 0; i < faces.count; ++i)
            if (faces.itemAt(i))
                widest = Math.max(widest, faces.itemAt(i).implicitWidth)
        return Math.ceil(widest)
    }

    property int turnMs: 8000
    Timer {
        interval: ticker.turnMs
        repeat: true
        running: ticker.shown.length > 1 && !ticker.held
        onTriggered: ticker.turn = (ticker.at + 1) % ticker.shown.length
    }
    Repeater {
        id: faces
        model: ticker.shown.length
        delegate: Row {
            id: face
            required property int index
            readonly property var of: ticker.shown[index] || { kind: "", symbol: "", logo: "", short: "", brief: "", change: null, old: false }
            readonly property bool current: index === ticker.at
            objectName: "priceFace" + index
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: current ? 0 : 4
            x: (ticker.width - width) / 2
            spacing: 6
            opacity: current ? (of.old ? 0.55 : 1) : 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms(260) } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutCubic } }
            component Word: Text {
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            PriceIcon {
                objectName: "addonPriceIcon"
                anchors.verticalCenter: parent.verticalCenter
                visible: ticker.options.icon === true
                kind: face.of.kind
                symbol: face.of.symbol
                logo: face.of.logo
            }
            Word {
                objectName: "addonPriceName"
                visible: ticker.options.name === true
                text: face.of.short
                color: palette.placeholderText
            }
            Word { objectName: "addonPrice"; text: face.of.brief }
            Word {
                objectName: "addonPriceChange"
                visible: ticker.options.change === true && text !== ""
                text: K.changeText(face.of.change)
                color: K.changeColor(face.of.change, palette.placeholderText)
            }
        }
    }
}
