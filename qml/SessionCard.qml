import QtQuick
import org.kde.kirigami as Kirigami

// Lock, sleep, log out and the rest, in the Session addon's popup. The ones that close everything
// ask first, in their own place.
Column {
    id: card
    // A.sessionActions().
    property var actions: []
    property string asking: ""
    signal picked(string key)
    spacing: 2

    Text {
        visible: card.actions.length === 0
        text: "Nothing chosen in Settings"
        color: palette.placeholderText
        font.pixelSize: 12
    }
    Repeater {
        model: card.actions
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool asks: card.asking === modelData.key
            objectName: "session-" + modelData.key
            width: card.width
            height: asks ? 76 : 36
            radius: 10
            color: asks || area.containsMouse ? palette.button : Qt.alpha(palette.button, 0)
            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            clip: true

            Row {
                x: 10
                height: 36
                spacing: 11
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: row.modelData.icon
                    scale: hop.value
                    Hop { id: hop; pointed: area.containsMouse; pressed: area.pressed; high: 1.14; low: 0.9 }
                    color: palette.windowText
                    isMask: true
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.asks ? row.modelData.asks : row.modelData.label
                    color: palette.windowText
                    font.pixelSize: 13
                    font.weight: row.asks ? Font.DemiBold : Font.Normal
                }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                enabled: !row.asks
                hoverEnabled: true
                onClicked: {
                    if (row.modelData.asks)
                        card.asking = row.modelData.key
                    else
                        card.picked(row.modelData.key)
                }
            }
            Row {
                visible: row.asks
                x: 10
                y: 40
                spacing: 8
                Pill {
                    objectName: "sessionYes-" + row.modelData.key
                    height: 26
                    primary: true
                    text: row.modelData.label
                    onClicked: card.picked(row.modelData.key)
                }
                Pill {
                    objectName: "sessionNo-" + row.modelData.key
                    height: 26
                    text: "Cancel"
                    onClicked: card.asking = ""
                }
            }
        }
    }
}
