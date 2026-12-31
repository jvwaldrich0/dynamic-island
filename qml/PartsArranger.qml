import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "sidebar.js" as S

// The parts of a sidebar as cards, top to bottom as they are in it: drag one to another place, or move it
// with the arrow keys, and turn it on or off with its switch. The options of one open below it.
Item {
    id: board
    // S.parse's list, and changed with the next one.
    property var list: []
    signal changed(var list)
    // The part whose options show, "" for none, and which ones have any.
    property string current: ""
    property var optionsFor: id => null

    // The one being dragged, and where it would land.
    property string held: ""
    property int target: -1
    readonly property var preview: held && target >= 0 ? S.moved(list, held, target) : list
    readonly property var layout: S.arrange(preview, held ? "" : current, options.height)
    implicitHeight: layout.height + (current === (list.length ? list[list.length - 1].id : "") && !held ? options.height : 0)

    // The first place isn't something to glide from.
    property bool settled: false
    Timer { interval: 50; running: board.width > 0; onTriggered: board.settled = true }

    function put(id, index) {
        const next = S.moved(list, id, index)
        if (next.map(p => p.id).join() !== list.map(p => p.id).join())
            changed(next)
    }
    function turn(id, on) {
        // One that does nothing until it's set up shows what it needs.
        if (on && S.entry(id).setUp)
            current = id
        changed(list.map(p => p.id === id ? Object.assign({}, p, { on: on }) : p))
    }
    function toggleOptions(id) { current = current === id || !optionsFor(id) ? "" : id }

    Loader {
        id: options
        objectName: "partOptions"
        x: 34
        y: (board.layout.tops[board.current] || 0) + S.CARD.pitch
        width: board.width - x
        height: item ? item.implicitHeight + 12 : 0
        active: board.current !== ""
        visible: board.held === ""
        sourceComponent: active ? board.optionsFor(board.current) : null
    }

    Repeater {
        // The same card for a part all along, wherever it goes: as text, so a change of the list isn't one here.
        readonly property string here: S.PARTS.map(p => p.id).filter(id => board.list.some(p => p.id === id)).join(" ")
        model: here ? here.split(" ") : []
        delegate: Rectangle {
            id: card
            required property string modelData
            readonly property string partId: modelData
            readonly property var part: board.list.find(p => p.id === partId) || { on: false }
            readonly property int index: board.list.findIndex(p => p.id === partId)
            readonly property bool dragged: board.held === partId
            property real pointerY: 0
            objectName: "partCard-" + partId
            y: dragged ? pointerY - area.gripY : board.layout.tops[partId] || 0
            z: dragged ? 2 : 1
            width: board.width
            height: S.CARD.h
            Behavior on y { enabled: board.settled && !card.dragged; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
            radius: 8
            color: area.containsMouse || dragged ? Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(Kirigami.Theme.highlightColor, 0.18)) : Kirigami.Theme.backgroundColor
            border.width: activeFocus ? 2 : 1
            border.color: dragged || activeFocus ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.2)

            activeFocusOnTab: true
            Accessible.role: Accessible.ListItem
            Accessible.name: S.entry(partId).name + ", " + (index + 1) + " of " + board.list.length + (part.on ? "" : ", off")
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Up)
                    board.put(partId, Math.max(0, index - 1))
                else if (event.key === Qt.Key_Down)
                    board.put(partId, index + 1)
                else if (event.key === Qt.Key_Space)
                    board.turn(partId, !part.on)
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    board.toggleOptions(partId)
                else
                    return
                event.accepted = true
            }

            MouseArea {
                id: area
                objectName: "partDrag-" + card.partId
                anchors.fill: parent
                hoverEnabled: true
                // The page would take the drag for scrolling.
                preventStealing: true
                cursorShape: card.dragged ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property real gripY: 0
                onPressed: mouse => {
                    gripY = mouse.y
                    card.forceActiveFocus(Qt.MouseFocusReason)
                }
                onPositionChanged: mouse => {
                    if (!pressed || (!card.dragged && Math.abs(mouse.y - gripY) < 6))
                        return
                    card.pointerY = mapToItem(board, mouse.x, mouse.y).y
                    board.held = card.partId
                    board.target = S.dropAt(board.list, card.pointerY - gripY + card.height / 2)
                }
                onReleased: {
                    const to = board.target
                    const was = card.dragged
                    board.held = ""
                    board.target = -1
                    if (was)
                        board.put(card.partId, to)
                }
                onCanceled: {
                    board.held = ""
                    board.target = -1
                }
            }
            Kirigami.Icon {
                id: grip
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                source: "handle-sort"
                opacity: 0.5
            }
            Kirigami.Icon {
                id: icon
                anchors.left: grip.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                source: S.entry(card.partId).icon
                color: Kirigami.Theme.textColor
                isMask: true
                opacity: card.part.on ? 1 : 0.6
            }
            QQC.Label {
                anchors.left: icon.right
                anchors.leftMargin: 8
                anchors.right: more.left
                anchors.verticalCenter: parent.verticalCenter
                text: S.entry(card.partId).name
                elide: Text.ElideRight
                opacity: card.part.on ? 1 : 0.7
            }
            QQC.ToolButton {
                id: more
                objectName: "partMore-" + card.partId
                anchors.right: toggle.left
                anchors.verticalCenter: parent.verticalCenter
                visible: board.optionsFor(card.partId) !== null
                icon.name: "configure"
                display: QQC.AbstractButton.IconOnly
                text: "Options"
                checked: board.current === card.partId
                onClicked: board.toggleOptions(card.partId)
                QQC.ToolTip.text: text
                QQC.ToolTip.visible: hovered
            }
            QQC.Switch {
                id: toggle
                objectName: "partOn-" + card.partId
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                Accessible.name: S.entry(card.partId).name
                checked: card.part.on
                onToggled: board.turn(card.partId, checked)
            }
        }
    }
}
