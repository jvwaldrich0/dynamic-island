import QtQuick
import QtQuick.Controls as QQC

// A box with text to write or change, as tall as its lines up to a limit. Return is for the one who uses it
// when it wants it (sends); Shift+Return is always a new line.
Rectangle {
    id: box
    property alias text: input.text
    property string placeholder
    property int least: 42
    property int most: 160
    property bool sends: false
    property alias readOnly: input.readOnly
    // What's in the corner needs room.
    property int corner: 0
    signal sent()
    // Changed by the user, not from outside.
    signal edited(string text)
    // Pressed, in a window that may not have the keyboard.
    signal typingWanted()
    function take() { input.forceActiveFocus() }

    implicitHeight: Math.max(least, Math.min(most, input.implicitHeight + 22))
    radius: 14
    color: palette.alternateBase
    border.width: 1
    border.color: Qt.alpha(palette.accent, input.activeFocus ? 0.7 : 0)
    Behavior on border.color { ColorAnimation { duration: Motion.ms(160) } }
    Flickable {
        id: flick
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.topMargin: 11
        anchors.bottomMargin: 11
        anchors.rightMargin: 8 + box.corner
        clip: true
        contentHeight: input.implicitHeight
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        // The mouse marks text; the wheel and the bar scroll.
        acceptedButtons: Qt.NoButton
        QQC.ScrollBar.vertical: SlimScrollBar {}
        TextEdit {
            id: input
            objectName: "areaText"
            width: flick.width - 8
            height: Math.max(implicitHeight, flick.height)
            wrapMode: TextEdit.Wrap
            // What's pasted or read is only ever text.
            textFormat: TextEdit.PlainText
            selectByMouse: true
            color: palette.windowText
            selectionColor: palette.accent
            selectedTextColor: palette.highlightedText
            font.pixelSize: 14
            activeFocusOnTab: true
            Accessible.name: box.placeholder
            onTextChanged: if (activeFocus) box.edited(text)
            onCursorRectangleChanged: {
                const r = cursorRectangle
                if (r.y < flick.contentY)
                    flick.contentY = r.y
                else if (r.y + r.height > flick.contentY + flick.height)
                    flick.contentY = r.y + r.height - flick.height
            }
            Keys.onPressed: event => {
                // Tab goes on to the next thing, as everywhere in a sidebar.
                if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                    const next = nextItemInFocusChain(event.key === Qt.Key_Tab)
                    if (next)
                        next.forceActiveFocus(Qt.TabFocusReason)
                    event.accepted = true
                } else if (box.sends && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                    event.accepted = true
                    box.sent()
                }
            }
            HoverHandler { cursorShape: Qt.IBeamCursor }
            TapHandler { onPressedChanged: if (pressed) box.typingWanted() }
        }
    }
    Text {
        visible: input.text === "" && input.preeditText === ""
        x: 14
        y: 11
        width: parent.width - 28
        elide: Text.ElideRight
        text: box.placeholder
        color: palette.placeholderText
        font: input.font
    }
}
