import QtQuick
import "market.js" as K

// The sign of something followed by the Market prices addon: a coin's own, a metal drawn as a small
// medal with its chemical symbol, a company's logo, or its first letter when there's no picture.
Item {
    id: sign
    property string kind
    property string symbol
    // Where a company's logo is, "" when unknown.
    property string logo: ""
    readonly property var metal: K.METALS[kind === "metal" ? symbol : ""] || null
    readonly property string picture: kind === "crypto" ? K.coin(symbol) : logo
    readonly property bool pictured: art.item !== null && art.item.ready
    implicitWidth: 18
    implicitHeight: 18

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        visible: !sign.pictured
        color: sign.metal ? sign.metal.dark : K.badgeColor(sign.symbol)
        gradient: sign.metal ? shine : null
        border.width: sign.metal ? Math.max(1, width / 18) : 0
        border.color: sign.metal ? sign.metal.dark : "transparent"
        Gradient {
            id: shine
            GradientStop { position: 0; color: sign.metal ? sign.metal.light : "transparent" }
            GradientStop { position: 1; color: sign.metal ? sign.metal.mid : "transparent" }
        }
        Text {
            objectName: "priceLetter"
            anchors.centerIn: parent
            text: sign.metal ? sign.metal.sign : sign.symbol.charAt(0)
            color: sign.metal ? sign.metal.ink : "#ffffff"
            font.pixelSize: Math.round(sign.width * (sign.metal ? 0.5 : 0.56))
            font.weight: Font.Bold
        }
    }
    Loader {
        id: art
        anchors.fill: parent
        active: sign.picture !== ""
        sourceComponent: sign.kind === "crypto" ? coin : company
    }
    // Already round.
    Component {
        id: coin
        Image {
            readonly property bool ready: status === Image.Ready
            source: sign.picture
            sourceSize: Qt.size(64, 64)
            mipmap: true
        }
    }
    // Square ones from B3 fill the circle. Twelve Data's reach their edges, so they get room around
    // them, on white like most of them are.
    Component {
        id: company
        Rectangle {
            readonly property bool ready: loader.status === Image.Ready
            visible: ready
            radius: width / 2
            color: "#ffffff"
            CoverArt {
                anchors.centerIn: parent
                width: Math.round(parent.width * (sign.kind === "us" ? 0.66 : 1))
                height: width
                radius: sign.kind === "us" ? width / 6 : width / 2
                color: "transparent"
                source: sign.picture
            }
            // CoverArt keeps its own picture to itself.
            Image {
                id: loader
                visible: false
                source: sign.picture
                sourceSize: Qt.size(128, 128)
                asynchronous: true
            }
        }
    }
}
