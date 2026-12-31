import QtQuick
import QtQuick.Templates as T

// The desktop's own scroll bar is as wide as the space beside what it's for, or lies over it.
T.ScrollBar {
    id: bar
    implicitWidth: 8
    padding: 2
    minimumSize: 0.08
    visible: size < 1
    contentItem: Rectangle {
        implicitWidth: 4
        radius: 2
        color: bar.palette.windowText
        opacity: bar.pressed ? 0.6 : bar.hovered ? 0.45 : 0.22
        Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
    }
}
