import QtQuick
import Island
import "logic.js" as L
import "sidebar.js" as S

// The window of a sidebar: there from the moment it opens until it has folded away.
Window {
    id: win
    property alias side: panel.side
    property alias island: panel.island
    property alias look: panel.look
    property alias assistant: panel.assistant
    property alias parts: panel.parts
    property alias cardWidth: panel.cardWidth
    property alias pinned: panel.pinned
    property alias now: panel.now
    property bool open: true
    property real zoom: 1
    // How far down the island's strip reaches (InputRegion.placeAtSide).
    property int from: 0
    // Over the full-screen app it was opened in front of.
    property bool inFront: false
    readonly property bool hovered: panel.hovered
    signal closeRequested()
    signal closed()
    signal pinRequested()
    signal settingsRequested()
    signal tabRequested(string tab)
    // The keyboard goes back to the window that had it.
    signal keyboardLeft()

    title: "Island sidebar"
    color: "transparent"
    flags: Qt.FramelessWindowHint
    // Made by the island's window, but not one of its dialogs.
    transientParent: null
    // On its screen from the start; where on it is InputRegion.placeAtSide's.
    x: screen ? screen.virtualX : 0
    y: screen ? screen.virtualY : 0
    width: Math.ceil((panel.cardWidth + S.edgeGap(panel.look) + S.SWING) * zoom)
    height: 400
    visible: false
    onFromChanged: if (visible) InputRegion.placeAtSide(win, side, from)
    onInFrontChanged: InputRegion.setLayer(win, inFront)
    Component.onCompleted: {
        InputRegion.placeAtSide(win, side, from)
        InputRegion.setLayer(win, inFront)
        // Nothing to click before there's something to see.
        InputRegion.set(win, [])
        visible = true
    }

    // It comes out once it's on the screen, or the first steps would be missed.
    property bool drawn: false
    onFrameSwapped: if (!drawn) {
        drawn = true
        if (asked) {
            takeKeyboard()
            panel.begin()
        }
    }

    // Wanted before there was a window to give it to.
    property bool asked: false
    property bool hasKeyboard: false
    function takeKeyboard() {
        asked = true
        if (!drawn)
            return
        hasKeyboard = true
        InputRegion.setKeyboard(win, true, true)
    }
    function leaveKeyboard() {
        asked = false
        if (!hasKeyboard)
            return
        hasKeyboard = false
        keyboardLeft()
        InputRegion.setKeyboard(win, false)
    }
    onOpenChanged: if (!open) {
        leaveKeyboard()
        // Closed before it came out.
        if (!drawn)
            closed()
    }
    onActiveChanged: {
        if (active) {
            // It has it now, and needn't hold on to it.
            if (hasKeyboard)
                InputRegion.setKeyboard(win, true, false)
        } else if (hasKeyboard) {
            leaveKeyboard()
            if (!pinned)
                closeRequested()
        }
    }

    function report() {
        const drawnShape = L.scaledShape(panel.shape, zoom)
        InputRegion.set(win, open ? [drawnShape] : [])
        InputRegion.setBlur(win, [drawnShape], island.blurBehind && island.translucent && panel.grown > 0)
    }
    readonly property bool blurred: island.blurBehind && island.translucent
    onBlurredChanged: Qt.callLater(report)
    onZoomChanged: Qt.callLater(report)

    Item {
        width: win.width / win.zoom
        height: win.height / win.zoom
        scale: win.zoom
        transformOrigin: Item.TopLeft
        SidebarPanel {
            id: panel
            objectName: "sidebarPanel"
            anchors.fill: parent
            open: win.open && win.drawn
            onShapeChanged: Qt.callLater(win.report)
            onOpenChanged: Qt.callLater(win.report)
            onCloseRequested: win.closeRequested()
            onClosed: win.closed()
            onPinRequested: win.pinRequested()
            onSettingsRequested: win.settingsRequested()
            onTabRequested: tab => win.tabRequested(tab)
            onTypingWanted: if (!win.active) win.takeKeyboard()
        }
    }
}
