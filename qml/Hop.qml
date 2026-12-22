import QtQuick

// The scale of something that answers the pointer: a small hop as it's pointed at, and a dip while
// it's pressed. It always lands on 1, since an icon left enlarged looks blurred.
QtObject {
    id: hop
    property bool pointed: false
    property bool pressed: false
    // How high it hops and how deep it dips.
    property real high: 1.16
    property real low: 0.88
    property real value: 1
    onPointedChanged: if (pointed && !pressed) up.restart()
    onPressedChanged: {
        up.stop()
        const next = pressed ? down : back
        next.restart()
    }
    readonly property SequentialAnimation up: SequentialAnimation {
        NumberAnimation { target: hop; property: "value"; to: hop.high; duration: 130; easing.type: Easing.OutQuad }
        NumberAnimation { target: hop; property: "value"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2 }
    }
    readonly property NumberAnimation down: NumberAnimation { target: hop; property: "value"; to: hop.low; duration: 120; easing.type: Easing.InOutQuad }
    readonly property NumberAnimation back: NumberAnimation { target: hop; property: "value"; to: 1; duration: 220; easing.type: Easing.OutBack }
}
