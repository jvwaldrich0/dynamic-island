import QtQuick

// Shows for a moment that it's done.
ControlButton {
    id: copy
    iconName: copied.running ? "dialog-ok-apply" : "edit-copy"
    iconSize: 15
    iconColor: copied.running ? "#30d158" : palette.placeholderText
    toolTip: "Copy"
    onClicked: copied.restart()
    Timer { id: copied; interval: 1400 }
}
