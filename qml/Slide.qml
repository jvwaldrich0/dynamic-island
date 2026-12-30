import QtQuick

// Content of one of the island's states: fades and slides in when shown, out when not.
Item {
    id: slide
    property bool shown
    // Room kept free at the left, for the time that stays there.
    property real inset: 0
    anchors.fill: parent
    anchors.leftMargin: inset
    opacity: shown ? 1 : 0
    visible: opacity > 0
    // Old content leaves fast and the new one fades in after it, so they never overlap visibly.
    Behavior on opacity {
        SequentialAnimation {
            PauseAnimation { duration: Motion.ms(slide.shown ? 90 : 0) }
            NumberAnimation { duration: Motion.ms(slide.shown ? 180 : 90) }
        }
    }
    transform: Translate {
        x: slide.shown ? 0 : 12
        Behavior on x { NumberAnimation { duration: Motion.ms(200); easing.type: Easing.OutCubic } }
    }
}
