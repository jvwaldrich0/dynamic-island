import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A

// The Bluetooth addon's popup: a switch for all of it, then the paired devices, each connected or
// disconnected with a click.
Column {
    id: card
    // BluetoothWatcher.
    property var source: null
    property color accent: "#0a84ff"
    property real maxHeight: 600
    readonly property bool powered: source !== null && source.powered
    readonly property var devices: powered ? source.paired : []
    signal pairing()
    spacing: 10

    Item {
        width: parent.width
        height: 24
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Bluetooth"
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Rectangle {
            objectName: "bluetoothPower"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 38
            height: 22
            radius: 11
            color: card.powered ? card.accent : palette.mid
            Behavior on color { ColorAnimation { duration: 160 } }
            Rectangle {
                x: card.powered ? parent.width - width - 2 : 2
                y: 2
                width: 18
                height: 18
                radius: 9
                color: "#ffffff"
                Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                onClicked: card.source.setPowered(!card.powered)
            }
        }
    }
    Text {
        objectName: "bluetoothNone"
        width: parent.width
        visible: card.devices.length === 0
        text: card.powered ? "No paired devices" : "Bluetooth is off"
        color: palette.placeholderText
        font.pixelSize: 12
    }
    Flickable {
        width: parent.width
        height: Math.min(list.height, Math.max(80, card.maxHeight - 80))
        contentHeight: list.height
        interactive: contentHeight > height
        clip: interactive
        visible: card.devices.length > 0
        Column {
            id: list
            width: parent.width
            spacing: 2
            Repeater {
                // By count: a row stays under the pointer while its device connects.
                model: card.devices.length
                delegate: Rectangle {
                    id: row
                    required property int index
                    readonly property var of: card.devices[index] || { path: "", name: "", icon: "", connected: false, busy: false, failed: false, battery: -1 }
                    objectName: "bluetooth-" + of.path
                    width: list.width
                    height: 40
                    radius: 10
                    color: area.containsMouse ? palette.button : "transparent"
                    Rectangle {
                        id: badge
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28
                        radius: 14
                        color: row.of.connected ? card.accent : palette.mid
                        Behavior on color { ColorAnimation { duration: 160 } }
                        SequentialAnimation on opacity {
                            running: row.of.busy
                            loops: Animation.Infinite
                            alwaysRunToEnd: true
                            NumberAnimation { to: 0.35; duration: 500 }
                            NumberAnimation { to: 1; duration: 500 }
                        }
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: row.of.icon
                            fallback: "network-bluetooth"
                            color: row.of.connected ? A.textOn(card.accent) : palette.windowText
                            isMask: true
                        }
                    }
                    Text {
                        anchors.left: badge.right
                        anchors.leftMargin: 10
                        anchors.right: state.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.of.name
                        elide: Text.ElideRight
                        color: palette.windowText
                        font.pixelSize: 13
                        font.weight: row.of.connected ? Font.DemiBold : Font.Normal
                    }
                    Text {
                        id: state
                        objectName: "bluetoothState"
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: A.bluetoothState(row.of)
                        color: row.of.failed || (row.of.connected && row.of.battery >= 0 && row.of.battery <= 15) ? "#ff6b6b" : palette.placeholderText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: card.source.toggle(row.of.path)
                    }
                }
            }
        }
    }
    Text {
        objectName: "bluetoothPair"
        visible: card.powered && card.source.canPair
        text: "Pair a new device…"
        color: pairArea.containsMouse ? palette.windowText : palette.placeholderText
        font.pixelSize: 12
        MouseArea {
            id: pairArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            onClicked: card.pairing()
        }
    }
}
