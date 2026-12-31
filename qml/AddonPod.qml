import QtQuick
import "addons.js" as A
import "logic.js" as L

// A block beside the island, with one addon or a side's worth of them. It has the island's look, and
// opens downwards while the pointer is on an addon that has more to show.
Item {
    id: pod
    required property var bar
    property var ids: []
    // The addons stay at this end while the block widens, so they don't move from under the pointer.
    property bool alignRight: false
    property bool folded: false
    // How much wider it may get when it opens out.
    property real spare: 0

    readonly property var chips: {
        const out = []
        for (let i = 0; i < repeater.count; ++i)
            if (repeater.itemAt(i))
                out.push(repeater.itemAt(i))
        return out
    }
    readonly property bool empty: !chips.some(c => !c.empty)
    readonly property int padding: 12
    readonly property int detailWidth: 260
    readonly property real restingWidth: empty ? 0 : Math.ceil(row.implicitWidth) + 2 * padding
    // The addon opened out, or null.
    property var opened: null
    readonly property bool expanded: opened !== null && opened.hasDetail && !folded

    readonly property real cornerRadius: bar.square ? Math.min(height / 2, L.RECT_RADIUS) : pill ? Math.min(height / 2, width / 2, expanded ? 20 : bar.blockHeight / 2) : Math.min(height / 2, expanded ? 20 : bar.cornerRadius)
    // Part of the top bar it has no outline of its own, except for what opens out below the bar.
    readonly property bool pill: bar.pill && !bar.joinedUp
    readonly property real inBar: bar.joinedUp ? Math.min(height, bar.stripBottom - (bar.lightLook && height > bar.stripBottom + 1 ? 1 : 0)) : 0
    readonly property var shape: ({ rect: Qt.rect(x, y + inBar, width, height - inBar), radius: outline.r, topRadius: outline.topR, ear: outline.ear })

    visible: !empty && height > 0.5
    width: expanded ? Math.max(restingWidth, Math.min(detailWidth + 32, restingWidth + spare)) : restingWidth
    height: folded || empty ? 0 : bar.blockHeight + (expanded ? detail.implicitHeight + 20 : 0)
    // Opens out with the island's spring; the rest, like a longer number, settles quietly.
    component Move: NumberAnimation {
        duration: Motion.ms(pod.expanded ? 420 : 260)
        easing.type: pod.expanded ? Easing.OutBack : pod.folded ? Easing.InCubic : Easing.OutCubic
        easing.overshoot: 1.2
    }
    Behavior on width { Move {} }
    Behavior on height { Move {} }
    // Where the closed block is, for its popup.
    function place(item) {
        const at = mapToItem(item, 0, 0)
        return { x: at.x, y: at.y, w: width, h: Math.min(height, bar.blockHeight) }
    }

    NotchShape {
        id: outline
        objectName: "podShape"
        y: pod.inBar
        width: parent.width
        height: parent.height - y
        visible: height > 0
        hanging: y > 0
        r: Math.min(pod.cornerRadius, hanging ? height * 0.6 : height)
        ear: pod.pill || pod.bar.square ? 0 : Math.min(pod.bar.earSize * (pod.bar.joinedUp ? 1 : 1 - pod.bar.merge), hanging ? height * 0.4 : height - r)
        topR: pod.pill ? r : 0
        fill: Qt.rgba(palette.window.r, palette.window.g, palette.window.b, pod.bar.fillOpacity)
        edged: pod.bar.lightLook
        edge: Qt.rgba(0, 0, 0, 0.14)
    }

    HoverHandler {
        id: hover
        onHoveredChanged: hovered ? opening.restart() : closing.restart()
    }
    Timer {
        id: opening
        interval: 180
        onTriggered: pod.opened = pod.pointed()
    }
    Timer {
        id: closing
        interval: 250
        onTriggered: if (!hover.hovered) pod.opened = null
    }
    // Moving along a joined block switches to the addon now under the pointer.
    Connections {
        target: hover
        function onPointChanged() {
            if (hover.hovered && !opening.running && hover.point.position.y < pod.bar.blockHeight)
                pod.opened = pod.pointed()
        }
    }
    function pointed() {
        const x = hover.point.position.x - row.x
        return chips.find(c => !c.empty && c.hasDetail && x >= c.x - 8 && x <= c.x + c.width + 8) || null
    }

    Item {
        anchors.fill: parent
        clip: true
        Row {
            id: row
            objectName: "addonRow"
            x: pod.alignRight ? parent.width - width - pod.padding : pod.padding
            height: pod.bar.blockHeight
            Behavior on height { NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutCubic } }
            spacing: 18
            // Gone before the block has folded: Qt's software renderer can leave the last bit drawn.
            opacity: pod.folded ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms(110) } }
            Repeater {
                id: repeater
                // As text, so only a change of addons rebuilds them, not one of their options.
                readonly property string wanted: pod.ids.join(" ")
                model: wanted ? wanted.split(" ") : []
                delegate: AddonChip {
                    required property string modelData
                    required property int index
                    // Clicks count up to the block's edge, and halfway to the next addon.
                    reachLeft: index === 0 ? pod.padding : row.spacing / 2
                    reachRight: index === repeater.count - 1 ? pod.padding : row.spacing / 2
                    addon: pod.bar.addonFor(modelData)
                    bar: pod.bar
                    block: pod
                    height: row.height
                    width: implicitWidth
                }
            }
        }
        UsageDetail {
            id: detail
            objectName: "usageDetail"
            x: 16
            // The width it will have, not the one it's growing through, so its text doesn't move.
            width: Math.max(pod.restingWidth, Math.min(pod.detailWidth + 32, pod.restingWidth + pod.spare)) - 32
            y: pod.bar.blockHeight + 4
            accounts: pod.opened ? pod.opened.accounts : []
            remaining: pod.opened ? pod.opened.options.remaining === true : false
            now: pod.bar.now.getTime()
            opacity: pod.expanded ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms(180) } }
        }
    }
}
