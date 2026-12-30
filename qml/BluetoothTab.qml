import QtQuick
import QtQuick.Controls as QQC
import "addons.js" as A

// The panel's Bluetooth tab: your paired devices on the left, and a search for new ones on the right,
// with whatever pairing asks for in its place.
Item {
    id: tab
    // BluetoothWatcher.
    property var source
    property color accent: "#0a84ff"
    readonly property var prompt: source.prompt
    readonly property string kind: prompt.kind || ""
    readonly property bool wantsCode: kind === "pin" || kind === "passkey"
    readonly property bool pairing: source.nearby.some(d => d.busy)
    // Keeps the panel open with the pointer elsewhere, such as on the way to the device.
    readonly property bool typing: source.scanning || pairing || kind !== ""
    readonly property real side: (width - 28) / 2

    onWantsCodeChanged: if (wantsCode) { code.text = ""; code.forceActiveFocus() }
    // Nobody is left to see the results or answer the questions.
    Component.onDestruction: {
        if (!source)
            return
        source.stopScan()
        source.cancelPairing()
    }

    Item {
        id: head
        width: parent.width
        height: 28
        SlideSwitch {
            id: power
            objectName: "bluetoothTabPower"
            anchors.verticalCenter: parent.verticalCenter
            on: tab.source.powered
            accent: tab.accent
            onToggled: tab.source.setPowered(!tab.source.powered)
        }
        Text {
            objectName: "bluetoothTabStatus"
            anchors.left: power.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: tab.source.powered ? "Bluetooth is on" : "Bluetooth is off"
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        SlideSwitch {
            id: visibleSwitch
            objectName: "bluetoothVisible"
            visible: tab.source.powered
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            on: tab.source.discoverable
            accent: tab.accent
            onToggled: tab.source.setDiscoverable(!tab.source.discoverable)
        }
        Text {
            objectName: "bluetoothVisibleText"
            visible: tab.source.powered
            anchors.right: visibleSwitch.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, tab.side)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: tab.source.discoverable ? "Visible as " + tab.source.hostName : "Visible to other devices"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    component Heading: Text {
        height: 32
        verticalAlignment: Text.AlignVCenter
        color: palette.placeholderText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 0.5
    }
    component Hint: Text {
        x: 4
        width: parent.width - 8
        wrapMode: Text.WordWrap
        color: palette.placeholderText
        font.pixelSize: 12
        lineHeight: 1.2
    }
    // The rows go by count: one stays under the pointer while its device changes.
    component Devices: ListView {
        width: parent.width
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
    }

    Item {
        id: mine
        visible: tab.source.powered
        anchors.top: head.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        width: tab.side
        Heading { id: mineTitle; text: "My devices" }
        Hint {
            objectName: "bluetoothMineNone"
            anchors.top: mineTitle.bottom
            anchors.topMargin: 6
            visible: tab.source.paired.length === 0
            text: "No paired devices yet. Search for one on the right."
        }
        Devices {
            objectName: "bluetoothMine"
            anchors.top: mineTitle.bottom
            anchors.topMargin: 4
            anchors.bottom: parent.bottom
            model: tab.source.paired.length
            delegate: DeviceRow {
                required property int index
                device: tab.source.paired[index]
                objectName: "bluetoothMine-" + of.path
                width: ListView.view.width
                accent: tab.accent
                canForget: true
                detail: A.bluetoothState(of) || (hovered ? "Connect" : "")
                onClicked: tab.source.toggle(of.path)
                onForgotten: tab.source.forget(of.path)
            }
        }
    }

    Item {
        id: around
        visible: tab.source.powered
        anchors.top: mine.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: tab.side
        Heading { id: aroundTitle; text: "Nearby" }
        Pill {
            objectName: "bluetoothScan"
            visible: !tab.pairing && tab.kind === ""
            anchors.right: parent.right
            height: 32
            primary: !tab.source.scanning
            iconName: tab.source.scanning ? "process-stop-symbolic" : "search"
            text: tab.source.scanning ? "Stop" : "Search"
            onClicked: tab.source.scanning ? tab.source.stopScan() : tab.source.scan()
        }
        // Runs along the top while it searches.
        Rectangle {
            objectName: "bluetoothScanning"
            visible: tab.source.scanning
            anchors.top: aroundTitle.bottom
            anchors.topMargin: 4
            width: parent.width
            height: 2
            radius: 1
            color: palette.button
            clip: true
            Rectangle {
                width: parent.width / 4
                height: 2
                radius: 1
                color: tab.accent
                NumberAnimation on x {
                    running: tab.source.scanning && !Motion.reduced
                    loops: Animation.Infinite
                    from: -around.width / 4
                    to: around.width
                    duration: 1400
                    easing.type: Easing.InOutQuad
                }
            }
        }
        Hint {
            objectName: "bluetoothNearbyNone"
            anchors.top: aroundTitle.bottom
            anchors.topMargin: 14
            visible: tab.source.nearby.length === 0 && tab.kind === ""
            text: tab.source.scanning ? "Searching… Put the device in pairing mode and keep it close."
                : "Search to find headphones, controllers, keyboards and phones to pair. Put the device in pairing mode first."
        }
        Devices {
            objectName: "bluetoothNearby"
            visible: tab.kind === ""
            anchors.top: aroundTitle.bottom
            anchors.topMargin: 10
            anchors.bottom: parent.bottom
            model: tab.source.nearby.length
            delegate: DeviceRow {
                required property int index
                device: tab.source.nearby[index]
                objectName: "bluetoothNear-" + of.path
                width: ListView.view.width
                accent: tab.accent
                detail: A.nearbyState(of, hovered)
                onClicked: of.busy ? tab.source.cancelPairing() : tab.source.pairDevice(of.path)
            }
        }

        // What pairing asks for.
        Rectangle {
            objectName: "bluetoothPrompt"
            visible: tab.kind !== ""
            anchors.top: aroundTitle.bottom
            anchors.topMargin: 6
            width: parent.width
            height: asks.height + 32
            radius: 14
            color: palette.base
            Column {
                id: asks
                x: 16
                y: 16
                width: parent.width - 32
                spacing: 12
                Text {
                    objectName: "bluetoothPromptText"
                    width: parent.width
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: A.pairingText(tab.prompt)
                    color: palette.windowText
                    font.pixelSize: 13
                }
                Text {
                    objectName: "bluetoothPromptCode"
                    visible: !tab.wantsCode
                    text: tab.prompt.code || ""
                    textFormat: Text.PlainText
                    color: palette.windowText
                    font.pixelSize: 30
                    font.letterSpacing: 4
                    font.features: { "tnum": 1 }
                }
                TextInput {
                    id: code
                    objectName: "bluetoothPromptInput"
                    visible: tab.wantsCode
                    width: parent.width
                    height: 34
                    leftPadding: 10
                    rightPadding: 10
                    clip: true
                    color: palette.windowText
                    font.pixelSize: 14
                    verticalAlignment: TextInput.AlignVCenter
                    maximumLength: tab.kind === "passkey" ? 6 : 16
                    inputMethodHints: tab.kind === "passkey" ? Qt.ImhDigitsOnly : Qt.ImhNone
                    onAccepted: if (text !== "") tab.source.answer(true, text)
                    Rectangle {
                        anchors.fill: parent
                        z: -1
                        radius: 8
                        color: palette.alternateBase
                        border.color: code.activeFocus ? palette.accent : palette.dark
                    }
                }
                Row {
                    spacing: 8
                    Pill {
                        objectName: "bluetoothPromptYes"
                        visible: tab.kind !== "show"
                        height: 32
                        primary: true
                        text: tab.wantsCode ? "Pair" : "They match"
                        onClicked: if (!tab.wantsCode || code.text !== "") tab.source.answer(true, code.text)
                    }
                    Pill {
                        objectName: "bluetoothPromptNo"
                        height: 32
                        text: "Cancel"
                        onClicked: tab.source.cancelPairing()
                    }
                }
            }
        }
    }
}
