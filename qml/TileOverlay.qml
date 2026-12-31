import QtQuick
import "tiles.js" as T

// Drawn over the whole screen while a window is dragged: where it would go, and the tiles of the
// layout in use. Clicks go through it (InputRegion.setOverlay), and it's only there when needed.
Window {
    id: overlay
    required property var tiling
    property int speed: 320
    property color accent: "#0a84ff"

    // Kept while it hides, so the last picture fades where it was.
    property var on: null
    readonly property var qtScreen: on ? Qt.application.screens.find(s => s.name === on.name) || null : null
    readonly property bool wanted: tiling.target !== null || tiling.showingTiles
    onWantedChanged: if (wanted) on = tiling.screen
    Connections {
        target: overlay.tiling
        function onScreenChanged() { if (overlay.tiling.screen && overlay.wanted) overlay.on = overlay.tiling.screen }
        function onTargetChanged() { ghost.follow() }
        function onDropped() { ghost.land() }
    }

    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus
    title: "Island layouts"
    // The island's screen unless the pointer is on another.
    screen: qtScreen || Qt.application.screens[0]
    x: qtScreen ? qtScreen.virtualX : 0
    y: qtScreen ? qtScreen.virtualY : 0
    width: qtScreen ? qtScreen.width : tiling.screenSize.width
    height: qtScreen ? qtScreen.height : tiling.screenSize.height
    visible: wanted || ghost.opacity > 0.01 || board.opacity > 0.01

    Item {
        id: board
        objectName: "tileBoard"
        anchors.fill: parent
        opacity: overlay.tiling.showingTiles ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: overlay.speed > 0 ? 180 : 0 } }
        // The layout stays while it fades out.
        property var layout: null
        readonly property var now: overlay.tiling.showingTiles ? overlay.tiling.layouts[overlay.tiling.usedIndex] || null : null
        onNowChanged: if (now) layout = now
        Repeater {
            model: board.opacity > 0 && board.layout ? board.layout.tiles.length : 0
            Rectangle {
                id: slot
                required property int index
                property rect at: Qt.rect(0, 0, 0, 0)
                readonly property var tile: board.layout ? board.layout.tiles[index] || null : null
                function lay() { if (tile && overlay.tiling.screen) at = overlay.tiling.inWindow(overlay.tiling.place(tile, overlay.tiling.screen)) }
                onTileChanged: lay()
                // The window dragged on to another screen, with the same layout there.
                readonly property string screenName: overlay.on ? overlay.on.name : ""
                onScreenNameChanged: lay()
                Component.onCompleted: lay()
                x: at.x
                y: at.y
                width: at.width
                height: at.height
                objectName: "tileSlot" + index
                radius: 12
                color: Qt.alpha("#10131a", 0.32)
                border.color: Qt.alpha("white", 0.45)
                border.width: 1.5
                scale: 0.94
                NumberAnimation on scale { to: 1; duration: Math.max(1, overlay.speed); easing.type: Easing.OutBack }
            }
        }
        // Which one a shortcut switched to.
        Rectangle {
            visible: overlay.tiling.flashing
            anchors.centerIn: parent
            width: named.implicitWidth + 40
            height: named.implicitHeight + 20
            radius: height / 2
            color: Qt.alpha("black", 0.75)
            Text {
                id: named
                objectName: "layoutName"
                anchors.centerIn: parent
                text: board.layout ? board.layout.name : ""
                color: "white"
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }
        }
    }

    // Where the window would go. It grows out of the small tile in the island, glides from tile to
    // tile, and goes back into the island when the window is taken away.
    Rectangle {
        id: ghost
        objectName: "tileGhost"
        property bool shown: false
        property rect home: Qt.rect(0, 0, 0, 0)
        property bool glides: true
        property bool landing: false
        function put(r) {
            x = r.x
            y = r.y
            width = r.width
            height = r.height
        }
        function follow() {
            const to = overlay.tiling.target
            if (!to) {
                if (landing)
                    return
                shown = false
                if (home.width > 0)
                    put(home)
                return
            }
            land_.stop()
            landing = false
            const goal = overlay.tiling.inWindow(to)
            home = overlay.tiling.thumbRect
            if (!shown) {
                glides = false
                put(home.width > 0 ? home : Qt.rect(goal.x + goal.width * 0.04, goal.y + goal.height * 0.04, goal.width * 0.92, goal.height * 0.92))
                glides = true
            }
            shown = true
            put(goal)
        }
        // The window takes its place under it.
        function land() {
            landing = true
            put(overlay.tiling.inWindow(overlay.tiling.target))
            land_.restart()
        }
        SequentialAnimation {
            id: land_
            NumberAnimation { target: flash; property: "opacity"; to: overlay.speed > 0 ? 0.35 : 0; duration: overlay.speed * 0.25 }
            ParallelAnimation {
                NumberAnimation { target: flash; property: "opacity"; to: 0; duration: overlay.speed * 0.8 }
                ScriptAction { script: ghost.shown = false }
            }
            ScriptAction { script: ghost.landing = false }
        }
        opacity: shown ? 1 : 0
        radius: 12
        color: Qt.alpha(overlay.accent, 0.3)
        border.color: Qt.alpha(Qt.lighter(overlay.accent, 1.25), 0.95)
        border.width: 2
        Behavior on opacity { NumberAnimation { duration: overlay.speed * 0.7; easing.type: Easing.OutQuad } }
        Behavior on x { enabled: ghost.glides; NumberAnimation { duration: overlay.speed; easing.type: Easing.OutQuint } }
        Behavior on y { enabled: ghost.glides; NumberAnimation { duration: overlay.speed; easing.type: Easing.OutQuint } }
        Behavior on width { enabled: ghost.glides; NumberAnimation { duration: overlay.speed; easing.type: Easing.OutQuint } }
        Behavior on height { enabled: ghost.glides; NumberAnimation { duration: overlay.speed; easing.type: Easing.OutQuint } }
        Rectangle {
            id: flash
            anchors.fill: parent
            radius: parent.radius
            color: "white"
            opacity: 0
        }
    }
}
