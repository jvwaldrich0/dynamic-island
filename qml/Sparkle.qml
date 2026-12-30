import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

// The mark of an answer from Claude, which turns and breathes while it's working. Claude's own icon
// when this computer has it, else a star in the accent colour.
Item {
    id: sparkle
    property color tint: palette.accent
    property bool busy: false
    readonly property color warm: Qt.hsva((tint.hsvHue + 0.13) % 1, Math.min(1, tint.hsvSaturation * 0.75), 1, 1)
    implicitWidth: 20
    implicitHeight: 20
    // Its name in the icon theme, "" for the star.
    property string icon: ""
    readonly property bool own: icon !== ""

    Kirigami.Icon {
        id: claude
        objectName: "claudeIcon"
        anchors.fill: parent
        visible: sparkle.own
        source: sparkle.icon
        // Else 20 becomes 16.
        roundToIconSize: false
    }
    SequentialAnimation {
        running: sparkle.busy && sparkle.visible && sparkle.own && !Motion.reduced
        loops: Animation.Infinite
        alwaysRunToEnd: true
        ParallelAnimation {
            // The app's icon is a square, which would only tumble.
            NumberAnimation { target: claude; property: "rotation"; from: 0; to: sparkle.icon.endsWith("symbol") ? 180 : 0; duration: 1300; easing.type: Easing.InOutCubic }
            SequentialAnimation {
                NumberAnimation { target: claude; property: "scale"; to: 0.78; duration: 650; easing.type: Easing.InOutQuad }
                NumberAnimation { target: claude; property: "scale"; to: 1; duration: 650; easing.type: Easing.OutBack }
            }
        }
        ScriptAction { script: claude.rotation = 0 }
    }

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
        objectName: "claudeStar"
        visible: !sparkle.own
        width: sparkle.width * 0.86
        y: sparkle.height - height
    }
    Star {
        id: small
        visible: !sparkle.own
        width: sparkle.width * 0.38
        x: sparkle.width - width
    }
    // Finishes the turn it's in instead of jumping back.
    SequentialAnimation {
        running: sparkle.busy && sparkle.visible && !sparkle.own && !Motion.reduced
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
