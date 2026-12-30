import QtQuick
import QtQuick.Shapes

// A ring filled to a percentage, with an optional letter in the middle.
Shape {
    id: ring
    // -1 leaves it empty.
    property real percent: -1
    property color tint: palette.windowText
    property color track: palette.dark
    property string mark: ""
    property real line: 2.2
    readonly property real radius: (width - line) / 2 - 0.4
    implicitWidth: mark ? 20 : 14
    implicitHeight: implicitWidth
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: "transparent"
        strokeColor: ring.track
        strokeWidth: ring.line
        PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: ring.radius; radiusY: ring.radius; startAngle: 0; sweepAngle: 360 }
    }
    ShapePath {
        fillColor: "transparent"
        // A round cap draws a dot even at 0%.
        strokeColor: ring.percent > 0 ? ring.tint : "transparent"
        strokeWidth: ring.line
        capStyle: ShapePath.RoundCap
        PathAngleArc {
            centerX: ring.width / 2; centerY: ring.height / 2; radiusX: ring.radius; radiusY: ring.radius
            startAngle: -90
            sweepAngle: 360 * Math.max(0, Math.min(100, ring.percent)) / 100
            Behavior on sweepAngle { NumberAnimation { duration: Motion.ms(400); easing.type: Easing.OutCubic } }
        }
    }
    Text {
        anchors.centerIn: parent
        text: ring.mark
        color: palette.windowText
        font.pixelSize: 9
        font.weight: Font.Bold
    }
}
