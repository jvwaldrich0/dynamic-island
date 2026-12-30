import QtQuick
import QtQuick.Shapes

// The bar along the top of the screen while windows fill it. It comes down behind the island and the
// blocks, in their colour, so they melt into it, and goes back up as they come apart.
Item {
    id: strip
    required property var bar
    // See-through, the corners would show the blur ending at the bar.
    readonly property real corner: bar.roundScreen && bar.fillOpacity > 0.999 ? bar.cornerRadius * bar.merge * bar.shown : 0
    width: parent.width
    height: bar.stripBottom
    visible: height > 0.5

    Shape {
        objectName: "topBarShape"
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Qt.rgba(palette.window.r, palette.window.g, palette.window.b, strip.bar.fillOpacity)
            strokeWidth: strip.bar.lightLook ? 1 : -1
            strokeColor: Qt.rgba(0, 0, 0, 0.14)
            // The sides and the top are off the screen, and their edge with them.
            startX: -2; startY: -2
            PathLine { x: strip.width + 2; y: -2 }
            PathLine { x: strip.width + 2; y: strip.height + strip.corner }
            PathLine { x: strip.width; y: strip.height + strip.corner }
            PathArc { x: strip.width - strip.corner; y: strip.height; radiusX: strip.corner; radiusY: strip.corner; direction: PathArc.Counterclockwise }
            PathLine { x: strip.corner; y: strip.height }
            PathArc { x: 0; y: strip.height + strip.corner; radiusX: strip.corner; radiusY: strip.corner; direction: PathArc.Counterclockwise }
            PathLine { x: -2; y: strip.height + strip.corner }
            PathLine { x: -2; y: -2 }
        }
    }

    // The thin edge the island has in the cover's colour, faded out along the bar.
    Rectangle {
        objectName: "topBarGlow"
        readonly property var island: strip.bar.island
        readonly property bool on: strip.bar.joinedUp && island !== null && island.coverTinted && island.musicShown && island.mode === "compact"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: Math.min(parent.width, strip.bar.islandRect.width * 1.6)
        height: 2
        opacity: on ? 0.8 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(260) } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: strip.bar.island ? strip.bar.island.coverTint : "transparent" }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    // Like a title bar's.
    MouseArea {
        objectName: "topBarArea"
        anchors.fill: parent
        onDoubleClicked: strip.bar.doubleClicked()
    }
}
