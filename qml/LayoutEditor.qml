import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "tiles.js" as T

// A layout drawn at the screen's shape and changed by hand: a click splits a tile where the line is,
// Ctrl or `across` turns the line, a right-click or the tile's × takes it out, and the edges between
// tiles drag. Used in the settings and over the whole screen.
Item {
    id: editor
    property var tiles: []
    // Split into rows instead of columns.
    property bool across: false
    property color accent: Kirigami.Theme.highlightColor
    property color ink: Kirigami.Theme.textColor
    property real gap: 6
    signal edited(var tiles)

    // What it was before each change, newest last.
    property var past: []
    readonly property bool canUndo: past.length > 0
    function change(next) {
        if (next === tiles)
            return false
        past = past.concat([tiles]).slice(-50)
        edited(next)
        return true
    }
    function undo() {
        if (!canUndo)
            return
        const last = past[past.length - 1]
        past = past.slice(0, -1)
        edited(last)
    }
    function forget() { past = [] }
    function takeOut(i) { if (!change(T.remove(tiles, i))) shake.restart() }

    property bool ctrlHeld: false
    readonly property bool vertical: across === ctrlHeld
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Control)
            ctrlHeld = true
        else if (event.matches(StandardKey.Undo)) {
            undo()
            event.accepted = true
        }
    }
    Keys.onReleased: event => { if (event.key === Qt.Key_Control) ctrlHeld = false }

    readonly property var lines: T.edges(tiles)
    // The pointer in fractions of the canvas, and what it's on: an edge first, else a tile.
    property point spot: Qt.point(-1, -1)
    property bool free: false
    // The edge being dragged, and the tiles from before it.
    property var pulled: null
    property var pulledFrom: []
    readonly property var line: pulled || (mouse.containsMouse ? lineAt(spot) : null)
    readonly property int tile: mouse.containsMouse && !line ? T.at(tiles, spot.x, spot.y) : -1
    readonly property real cut: tile >= 0 && !takeOutButton.hovered ? T.splitPoint(tiles[tile], vertical, vertical ? spot.x : spot.y, free) : -1
    function lineAt(p) {
        const near = l => Math.abs((l.vertical ? p.x - l.at : p.y - l.at) * (l.vertical ? width : height))
        const on = lines.filter(l => near(l) <= 7 && (l.vertical ? p.y >= l.from && p.y <= l.to : p.x >= l.from && p.x <= l.to))
        return on.sort((a, b) => near(a) - near(b))[0] || null
    }

    SequentialAnimation {
        id: shake
        NumberAnimation { target: nudge; property: "x"; to: 6; duration: Motion.ms(50) }
        NumberAnimation { target: nudge; property: "x"; to: -6; duration: Motion.ms(80) }
        NumberAnimation { target: nudge; property: "x"; to: 0; duration: Motion.ms(60) }
    }
    transform: Translate { id: nudge }

    Repeater {
        model: editor.tiles.length
        Rectangle {
            id: slot
            required property int index
            readonly property var tile: editor.tiles[index] || { x: 0, y: 0, w: 0, h: 0 }
            readonly property var at: T.pixels(tile, { x: 0, y: 0, w: editor.width, h: editor.height }, editor.gap, 0)
            readonly property bool current: editor.tile === index
            objectName: "editTile" + index
            x: at.x
            y: at.y
            width: at.w
            height: at.h
            radius: 8
            color: Qt.alpha(editor.accent, current ? 0.34 : 0.2)
            border.color: Qt.alpha(editor.accent, current ? 1 : 0.6)
            border.width: current ? 2 : 1
            Behavior on color { ColorAnimation { duration: Motion.ms(120) } }
            // Not while an edge is pulled: the tiles stay with the pointer.
            Behavior on x { enabled: !editor.pulled; NumberAnimation { duration: Motion.ms(200); easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !editor.pulled; NumberAnimation { duration: Motion.ms(200); easing.type: Easing.OutCubic } }
            Behavior on width { enabled: !editor.pulled; NumberAnimation { duration: Motion.ms(200); easing.type: Easing.OutCubic } }
            Behavior on height { enabled: !editor.pulled; NumberAnimation { duration: Motion.ms(200); easing.type: Easing.OutCubic } }
            Column {
                anchors.centerIn: parent
                visible: slot.width > 46 && slot.height > 34
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: slot.index + 1
                    color: editor.ink
                    font.pixelSize: Math.min(28, slot.height / 4)
                    font.weight: Font.DemiBold
                }
                Text {
                    objectName: "tileSize"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Math.round(slot.tile.w * 100) + " × " + Math.round(slot.tile.h * 100) + "%"
                    color: editor.ink
                    opacity: 0.7
                    font.pixelSize: 11
                }
            }
        }
    }

    // Where a click would split.
    Rectangle {
        objectName: "splitLine"
        readonly property var t: editor.tile >= 0 ? editor.tiles[editor.tile] : null
        visible: t !== null && editor.cut >= 0
        color: editor.ink
        opacity: 0.85
        radius: 1
        x: !t ? 0 : editor.vertical ? editor.cut * editor.width - 1 : t.x * editor.width + 10
        y: !t ? 0 : editor.vertical ? t.y * editor.height + 10 : editor.cut * editor.height - 1
        width: !t ? 0 : editor.vertical ? 2 : t.w * editor.width - 20
        height: !t ? 0 : editor.vertical ? t.h * editor.height - 20 : 2
    }
    // The edge that would move.
    Rectangle {
        objectName: "edgeLine"
        readonly property var e: editor.line
        visible: e !== null
        color: editor.accent
        radius: 2
        x: !e ? 0 : e.vertical ? e.at * editor.width - 2 : e.from * editor.width + 6
        y: !e ? 0 : e.vertical ? e.from * editor.height + 6 : e.at * editor.height - 2
        width: !e ? 0 : e.vertical ? 4 : (e.to - e.from) * editor.width - 12
        height: !e ? 0 : e.vertical ? (e.to - e.from) * editor.height - 12 : 4
    }

    MouseArea {
        id: mouse
        objectName: "editorMouse"
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // The page it's on would scroll instead of moving an edge.
        preventStealing: true
        cursorShape: editor.line ? (editor.line.vertical ? Qt.SplitHCursor : Qt.SplitVCursor) : Qt.CrossCursor
        function see(m) {
            editor.ctrlHeld = (m.modifiers & Qt.ControlModifier) !== 0
            editor.free = (m.modifiers & Qt.ShiftModifier) !== 0
            editor.spot = Qt.point(Math.max(0, Math.min(1, m.x / width)), Math.max(0, Math.min(1, m.y / height)))
        }
        onPressed: m => {
            see(m)
            editor.forceActiveFocus()
            if (m.button === Qt.LeftButton && editor.line) {
                editor.pulledFrom = editor.tiles
                editor.pulled = editor.line
            }
        }
        onPositionChanged: m => {
            see(m)
            if (!editor.pulled)
                return
            // From where it began, so its tiles never drift.
            const e = editor.pulled
            const next = T.dragEdge(editor.tiles, e, e.vertical ? editor.spot.x : editor.spot.y, editor.free)
            editor.edited(next)
            editor.pulled = T.edgeAgain(next, e)
        }
        onReleased: m => {
            see(m)
            if (editor.pulled) {
                editor.pulled = null
                if (JSON.stringify(editor.pulledFrom) !== JSON.stringify(editor.tiles))
                    editor.past = editor.past.concat([editor.pulledFrom]).slice(-50)
            } else if (containsMouse && editor.tile >= 0) {
                if (m.button === Qt.RightButton)
                    editor.takeOut(editor.tile)
                else if (editor.cut >= 0)
                    editor.change(T.split(editor.tiles, editor.tile, editor.vertical, editor.cut))
            }
        }
        onCanceled: editor.pulled = null
    }

    QQC.ToolButton {
        id: takeOutButton
        objectName: "takeOut"
        // The tile it belongs to, kept while the pointer is on the button itself.
        property int of: -1
        readonly property var t: of >= 0 ? editor.tiles[of] || null : null
        Connections {
            target: editor
            function onTileChanged() { if (editor.tile >= 0) takeOutButton.of = editor.tile }
            function onTilesChanged() { if (takeOutButton.of >= editor.tiles.length) takeOutButton.of = -1 }
        }
        visible: t !== null && editor.tiles.length > 1 && (editor.tile >= 0 || hovered) && t.w * editor.width > 60 && t.h * editor.height > 44
        x: t ? (t.x + t.w) * editor.width - width - 8 : 0
        y: t ? t.y * editor.height + 8 : 0
        width: 26
        height: 26
        icon.name: "edit-delete-remove"
        QQC.ToolTip.visible: hovered
        QQC.ToolTip.text: "Take this tile out"
        onClicked: editor.takeOut(of)
    }
}
