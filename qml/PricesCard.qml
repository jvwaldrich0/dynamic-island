import QtQuick
import QtQuick.Shapes
import "market.js" as K

// The followed prices in the addon's popup: each one's name, its day as a small chart, the price
// and the day's change. Under them, the news about them.
Flickable {
    id: card
    // K.rows of the source.
    property var rows: []
    // NewsSource, or null for none.
    property var news: null
    signal picked(string url)
    property real maxHeight: 600
    implicitHeight: Math.min(contentHeight, maxHeight)
    height: implicitHeight
    contentHeight: list.height
    interactive: contentHeight > height
    clip: interactive

    Column {
        id: list
        width: card.width
        spacing: 14
        Repeater {
            // By count, so a new reading only changes the texts.
            model: card.rows.length
            delegate: Item {
                id: row
                required property int index
                readonly property var of: card.rows[index] || { id: "", kind: "", logo: "", name: "", symbol: "", price: "", change: null, points: [], note: "", old: false }
                readonly property color tint: K.changeColor(of.change, palette.placeholderText)
                objectName: "price-" + of.id
                width: list.width
                height: 34 + (note.visible ? note.height + 4 : 0)
                PriceIcon {
                    id: icon
                    objectName: "priceIcon"
                    y: 3
                    width: 28
                    height: 28
                    kind: row.of.kind
                    symbol: row.of.symbol
                    logo: row.of.logo
                }
                Text {
                    id: title
                    anchors.right: chart.left
                    anchors.rightMargin: 8
                    anchors.left: icon.right
                    anchors.leftMargin: 10
                    y: subtitle.visible ? 0 : 8
                    text: row.of.name
                    elide: Text.ElideRight
                    color: palette.windowText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Text {
                    id: subtitle
                    x: 38
                    y: 18
                    visible: row.of.symbol !== row.of.name
                    text: row.of.symbol
                    color: palette.placeholderText
                    font.pixelSize: 11
                }
                Shape {
                    id: chart
                    objectName: "priceChart"
                    x: 146
                    y: 5
                    width: 70
                    height: 24
                    visible: row.of.points.length > 1
                    opacity: row.of.old ? 0.5 : 1
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: row.tint
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap
                        PathPolyline { path: K.line(row.of.points, chart.width, chart.height) }
                    }
                }
                Text {
                    objectName: "priceNow"
                    anchors.right: parent.right
                    y: change.visible ? 0 : 8
                    text: row.of.price
                    opacity: row.of.old ? 0.6 : 1
                    color: palette.windowText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                Rectangle {
                    id: change
                    anchors.right: parent.right
                    y: 18
                    width: percent.implicitWidth + 12
                    height: 16
                    radius: 8
                    visible: percent.text !== ""
                    opacity: row.of.old ? 0.6 : 1
                    color: Qt.alpha(row.tint, 0.16)
                    Text {
                        id: percent
                        objectName: "priceChange"
                        anchors.centerIn: parent
                        text: K.changeText(row.of.change)
                        color: row.tint
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
                Text {
                    id: note
                    objectName: "priceNote"
                    x: 38
                    y: 34
                    width: parent.width - x
                    visible: text !== ""
                    text: row.of.note
                    wrapMode: Text.WordWrap
                    color: palette.placeholderText
                    font.pixelSize: 11
                }
            }
        }
        Text {
            objectName: "newsTitle"
            visible: !!card.news && card.news.on
            text: "News"
            topPadding: 4
            color: palette.placeholderText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.letterSpacing: 0.6
        }
        Text {
            objectName: "newsNote"
            visible: text !== ""
            text: card.news ? card.news.note : ""
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Repeater {
            model: card.news ? card.news.rows : []
            delegate: Column {
                id: entry
                required property var modelData
                required property int index
                objectName: "news-" + index
                width: list.width
                spacing: 2
                Accessible.role: Accessible.Link
                Accessible.name: modelData.title
                Accessible.onPressAction: card.picked(modelData.link)
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: card.picked(entry.modelData.link) }
                Text {
                    objectName: "newsHeadline"
                    width: parent.width
                    text: entry.modelData.title
                    // It comes from the internet: never as HTML.
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: over.hovered ? palette.accent : palette.windowText
                    font.pixelSize: 13
                }
                Text {
                    objectName: "newsAbout"
                    width: parent.width
                    text: entry.modelData.note
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: palette.placeholderText
                    font.pixelSize: 11
                }
            }
        }
    }
}
