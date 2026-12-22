import QtQuick
import "addons.js" as A
import "logic.js" as L

// The graphics card in the NVIDIA addon's popup.
Column {
    id: card
    // NvidiaStats.
    property var gpu: null
    readonly property var read: gpu ? gpu.card : ({})
    readonly property bool told: read.name !== undefined
    // In the units on the card's box: 6144 MiB is "6 GB".
    function gb(mib) { return L.gb(mib * 1e9 / 1024) }
    spacing: 14

    Column {
        width: parent.width
        spacing: 2
        Text {
            width: parent.width
            text: card.told ? card.read.name.replace(/^NVIDIA /, "") : "NVIDIA graphics"
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            text: !card.gpu || !card.gpu.available ? "nvidia-smi isn't installed. It comes with NVIDIA's driver."
                : card.gpu.asleep ? "Asleep, to save power" : card.told ? "Driver " + card.read.driver : "Reading…"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }
    Repeater {
        model: !card.told || card.gpu.asleep ? [] : [
            { name: "Use", percent: card.read.use, text: card.read.use + "%" },
            { name: "Memory", percent: A.share(card.read.memoryUsed, card.read.memoryTotal), text: card.gb(card.read.memoryUsed) + " of " + card.gb(card.read.memoryTotal) + " GB" },
            { name: "Temperature", percent: card.read.heat, text: card.read.heat + "°" },
            { name: "Fan", percent: card.read.fan, text: card.read.fan + "%" },
            { name: "Power", percent: -1, there: card.read.power >= 0, text: card.read.power + " W" },
            { name: "Clock", percent: -1, there: card.read.clock >= 0, text: card.read.clock + " MHz" }
        ].filter(r => r.percent >= 0 || r.there)
        delegate: Column {
            id: row
            required property var modelData
            width: card.width
            spacing: 5
            Item {
                width: parent.width
                height: name.implicitHeight
                Text {
                    id: name
                    text: row.modelData.name
                    color: palette.placeholderText
                    font.pixelSize: 12
                }
                Text {
                    anchors.right: parent.right
                    text: row.modelData.text
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
            Rectangle {
                visible: row.modelData.percent >= 0
                width: parent.width
                height: 4
                radius: 2
                color: palette.button
                Rectangle {
                    width: parent.width * Math.min(100, Math.max(0, row.modelData.percent)) / 100
                    height: parent.height
                    radius: 2
                    // NVIDIA's green, then the island's own warning colour.
                    color: row.modelData.percent >= 85 ? "#ff9f0a" : "#76b900"
                }
            }
        }
    }
}
