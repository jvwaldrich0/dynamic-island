import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// Icons as cards in two groups, the pinned ones and the others: a click moves one to the other group,
// and dragging puts it anywhere. The rest make room meanwhile.
Item {
    id: picker
    // [{ key, label, icon }], and the keys of the pinned ones, in their order.
    property var items: []
    property var pinned: []
    // Whether the pinned ones can be put in any order; otherwise they keep the items' own.
    property bool ordered: true
    property string title
    signal picked(var pinned)

    readonly property int cardH: 52
    readonly property int head: 22
    readonly property int columns: Math.max(1, Math.floor(width / 88))
    readonly property real cardW: width / columns

    // The one being dragged, and where it would land: { pinned, index }.
    property string held: ""
    property var target: null
    readonly property var shown: arranged(held && target ? L.repin(keys(), held, target.pinned ? target.index : -1) : keys())
    readonly property var others: items.map(i => i.key).filter(k => !shown.includes(k))
    readonly property int pinnedRows: Math.max(1, Math.ceil(shown.length / columns))
    readonly property int otherRows: Math.max(1, Math.ceil(others.length / columns))
    readonly property real othersTop: headTop + head + pinnedRows * cardH + 6
    readonly property real headTop: titleText.visible ? 24 : 0
    implicitHeight: othersTop + head + otherRows * cardH

    function keys() { return pinned.filter(k => items.some(i => i.key === k)) }
    function arranged(list) { return ordered ? list : items.map(i => i.key).filter(k => list.includes(k)) }
    function put(key, index) {
        const next = arranged(L.repin(keys(), key, index))
        if (next.join() !== keys().join())
            picked(next)
    }
    // Where a card goes: { x, y }.
    function place(key) {
        const up = shown.indexOf(key)
        const at = up >= 0 ? up : others.indexOf(key)
        return { x: (at % columns) * cardW, y: (up >= 0 ? headTop : othersTop) + head + Math.floor(at / columns) * cardH }
    }
    // What's under a point.
    function targetAt(x, y) {
        const up = y < othersTop + head / 2
        const row = Math.max(0, Math.floor((y - headTop - head) / cardH))
        const column = Math.max(0, Math.min(columns - 1, Math.floor(x / cardW)))
        const count = keys().filter(k => k !== held).length
        return { pinned: up, index: up ? Math.min(count, row * columns + column) : -1 }
    }
    // The first width isn't something to glide from.
    property bool settled: false
    Timer { interval: 50; running: picker.width > 0; onTriggered: picker.settled = true }

    component Head: Text {
        color: palette.placeholderText
        font.pixelSize: 11
        font.weight: Font.DemiBold
    }
    Text {
        id: titleText
        visible: text !== ""
        text: picker.title
        color: palette.windowText
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }
    Head { y: picker.headTop; text: "Pinned" }
    Head { y: picker.othersTop; text: "In the ⋯ menu" }
    Head {
        visible: picker.shown.length === 0
        y: picker.headTop + picker.head + 18
        text: "None"
        opacity: 0.7
    }
    Head {
        visible: picker.others.length === 0
        y: picker.othersTop + picker.head + 18
        text: "None"
        opacity: 0.7
    }

    Repeater {
        // By key, so a card stays the same one while it moves.
        model: picker.items
        delegate: Item {
            id: card
            required property var modelData
            readonly property string key: modelData.key
            readonly property bool up: picker.shown.includes(key)
            readonly property bool dragged: picker.held === key
            readonly property var spot: picker.place(key)
            objectName: "pick-" + key
            width: picker.cardW
            height: picker.cardH
            x: dragged ? area.heldX : spot.x
            y: dragged ? area.heldY : spot.y
            z: dragged ? 2 : 0
            Behavior on x { enabled: picker.settled && !card.dragged; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
            Behavior on y { enabled: picker.settled && !card.dragged; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 12
                color: card.dragged || area.containsMouse ? palette.button : card.up ? palette.alternateBase : "transparent"
                border.width: card.up ? 0 : 1
                border.color: palette.button
                scale: card.dragged ? 1.05 : 1
                Behavior on color { ColorAnimation { duration: Motion.ms(150) } }
                Behavior on scale { NumberAnimation { duration: Motion.ms(120) } }
                opacity: card.up || area.containsMouse || card.dragged ? 1 : 0.75
                Kirigami.Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 8
                    width: 16
                    height: 16
                    source: card.modelData.icon
                    color: palette.windowText
                    isMask: true
                }
                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    x: 4
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: card.modelData.label
                    color: palette.windowText
                    font.pixelSize: 11
                }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                property point from
                property real heldX: 0
                property real heldY: 0
                onPressed: mouse => from = Qt.point(mouse.x, mouse.y)
                onPositionChanged: mouse => {
                    if (!pressed || (!card.dragged && Math.hypot(mouse.x - from.x, mouse.y - from.y) < 8))
                        return
                    const p = mapToItem(picker, mouse.x, mouse.y)
                    heldX = p.x - from.x
                    heldY = p.y - from.y
                    picker.held = card.key
                    picker.target = picker.targetAt(p.x, p.y)
                }
                onReleased: {
                    const to = picker.target
                    const was = card.dragged
                    picker.held = ""
                    picker.target = null
                    if (was)
                        picker.put(card.key, to.pinned ? to.index : -1)
                    else
                        picker.put(card.key, card.up ? -1 : picker.keys().length)
                }
                onCanceled: {
                    picker.held = ""
                    picker.target = null
                }
            }
        }
    }
}
