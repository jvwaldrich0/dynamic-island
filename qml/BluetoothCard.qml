import QtQuick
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
        SlideSwitch {
            objectName: "bluetoothPower"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            on: card.powered
            accent: card.accent
            onToggled: card.source.setPowered(!card.powered)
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
                delegate: BluetoothRow {
                    required property int index
                    device: card.devices[index]
                    objectName: "bluetooth-" + of.path
                    width: list.width
                    accent: card.accent
                    detail: A.bluetoothState(of)
                    onClicked: card.source.toggle(of.path)
                }
            }
        }
    }
    Text {
        objectName: "bluetoothPair"
        visible: card.powered && card.source.canPair
        text: "Pair a new device…"
        color: pairArea.containsMouse ? palette.windowText : palette.placeholderText
        Behavior on color { ColorAnimation { duration: 150 } }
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
