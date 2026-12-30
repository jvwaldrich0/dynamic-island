import QtQuick
import "tiles.js" as T

// A layout drawn small: in the island to drop a window on, and in the settings.
Item {
    id: thumb
    property var tiles: []
    // Indexes of the lit tiles, which show as one when a window spans several.
    property var lit: []
    property color accent: "#0a84ff"
    property color ink: "white"
    property real gap: 3
    property real radius: 5

    readonly property rect litRect: {
        if (!lit.length)
            return Qt.rect(0, 0, 0, 0)
        const p = place(T.bounds(tiles, lit))
        return Qt.rect(p.x, p.y, p.w, p.h)
    }
    function place(t) { return T.pixels(t, { x: 0, y: 0, w: width, h: height }, gap, 0) }

    Repeater {
        model: thumb.tiles.length
        Rectangle {
            required property int index
            readonly property var at: thumb.place(thumb.tiles[index] || { x: 0, y: 0, w: 0, h: 0 })
            x: at.x
            y: at.y
            width: at.w
            height: at.h
            radius: Math.min(thumb.radius, width / 3, height / 3)
            color: Qt.alpha(thumb.ink, 0.16)
            border.color: Qt.alpha(thumb.ink, 0.12)
        }
    }
    // One highlight that slides from tile to tile.
    Rectangle {
        id: glow
        objectName: "litTile"
        readonly property bool on: thumb.lit.length > 0
        opacity: on ? 1 : 0
        radius: Math.min(thumb.radius, width / 3, height / 3)
        color: thumb.accent
        border.color: Qt.lighter(thumb.accent, 1.35)
        Behavior on opacity { NumberAnimation { duration: Motion.ms(140) } }
        // Where it was stays put while it fades, and it comes up in place rather than sliding in.
        property rect goal: Qt.rect(0, 0, 0, 0)
        property bool slides: false
        function follow() {
            if (!on)
                return
            slides = opacity > 0.05
            goal = thumb.litRect
        }
        Connections {
            target: thumb
            function onLitRectChanged() { glow.follow() }
        }
        Component.onCompleted: follow()
        x: goal.x
        y: goal.y
        width: goal.width
        height: goal.height
        Behavior on x { enabled: glow.slides; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Behavior on y { enabled: glow.slides; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Behavior on width { enabled: glow.slides; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Behavior on height { enabled: glow.slides; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
    }
}
