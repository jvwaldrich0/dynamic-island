import QtQuick
import QtQuick.Shapes

// The outline the island and its addons share. Notch: flush with the screen top, with small curves
// into the panel (ear). Pill: four rounded corners (topR). Only one of the two is ever non-zero.
Shape {
    id: shape
    property real r: 12
    property real ear: 0
    property real topR: 0
    property color fill: "black"
    property color edge: "transparent"
    property bool edged: false
    // It hangs from the top bar, so no edge is drawn between the two.
    property bool hanging: false
    readonly property real corner: ear + topR
    readonly property int turn: topR > 0 ? PathArc.Clockwise : PathArc.Counterclockwise
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        objectName: "islandFill"
        fillColor: shape.fill
        strokeWidth: shape.edged ? 1 : -1
        strokeColor: shape.edge
        startX: shape.width + shape.ear - shape.topR; startY: 0
        PathArc { x: shape.width; y: shape.corner; radiusX: shape.corner; radiusY: shape.corner; direction: shape.turn }
        PathLine { x: shape.width; y: shape.height - shape.r }
        PathArc { x: shape.width - shape.r; y: shape.height; radiusX: shape.r; radiusY: shape.r }
        PathLine { x: shape.r; y: shape.height }
        PathArc { x: 0; y: shape.height - shape.r; radiusX: shape.r; radiusY: shape.r }
        PathLine { x: 0; y: shape.corner }
        PathArc { x: shape.topR - shape.ear; y: 0; radiusX: shape.corner; radiusY: shape.corner; direction: shape.turn }
        // The fill closes by itself; the edge only with this.
        PathLine { x: shape.hanging ? shape.topR - shape.ear : shape.width + shape.ear - shape.topR; y: 0 }
    }
}
