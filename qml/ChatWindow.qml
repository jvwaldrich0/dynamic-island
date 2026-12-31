import QtQuick
import "chat.js" as C

// Where the ChatCard floats. The window covers the whole screen, see-through and letting clicks by,
// so the card can come out of the island, move and go back into it as smoothly as anything inside
// one. It's only there while there's a card.
Window {
    id: win
    required property var talk
    property alias theme: card.theme
    property alias claudeIcon: card.claudeIcon
    property alias fillOpacity: card.fillOpacity
    property color accent: "#0a84ff"
    property color accentInk: "#ffffff"
    property real zoom: 1
    // The island as it is now, on this screen and before the zoom, and how round it is.
    property rect islandRect: Qt.rect(0, 0, 180, 32)
    property real islandRadius: 12
    // The card's own corners.
    property real corner: 24
    signal copyRequested(string text)
    signal linkRequested(string url)
    // For InputRegion: what takes clicks, before the zoom, and whether the keyboard is wanted.
    signal shapeChanged(var shape, bool clicks)
    signal keyboardWanted(bool on, bool atOnce)

    color: "transparent"
    flags: Qt.FramelessWindowHint
    title: "Island answers"
    x: screen ? screen.virtualX : 0
    y: screen ? screen.virtualY : 0
    width: screen ? screen.width : 1600
    height: screen ? screen.height : 900
    visible: false

    readonly property size room: Qt.size(width / zoom, height / zoom)
    readonly property bool open: talk.shown === "open"
    // 0 is where it comes from or goes to, 1 is its own place.
    property real t: 0
    property rect from: islandRect
    property real fromRadius: islandRadius
    // Out of the notch its top corners start square.
    property bool fromEdge: false
    property bool coming: false
    property point spot: Qt.point(0, 0)
    property bool placed: false
    readonly property real cardWidth: Math.min(600, room.width - 32)
    // Follows the answer as it grows.
    property real cardHeight: card.fitHeight
    Behavior on cardHeight { enabled: win.t > 0.5; NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutCubic } }
    readonly property rect home: Qt.rect(spot.x, spot.y, cardWidth, cardHeight)
    readonly property rect now: C.between(from, home, t)

    // The search box lets go of the island and becomes the card.
    function comeFrom(rect, radius, edge) {
        if (open)
            // Already out: only the keyboard has to come over.
            keyboard.restart()
        if (visible)
            return
        from = rect
        fromRadius = radius
        fromEdge = edge
        coming = true
    }
    onOpenChanged: {
        motion.stop()
        fading.stop()
        if (open) {
            if (!placed) {
                spot = Qt.point((room.width - cardWidth) / 2, islandRect.y + Math.max(32, Math.min(islandRect.height, 48)) + 16)
                placed = true
            }
            if (!visible) {
                if (!coming) {
                    from = islandRect
                    fromRadius = islandRadius
                }
                coming = false
                t = 0
                visible = true
            }
            card.opacity = 1
            card.scale = 1
            motion.to = 1
            motion.easing.type = Easing.OutBack
            motion.duration = Motion.ms(520)
            motion.start()
            // The search has to give the keyboard back to the window that had it first.
            keyboard.restart()
        } else {
            keyboard.stop()
            keyboardWanted(false, false)
            if (talk.shown === "small") {
                from = islandRect
                fromRadius = islandRadius
                fromEdge = false
                motion.to = 0
                motion.easing.type = Easing.InOutCubic
                motion.duration = Motion.ms(380)
                motion.start()
            } else {
                fading.start()
            }
        }
        report()
    }
    Timer {
        id: keyboard
        interval: 140
        onTriggered: win.takeKeyboard()
    }
    function takeKeyboard() {
        if (!open)
            return
        keyboardWanted(true, true)
        card.focusInput()
    }
    onActiveChanged: {
        if (!open)
            return
        if (active)
            // It has it now, and needn't hold on to it.
            keyboardWanted(true, false)
        else if (talk.pinned)
            keyboardWanted(false, false)
        else
            talk.minimise()
    }

    NumberAnimation {
        id: motion
        target: win
        property: "t"
        easing.overshoot: 0.9
        onFinished: {
            win.fromEdge = false
            if (!win.open)
                win.visible = false
        }
    }
    ParallelAnimation {
        id: fading
        NumberAnimation { target: card; property: "opacity"; to: 0; duration: Motion.ms(170); easing.type: Easing.OutQuad }
        NumberAnimation { target: card; property: "scale"; to: 0.92; duration: Motion.ms(170); easing.type: Easing.InQuad }
        onFinished: {
            win.visible = false
            win.placed = false
            win.t = 0
        }
    }

    onNowChanged: Qt.callLater(report)
    onZoomChanged: Qt.callLater(report)
    function report() {
        shapeChanged({ rect: now, radius: card.radius, topRadius: card.topRadius, ear: 0 }, open)
    }

    Item {
        width: win.room.width
        height: win.room.height
        scale: win.zoom
        transformOrigin: Item.TopLeft
        ChatCard {
            id: card
            objectName: "chatCard"
            focus: true
            accent: win.accent
            accentInk: win.accentInk
            talk: win.talk
            x: win.now.x
            y: win.now.y
            width: win.now.width
            height: win.now.height
            fullWidth: win.cardWidth
            mostHeight: Math.max(220, Math.min(win.room.height * 0.66, win.room.height - win.spot.y - 16))
            radius: win.fromRadius + (win.corner - win.fromRadius) * Math.min(1, win.t)
            topRadius: win.fromEdge ? win.corner * Math.max(0, Math.min(1, win.t * 1.6)) : radius
            // The words come once there's room for them, and are gone before it folds.
            contentOpacity: Math.max(0, Math.min(1, (win.t - 0.35) / 0.4))
            onCopyRequested: text => win.copyRequested(text)
            onLinkRequested: url => win.linkRequested(url)
            onDragged: (dx, dy) => win.spot = C.kept(win.spot.x + dx, win.spot.y + dy, win.cardWidth, win.room, 220)
            onPressed: if (!win.active) win.takeKeyboard()
        }
    }
}
