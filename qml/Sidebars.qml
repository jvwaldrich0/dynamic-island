import QtQuick
import "sidebar.js" as S

// The sidebars that are turned on, and when they open and close. A closed one has no window; the island
// only makes this while there's one turned on.
Item {
    id: sidebars
    required property var prefs
    required property var island
    // Sidebar.qml, or a stand-in in the tests, which don't have the C++ side.
    property url window: "Sidebar.qml"
    // SidebarHubs.all.
    property var hubs: ({})
    property var screen: null
    property real zoom: 1
    property int from: 0
    property bool fullScreen: false
    property date now: new Date()
    signal settingsRequested()
    signal tabRequested(string tab)
    signal keyboardLeft()
    // About to show, for what is only read when someone looks.
    signal opening()

    readonly property var sides: ({ left: leftSide, right: rightSide })
    Side { id: leftSide; side: "left" }
    Side { id: rightSide; side: "right" }
    function takesFiles(side) { return side === "left" && !!hubs.image }
    function toggle(side, byKeyboard) {
        const it = sides[side]
        if (it.open)
            it.close()
        else
            it.show(byKeyboard === true)
    }
    // Out of the way for a moment, and back as it was: hidden is what show() gives back.
    property var hidden: null
    function hide() {
        hidden = [leftSide, rightSide].filter(s => s.open).map(s => ({ side: s, pinned: s.pinned }))
        hidden.forEach(h => h.side.close())
    }
    function unhide(side) {
        const was = hidden || []
        hidden = null
        was.forEach(h => {
            h.side.show(false)
            h.side.pinned = h.pinned
        })
        sides[side].show(false)
        sides[side].called = true
    }
    // The island's panel opened, or another window was picked.
    function closeLoose() {
        for (const it of [leftSide, rightSide])
            if (!it.pinned)
                it.close()
    }
    onScreenChanged: closeLoose()

    component Side: Loader {
        id: one
        required property string side
        readonly property bool on: sidebars.prefs.sidebars[side]
        property bool open: false
        // Until it's closed.
        property bool pinned: false
        // The pointer is on its block.
        property bool pointed: false
        // The pointer has been on it since it opened.
        property bool touched: false
        // It came back by itself with something to read, wherever the pointer is.
        property bool called: false
        property bool inFront: false
        readonly property bool hovered: item !== null && item.hovered
        onHoveredChanged: if (hovered) touched = true
        active: false

        function show(byKeyboard) {
            if (!on)
                return
            if (!open) {
                touched = false
                called = false
                inFront = sidebars.fullScreen
                sidebars.opening()
                open = true
                if (!active) {
                    setSource(sidebars.window, {
                        side: side, island: sidebars.island, screen: Qt.binding(() => sidebars.screen), zoom: Qt.binding(() => sidebars.zoom), from: Qt.binding(() => sidebars.from),
                        parts: Qt.binding(() => S.parse(sidebars.prefs.sidebars[one.side + "Parts"], one.side)), cardWidth: Qt.binding(() => sidebars.prefs.sidebars.width),
                        hubs: Qt.binding(() => sidebars.hubs), look: Qt.binding(() => sidebars.prefs.style.look), open: Qt.binding(() => one.open), pinned: Qt.binding(() => one.pinned), now: Qt.binding(() => sidebars.now),
                        inFront: Qt.binding(() => one.inFront && sidebars.fullScreen)
                    })
                    active = true
                }
            }
            if (byKeyboard)
                item.takeKeyboard()
        }
        function close() {
            open = false
            pinned = false
        }
        onOnChanged: if (!on) {
            close()
            active = false
        }
        Connections {
            target: one.item
            function onCloseRequested() { one.close() }
            // Not from within its own signal.
            function onClosed() { Qt.callLater(() => { if (!one.open) one.active = false }) }
            function onPinRequested() { one.pinned = !one.pinned }
            function onSettingsRequested() { sidebars.settingsRequested() }
            function onTabRequested(tab) { sidebars.tabRequested(tab) }
            function onKeyboardLeft() { sidebars.keyboardLeft() }
        }
        // A click in the window that was in use all along changes nothing that could be noticed here, so, like
        // the popups, it closes once the pointer has left. With the keyboard in it, only that going does.
        Timer {
            objectName: "leaving-" + one.side
            // Longer while it may still be on its way there.
            interval: one.touched ? 600 : one.called ? 15000 : 4000
            running: one.open && !one.pinned && !one.hovered && !one.pointed && one.item !== null && !one.item.hasKeyboard
            onTriggered: one.close()
        }
    }
}
