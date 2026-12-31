import QtQuick
import "../../qml"

// Sidebar.qml without its window, which needs the island's C++ side.
Item {
    id: win
    property alias side: panel.side
    property alias island: panel.island
    property alias look: panel.look
    property alias assistant: panel.assistant
    property alias parts: panel.parts
    property alias cardWidth: panel.cardWidth
    property alias pinned: panel.pinned
    property alias now: panel.now
    property alias open: panel.open
    property alias hovered: panel.hoveredForTest
    property var screen
    property real zoom
    property int from
    property bool inFront
    property bool hasKeyboard: false
    signal closeRequested()
    signal closed()
    signal pinRequested()
    signal settingsRequested()
    signal tabRequested(string tab)
    signal keyboardLeft()
    function takeKeyboard() { hasKeyboard = true }
    width: 420
    height: 900
    SidebarPanel {
        id: panel
        property bool hoveredForTest: false
        anchors.fill: parent
        onCloseRequested: win.closeRequested()
        onClosed: win.closed()
        onPinRequested: win.pinRequested()
        onSettingsRequested: win.settingsRequested()
        onTabRequested: tab => win.tabRequested(tab)
    }
}
