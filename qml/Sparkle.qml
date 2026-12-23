import QtQuick
import QtQuick.Shapes

// The mark of an answer from Claude: a star in the accent colour, which turns and breathes while
// it's working.
Item {
    id: sparkle
    property color tint: palette.accent
    property bool busy: false
    readonly property color warm: Qt.hsva((tint.hsvHue + 0.13) % 1, Math.min(1, tint.hsvSaturation * 0.75), 1, 1)
    implicitWidth: 20
    implicitHeight: 20

    component Star: Shape {
        id: star
        // How far the sides bend in, 0 to the middle.
        readonly property real c: width / 2
        preferredRendererType: Shape.CurveRenderer
        height: width
        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: star.width; y2: star.width
                GradientStop { position: 0.1; color: sparkle.warm }
                GradientStop { position: 0.9; color: sparkle.tint }
            }
            startX: star.c; startY: 0
            PathCubic { x: star.width; y: star.c; control1X: star.c * 1.12; control1Y: star.c * 0.72; control2X: star.c * 1.28; control2Y: star.c * 0.88 }
            PathCubic { x: star.c; y: star.width; control1X: star.c * 1.28; control1Y: star.c * 1.12; control2X: star.c * 1.12; control2Y: star.c * 1.28 }
            PathCubic { x: 0; y: star.c; control1X: star.c * 0.88; control1Y: star.c * 1.28; control2X: star.c * 0.72; control2Y: star.c * 1.12 }
            PathCubic { x: star.c; y: 0; control1X: star.c * 0.72; control1Y: star.c * 0.88; control2X: star.c * 0.88; control2Y: star.c * 0.72 }
        }
    }

    Star {
        id: big
        width: sparkle.width * 0.86
        y: sparkle.height - height
    }
    Star {
        id: small
        width: sparkle.width * 0.38
        x: sparkle.width - width
    }
    // Finishes the turn it's in instead of jumping back.
    SequentialAnimation {
        running: sparkle.busy && sparkle.visible
        loops: Animation.Infinite
        alwaysRunToEnd: true
        ParallelAnimation {
            NumberAnimation { target: big; property: "rotation"; from: 0; to: 90; duration: 900; easing.type: Easing.InOutCubic }
            SequentialAnimation {
                NumberAnimation { target: big; property: "scale"; to: 0.72; duration: 450; easing.type: Easing.InOutQuad }
                NumberAnimation { target: big; property: "scale"; to: 1; duration: 450; easing.type: Easing.OutBack }
            }
            SequentialAnimation {
                NumberAnimation { target: small; property: "scale"; to: 1.5; duration: 450; easing.type: Easing.InOutQuad }
                NumberAnimation { target: small; property: "scale"; to: 1; duration: 450; easing.type: Easing.InOutQuad }
            }
        }
    }
}
