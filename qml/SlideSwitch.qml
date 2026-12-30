import QtQuick

// A small on/off switch. It shows what it's told: the owner changes `on` once the change is real.
Rectangle {
    id: slide
    property bool on: false
    property color accent: "#0a84ff"
    signal toggled()
    width: 38
    height: 22
    radius: 11
    color: on ? accent : palette.mid
    Behavior on color { ColorAnimation { duration: Motion.ms(160) } }
    Rectangle {
        x: slide.on ? parent.width - width - 2 : 2
        y: 2
        width: 18
        height: 18
        radius: 9
        color: "#ffffff"
        Behavior on x { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        anchors.margins: -4
        onClicked: slide.toggled()
    }
}
