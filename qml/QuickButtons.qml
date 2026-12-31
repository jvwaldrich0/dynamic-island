import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L
import "addons.js" as A

Row {
    id: quick

    spacing: 4
    // objectName suffixes ("volume", "wifi", ...) of buttons to leave out.
    property var hidden: []
    // Whether there's one to show: without a battery, there's nothing for that one.
    readonly property bool any: L.QUICK_BUTTONS.some(b => !hidden.includes(b.key) && (b.key !== "battery" || SystemStatus.battery >= 0))
    // Connected Bluetooth devices: the emptiest battery shows as a badge on the Bluetooth button.
    property var devices: []
    readonly property var btSummary: L.bluetoothSummary(devices)
    // NetworkControl, which knows at once when Wi-Fi goes on or off elsewhere.
    property var network: null
    readonly property bool wifiOn: network !== null && network.available ? network.wifiOn : SystemStatus.wifi
    // The panel's open tab, and the ones it has.
    property string tab
    property var tabs: []
    // A tab the panel should switch to (the volume button opens the mixer).
    signal tabRequested(string tab)

    Rectangle {
        visible: SystemStatus.battery >= 0 && !quick.hidden.includes("battery")
        anchors.verticalCenter: parent.verticalCenter
        width: battRow.implicitWidth + 24
        height: 30
        radius: 15
        color: palette.base

        Row {
            id: battRow
            anchors.centerIn: parent
            spacing: 6
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                readonly property int level: Math.round(SystemStatus.battery / 20) * 20
                source: "battery-" + String(level).padStart(3, "0") + (SystemStatus.charging ? "-charging" : "")
                color: palette.windowText
                isMask: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: SystemStatus.battery + "%"
                color: palette.windowText
                font.pixelSize: 12
            }
        }
    }

    QuickButton {
        objectName: "qb-volume"
        // Without the mixer the click mutes.
        readonly property bool mixer: quick.tabs.includes("mixer")
        label: (mixer ? "Sound mixer · " : "Sound · ") + (SystemStatus.muted ? "muted" : SystemStatus.volume + "%") + " (scroll to change, " + (mixer ? "right-click" : "click") + " to " + (SystemStatus.muted ? "unmute" : "mute") + ")"
        iconName: SystemStatus.muted ? "audio-volume-muted" : "audio-volume-high"
        onClicked: mixer ? quick.tabRequested("mixer") : SystemStatus.toggleMute()
        onRightClicked: SystemStatus.toggleMute()
        property int wheelAccum: 0
        onScrolled: delta => {
            const r = L.wheelSteps(wheelAccum, delta)
            wheelAccum = r.accum
            if (r.steps !== 0)
                SystemStatus.changeVolume(r.steps * 5)
            levelTimer.restart()
        }
        // While scrolling, the level shows in a bubble: a tooltip hides as soon as the wheel turns.
        showTip: !levelTimer.running
        Timer {
            id: levelTimer
            interval: 1500
        }
        Rectangle {
            objectName: "volumeBubble"
            visible: levelTimer.running
            anchors.top: parent.bottom
            anchors.topMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96
            height: 30
            radius: 15
            z: 50
            color: palette.alternateBase
            border.color: palette.dark
            Row {
                anchors.centerIn: parent
                spacing: 8
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 4
                    radius: 2
                    color: palette.button
                    Rectangle {
                        width: SystemStatus.muted ? 0 : parent.width * Math.min(100, SystemStatus.volume) / 100
                        height: parent.height
                        radius: parent.radius
                        color: palette.accent
                    }
                }
                Text {
                    objectName: "volumeBubbleText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: SystemStatus.muted ? "Muted" : SystemStatus.volume + "%"
                    color: palette.windowText
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
    QuickButton {
        objectName: "qb-wifi"
        readonly property var shown: A.networkButton(quick.network, quick.wifiOn)
        tab: "network"
        name: "Network"
        label: shown.label + shown.hint
        on: shown.on
        iconName: shown.icon
        onToggled: SystemStatus.setWifi(!quick.wifiOn)
    }
    QuickButton {
        objectName: "qb-bluetooth"
        tab: "bluetooth"
        name: "Bluetooth"
        label: quick.btSummary.label + (quick.tabs.includes(tab) ? " (right-click to turn it " + (on ? "off)" : "on)") : "")
        badge: quick.btSummary.badge
        on: SystemStatus.bluetooth
        iconName: "network-bluetooth-activated"
        onToggled: SystemStatus.setBluetooth(!SystemStatus.bluetooth)
    }
    QuickButton {
        objectName: "qb-dnd"
        label: "Do not disturb"
        on: SystemStatus.dnd
        iconName: "notifications-disabled"
        onClicked: SystemStatus.setDnd(!SystemStatus.dnd)
    }
    QuickButton {
        objectName: "qb-awake"
        label: "Keep screen awake"
        on: SystemStatus.keepAwake
        iconName: "system-suspend-inhibited"
        onClicked: SystemStatus.setKeepAwake(!SystemStatus.keepAwake)
    }
    QuickButton {
        objectName: "qb-screenshot"
        label: "Screenshot"
        iconName: "camera-photo-symbolic"
        onClicked: SystemStatus.screenshot()
    }
    QuickButton {
        objectName: "qb-lock"
        label: "Lock screen"
        iconName: "system-lock-screen-symbolic"
        onClicked: SystemStatus.lock()
    }

    component QuickButton: Rectangle {
        id: button
        property string iconName
        property string label
        property bool on: false
        property string badge: ""
        property bool showTip: true
        // The tab it opens, and its name, which slides out while that's the open one. A right-click is
        // the switch then; a computer without that tab has the switch on the click itself.
        property string tab
        property string name
        readonly property bool open: tab !== "" && quick.tab === tab
        property real grow: open ? 1 : 0
        Behavior on grow { NumberAnimation { duration: Motion.ms(280); easing.type: Easing.OutCubic } }
        signal toggled()
        signal clicked()
        signal rightClicked()
        onClicked: if (tab !== "") quick.tabs.includes(tab) ? quick.tabRequested(tab) : toggled()
        onRightClicked: if (tab !== "") toggled()
        signal scrolled(int delta)

        visible: !quick.hidden.includes(objectName.slice(3))
        anchors.verticalCenter: parent.verticalCenter
        width: 30 + (nameText.implicitWidth + 13) * grow
        height: 30
        radius: 15
        color: on ? palette.accent : open || area.containsMouse ? palette.button : palette.base
        Behavior on color { ColorAnimation { duration: Motion.ms(150) } }

        Kirigami.Icon {
            x: 7.5 + 2 * button.grow
            anchors.verticalCenter: parent.verticalCenter
            width: 15
            height: 15
            source: button.iconName
            scale: area.pressed ? 0.88 : 1
            Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.InOutQuad } }
            color: parent.on ? palette.highlightedText : palette.windowText
            isMask: true
        }
        Text {
            id: nameText
            x: 31
            anchors.verticalCenter: parent.verticalCenter
            width: implicitWidth * button.grow
            clip: true
            opacity: button.grow
            text: button.name
            color: button.on ? palette.highlightedText : palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Rectangle {
            visible: button.badge !== ""
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: -4
            anchors.bottomMargin: -3
            width: Math.max(16, badgeText.implicitWidth + 6)
            height: 13
            radius: 6.5
            color: Number(button.badge) <= 15 ? "#ff6b6b" : palette.button
            border.color: palette.window
            Text {
                id: badgeText
                anchors.centerIn: parent
                text: button.badge
                color: Number(button.badge) <= 15 ? "#ffffff" : palette.windowText
                font.pixelSize: 8
                font.weight: Font.Bold
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? button.rightClicked() : button.clicked()
            onWheel: wheel => button.scrolled(L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
        }
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()
        Keys.onPressed: event => { if (L.isPress(event)) button.clicked() }
        FocusRing {}
        QQC.ToolTip.visible: area.containsMouse && button.showTip
        QQC.ToolTip.text: button.label
        QQC.ToolTip.delay: 500
    }
}
