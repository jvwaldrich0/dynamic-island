import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "addons.js" as A

// The addons as cards to drag: a column for each side of the island, top to bottom as left to right
// on the screen, and the ones not in use below. The others make room while one is dragged.
Item {
    id: board
    // A.parse's list, and changed with the next one.
    property var list: []
    // All of a side in one block.
    property bool allJoined: false
    // The addon whose options show, "" for none.
    property string current: ""
    signal changed(var list)
    // Shown between the columns and the ones not in use, except while a card is dragged past it.
    default property alias options: middle.data
    property real room: 0

    // The one being dragged, and where it would land.
    property string held: ""
    property var target: null
    readonly property var preview: held && target ? A.place(list, held, target.side, target.index) : list
    readonly property var layout: A.arrange(preview, width, held ? 0 : room)
    implicitHeight: layout.height

    // The first width isn't something to glide from.
    property bool settled: false
    Timer { interval: 50; running: board.width > 0; onTriggered: board.settled = true }

    function put(id, side, index) {
        const next = A.place(list, id, side, index)
        if (next !== list)
            changed(next)
    }
    function use(id) {
        current = id
        if (!A.isOn(list, id))
            changed(A.change(list, id, { on: true }))
    }
    function drop() {
        const id = held, to = target
        held = ""
        target = null
        if (!id || !to)
            return
        if (to.side)
            current = id
        put(id, to.side, to.index)
    }
    // The page scrolls along while a card is held near its top or bottom.
    readonly property Item flick: {
        let up = parent
        while (up && up.contentY === undefined)
            up = up.parent
        return up
    }

    Item {
        id: middle
        x: -4
        y: board.layout.middle + 12
        width: board.width + 8
        height: board.room
        visible: board.held === "" && board.room > 0
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(180) } }
    }
    // Brings the options into view once they have their height.
    function reveal() {
        if (!flick || room <= 0)
            return
        const top = middle.mapToItem(flick.contentItem, 0, 0).y
        const end = top + Math.min(room, flick.height - 60) + 12
        const to = Math.max(0, Math.min(flick.contentHeight - flick.height, top - 60 < flick.contentY ? top - 60 : Math.max(flick.contentY, end - flick.height)))
        scroll.to = to
        if (to !== flick.contentY)
            scroll.restart()
    }
    NumberAnimation { id: scroll; target: board.flick; property: "contentY"; duration: Motion.ms(220); easing.type: Easing.OutCubic }
    Timer { id: look; interval: 60; onTriggered: board.reveal() }
    onCurrentChanged: if (current) look.restart()

    component Zone: Rectangle {
        property string title
        property string hint
        property bool lit
        property bool bare
        radius: 10
        color: lit ? Qt.alpha(Kirigami.Theme.highlightColor, 0.12) : Qt.alpha(Kirigami.Theme.textColor, 0.03)
        border.color: lit ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.1)
        Behavior on height { enabled: board.settled; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Text {
            y: 7
            anchors.horizontalCenter: parent.horizontalCenter
            text: parent.title
            color: Kirigami.Theme.textColor
            opacity: 0.7
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: A.CARD.head + (A.CARD.h - height) / 2
            visible: parent.bare
            text: parent.hint
            color: Kirigami.Theme.textColor
            opacity: 0.5
            font.pixelSize: 12
        }
    }
    Repeater {
        model: ["left", "right"]
        delegate: Zone {
            required property string modelData
            objectName: "zone-" + modelData
            x: modelData === "left" ? -4 : board.layout.column + A.CARD.gap - 4
            width: board.layout.column + 8
            height: board.layout.middle
            title: modelData === "left" ? "Left of the island" : "Right of the island"
            hint: "Drag one here"
            lit: board.target !== null && board.target.side === modelData
            bare: A.used(board.preview, modelData).length === 0
        }
    }
    Zone {
        objectName: "zone-off"
        x: -4
        y: board.layout.below
        width: board.width + 8
        height: board.layout.height - board.layout.below
        title: "Not in use"
        hint: "All of them are in use"
        lit: board.target !== null && board.target.side === ""
        bare: board.preview.every(a => a.on)
        Behavior on y { enabled: board.settled; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
    }

    Repeater {
        // The same card for an addon all along, wherever it goes.
        model: A.CATALOG.map(c => c.id)
        delegate: Item {
            id: card
            required property string modelData
            readonly property string addonId: modelData
            readonly property var addon: board.preview.find(a => a.id === addonId) || { on: false, side: "left", joined: false }
            readonly property var spot: board.layout.cards[addonId] || { x: 0, y: 0, w: 0 }
            readonly property bool dragged: board.held === addonId
            readonly property var row: addon.on ? A.used(board.preview, addon.side).map(a => a.id) : []
            readonly property int index: row.indexOf(addonId)
            objectName: "addonCard-" + addonId
            // Where the pointer holds it, on the board.
            property point grip: Qt.point(0, 0)
            property point pointer: Qt.point(0, 0)
            x: dragged ? pointer.x - grip.x : spot.x
            y: dragged ? pointer.y - grip.y : spot.y
            z: dragged ? 3 : glide.running ? 2 : 1
            width: spot.w
            height: A.CARD.h
            Behavior on x { enabled: board.settled && !card.dragged; NumberAnimation { id: glide; duration: Motion.ms(180); easing.type: Easing.OutCubic } }
            Behavior on y { enabled: board.settled && !card.dragged; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }

            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: A.name(addonId) + (addon.on ? addon.side === "left" ? ", left of the island" : ", right of the island" : ", not in use")
            Accessible.onPressAction: board.use(addonId)
            // The same without a mouse.
            Keys.onPressed: event => {
                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
                    board.use(addonId)
                else if (!addon.on)
                    return
                else if (event.key === Qt.Key_Up)
                    board.put(addonId, addon.side, Math.max(0, index - 1))
                else if (event.key === Qt.Key_Down)
                    board.put(addonId, addon.side, Math.min(row.length - 1, index + 1))
                else if ((event.key === Qt.Key_Left && addon.side === "right") || (event.key === Qt.Key_Right && addon.side === "left"))
                    board.put(addonId, addon.side === "left" ? "right" : "left", index)
                else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace)
                    board.put(addonId, "", 0)
                else
                    return
                event.accepted = true
            }

            // In one block with the one above.
            Rectangle {
                objectName: "addonLink-" + card.addonId
                visible: card.index > 0 && !card.dragged && (board.allJoined || card.addon.joined)
                x: 14
                y: -(A.CARD.pitch - A.CARD.h) - 2
                z: 1
                width: 4
                height: A.CARD.pitch - A.CARD.h + 4
                radius: 2
                color: Kirigami.Theme.highlightColor
            }
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: hover.hovered || card.dragged ? Qt.tint(Kirigami.Theme.backgroundColor, Qt.alpha(Kirigami.Theme.highlightColor, 0.18)) : Kirigami.Theme.backgroundColor
                border.width: card.activeFocus || (card.addon.on && board.current === card.addonId) ? 2 : 1
                border.color: card.dragged || border.width > 1 ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.2)
                scale: card.dragged ? 1.04 : 1
                opacity: card.dragged ? 0.92 : 1
                Behavior on scale { NumberAnimation { duration: Motion.ms(120) } }
                HoverHandler { id: hover }
                QQC.ToolTip.text: A.name(card.addonId)
                QQC.ToolTip.visible: hover.hovered && label.truncated && !card.dragged
                QQC.ToolTip.delay: 500
                Kirigami.Icon {
                    id: icon
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: A.cardIcon(card.addonId)
                    color: Kirigami.Theme.textColor
                    isMask: true
                    opacity: card.addon.on ? 1 : 0.6
                }
                Text {
                    anchors.left: icon.right
                    anchors.leftMargin: 8
                    anchors.right: button.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    id: label
                    text: A.name(card.addonId)
                    elide: Text.ElideRight
                    color: Kirigami.Theme.textColor
                    opacity: card.addon.on ? 1 : 0.75
                    font.pixelSize: 13
                }
                Kirigami.Icon {
                    id: button
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: card.addon.on ? "window-close-symbolic" : "list-add-symbolic"
                    color: Kirigami.Theme.textColor
                    isMask: true
                    opacity: hover.hovered ? 0.9 : 0.35
                }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                // The page would take the drag for scrolling.
                preventStealing: true
                cursorShape: card.dragged ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point from
                function follow(x, y) {
                    card.pointer = mapToItem(board, x, y)
                    const top = card.pointer.y - card.grip.y
                    const left = card.pointer.x - card.grip.x
                    const to = A.dropAt(board.list, card.addonId, board.layout, left + card.width / 2, top + card.height / 2)
                    if (!board.target || to.side !== board.target.side || to.index !== board.target.index)
                        board.target = to
                }
                onPressed: mouse => {
                    from = Qt.point(mouse.x, mouse.y)
                    card.forceActiveFocus(Qt.MouseFocusReason)
                }
                onPositionChanged: mouse => {
                    if (!card.dragged) {
                        if (Math.hypot(mouse.x - from.x, mouse.y - from.y) < 6)
                            return
                        card.grip = from
                        card.pointer = mapToItem(board, mouse.x, mouse.y)
                        board.held = card.addonId
                    }
                    follow(mouse.x, mouse.y)
                }
                onReleased: mouse => {
                    if (card.dragged)
                        board.drop()
                    else if (containsMouse && card.addon.on && mouse.x > card.width - 30)
                        board.put(card.addonId, "", 0)
                    else if (containsMouse && card.addon.on && board.current === card.addonId)
                        board.current = ""
                    else if (containsMouse)
                        board.use(card.addonId)
                }
                onCanceled: {
                    board.target = null
                    board.held = ""
                }
                Timer {
                    interval: 16
                    repeat: true
                    running: card.dragged && board.flick !== null
                    onTriggered: {
                        const f = board.flick
                        const y = board.mapToItem(f, card.pointer).y
                        const by = y < 40 ? -8 : y > f.height - 40 ? 8 : 0
                        const to = Math.max(0, Math.min(f.contentHeight - f.height, f.contentY + by))
                        if (!by || to === f.contentY)
                            return
                        const moved = to - f.contentY
                        f.contentY = to
                        const at = board.mapToItem(area, Qt.point(card.pointer.x, card.pointer.y + moved))
                        area.follow(at.x, at.y)
                    }
                }
            }
        }
    }
}
