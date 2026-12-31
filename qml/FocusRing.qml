import QtQuick

// Around what has the keyboard. Nothing in the island gets it from a click, so it only shows for who uses Tab.
Rectangle {
    // How far outside the item; 0 where a list would cut it off.
    property int out: 3
    anchors.fill: parent
    anchors.margins: -out
    visible: parent.activeFocus
    radius: (parent.radius === undefined ? height / 2 : parent.radius + out)
    color: "transparent"
    border.color: palette.accent
    border.width: 2
}
