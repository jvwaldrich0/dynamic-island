import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// What the closed pill shows for a moment: a volume or brightness level, a notification, a device, the charger, a picked colour, or a finished job.
Item {
    id: view

    property var alert: null
    property bool shown: false
    // Keeps the last alert on screen while the pill fades back.
    property var a: ({ kind: "" })
    onAlertChanged: if (alert) a = alert
    // How big the icon is while it bounces in.
    property real pop: 1
    function bounce() { popping.restart() }
    SequentialAnimation {
        id: popping
        PropertyAction { target: view; property: "pop"; value: 0.3 }
        // Not before it can be seen.
        PauseAnimation { duration: Motion.ms(130) }
        NumberAnimation { target: view; property: "pop"; to: 1; duration: Motion.ms(560); easing.type: Easing.OutBack; easing.overshoot: 2.8 }
    }
    // A notification's action button, by its key.
    signal buttonClicked(string key)
    // Room for all of a notification's words: up to this wide, and then more lines. Off, it's one
    // line each in the usual 400.
    property bool fit: false
    property real widest: 400
    readonly property var showing: alert || a
    readonly property bool fits: fit && showing.kind === "notification"
    // Beside the words: the icon, "now" and the space around them.
    readonly property real beside: 14 + 32 + 12 + 10 + Math.ceil(nowText.implicitWidth) + 14
    readonly property var buttonWidths: {
        const out = []
        for (let i = 0; i < buttonRepeater.count; ++i)
            if (buttonRepeater.itemAt(i))
                out.push(buttonRepeater.itemAt(i).width)
        return out
    }
    readonly property real wanted: Math.max(Math.ceil(Math.max(titleMetrics.advanceWidth, bodyMetrics.advanceWidth)) + 4 + beside,
                                            72 + buttonWidths.reduce((sum, w) => sum + w + 6, 0))
    readonly property real fitWidth: Math.min(widest, Math.max(400, wanted))
    readonly property real fitHeight: {
        const words = titleText.implicitHeight + (bodyText.text ? 2 + bodyText.implicitHeight : 0)
        const rows = L.buttonRows(buttonWidths, 6, fitWidth - 72)
        return Math.ceil(rows > 0 ? Math.max(100, 12 + words + 48) + (rows - 1) * 32 : Math.max(64, 12 + words + 14))
    }
    TextMetrics { id: titleMetrics; font: titleText.font; text: view.showing.title || "" }
    TextMetrics { id: bodyMetrics; font: bodyText.font; text: view.showing.body || "" }
    readonly property bool hasButtons: a.kind === "notification" && !!a.buttons && a.buttons.length > 0

    anchors.fill: parent
    opacity: 0
    visible: opacity > 0
    onShownChanged: {
        coming.stop()
        going.stop()
        const next = shown ? coming : going
        next.start()
    }
    SequentialAnimation {
        id: coming
        PauseAnimation { duration: Motion.ms(90) }
        NumberAnimation { target: view; property: "opacity"; to: 1; duration: Motion.ms(180) }
    }
    // Gone before the pill's own content is back in the same place.
    NumberAnimation { id: going; target: view; property: "opacity"; to: 0; duration: Motion.ms(70) }

    Row {
        visible: view.a.kind === "volume" || view.a.kind === "brightness"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 10
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.kind === "brightness" ? "brightness-high-symbolic"
                  : view.a.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
            color: palette.windowText
            isMask: true
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 16 - levelText.width - 2 * parent.spacing
            height: 6
            radius: 3
            color: palette.button
            Rectangle {
                width: parent.width * Math.min(1, Math.max(0, (view.a.value || 0) / 100))
                height: parent.height
                radius: 3
                color: view.a.muted ? palette.mid : palette.windowText
                Behavior on width { NumberAnimation { duration: Motion.ms(120) } }
            }
        }
        Text {
            id: levelText
            objectName: "alertLevelText"
            width: 28
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: Math.round(view.a.value || 0)
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    Item {
        objectName: "jobAlert"
        visible: view.a.kind === "job"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        Kirigami.Icon {
            id: jobIcon
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.ok ? "emblem-success" : "emblem-error"
            color: view.a.ok ? "#30d158" : "#ff6b6b"
            isMask: true
        }
        Column {
            anchors.left: jobIcon.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text {
                objectName: "jobAlertTitle"
                width: parent.width
                text: view.a.title || ""
                color: view.a.ok ? palette.windowText : "#ff8a8a"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "jobAlertBody"
                width: parent.width
                text: view.a.body || ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }

    Item {
        id: notification
        visible: view.a.kind === "notification"
        // Laid out for the size the island is growing to, so the words don't move about on the way.
        x: 14
        y: 12
        width: (view.fits ? view.fitWidth : view.width) - 28
        height: (view.fits ? view.fitHeight : view.height) - 12 - (view.hasButtons ? buttons.height + 22 : 14)
        Kirigami.Icon {
            id: appIcon
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 32
            scale: view.pop
            source: view.a.icon || "preferences-desktop-notification-symbolic"
            fallback: "preferences-desktop-notification-symbolic"
        }
        Column {
            anchors.left: appIcon.right
            anchors.leftMargin: 12
            anchors.right: nowText.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                id: titleText
                objectName: "alertTitle"
                width: parent.width
                wrapMode: view.fits ? Text.Wrap : Text.NoWrap
                maximumLineCount: view.fits ? 2 : 1
                text: view.a.title || ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                id: bodyText
                objectName: "alertBody"
                visible: text !== ""
                width: parent.width
                wrapMode: view.fits ? Text.Wrap : Text.NoWrap
                maximumLineCount: view.fits ? 10 : 1
                text: view.a.body || ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
        Text {
            id: nowText
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 2
            text: "now"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Flow {
        id: buttons
        objectName: "notificationButtons"
        visible: view.hasButtons
        x: 58
        y: (view.fits ? view.fitHeight : view.height) - height - 12
        width: view.fits ? view.fitWidth - 72 : view.width - 72
        height: view.fits ? L.buttonRows(view.buttonWidths, 6, width) * 32 - 6 : 26
        spacing: 6
        Repeater {
            id: buttonRepeater
            model: view.hasButtons ? view.a.buttons : []
            delegate: Rectangle {
                required property var modelData
                required property int index
                objectName: "notificationButton" + index
                width: Math.min(150, label.implicitWidth + 24)
                height: 26
                radius: 13
                color: buttonArea.containsMouse ? Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.22) : Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.12)
                Text {
                    id: label
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 126)
                    text: modelData.label
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: buttonArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.buttonClicked(modelData.key)
                }
            }
        }
    }

    Row {
        objectName: "colorAlert"
        visible: view.a.kind === "color"
        anchors.centerIn: parent
        spacing: 9
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            radius: 8
            color: view.a.kind === "color" ? view.a.value : "transparent"
            border.color: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.25)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.kind === "color" ? String(view.a.value).toUpperCase() : ""
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Copied"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "powerAlert"
        visible: view.a.kind === "power"
        anchors.centerIn: parent
        spacing: 8
        readonly property string level: String(Math.round((view.a.value || 0) / 20) * 20).padStart(3, "0")
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "battery-" + parent.level + (view.a.plugged ? "-charging" : "")
            color: view.a.plugged ? "#4ade80" : palette.windowText
            isMask: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(view.a.value || 0) + "%"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: !view.a.plugged ? "On battery" : view.a.value >= 100 ? "Plugged in, full" : "Charging"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "eventAlert"
        visible: view.a.kind === "event"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "view-calendar-symbolic"
            color: "#5aa9ff"
            isMask: true
        }
        Text {
            objectName: "eventAlertTitle"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, view.a.link ? 140 : 190)
            text: view.a.title || ""
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.time || ""
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Rectangle {
            visible: !!view.a.link
            anchors.verticalCenter: parent.verticalCenter
            width: joinText.implicitWidth + 16
            height: 20
            radius: 10
            color: "#30d158"
            Text {
                id: joinText
                anchors.centerIn: parent
                text: "Join"
                color: "black"
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
    }

    Row {
        objectName: "quakeAlert"
        visible: view.a.kind === "quake"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "dialog-warning"
            color: "#ff453a"
            isMask: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "M" + Number(view.a.magnitude || 0).toFixed(1) + " earthquake"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            objectName: "quakeAlertWhere"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 120)
            text: (view.a.km || 0) + " km · " + (view.a.place || "")
            color: palette.placeholderText
            font.pixelSize: 12
            elide: Text.ElideRight
        }
    }

    Row {
        objectName: "vpnAlert"
        visible: view.a.kind === "vpn"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "network-vpn-symbolic"
            color: view.a.on ? "#4ade80" : "#ff9f0a"
            isMask: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 140)
            text: view.a.name || "VPN"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.on ? "connected" : "disconnected"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "memoryAlert"
        visible: ["cpu", "memory", "heat"].includes(view.a.kind)
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.kind === "heat" ? "temperature-warm-symbolic" : view.a.kind === "cpu" ? "cpu" : "dialog-memory-symbolic"
            fallback: "dialog-warning"
            color: "#ff9f0a"
            isMask: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.kind === "memory" ? "Memory " + Math.round(view.a.value || 0) + "% full" : "Processor " + Math.round(view.a.value || 0) + (view.a.kind === "heat" ? "°C" : "% busy")
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.kind === "heat" ? "running hot" : view.a.kind === "cpu" ? "for a minute" : "close some apps"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "internetAlert"
        visible: view.a.kind === "internet"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.online ? "network-connect-symbolic" : "network-offline-symbolic"
            color: view.a.online ? "#4ade80" : "#ff9f0a"
            isMask: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.online ? "Back online" : "No internet"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    Row {
        objectName: "diskAlert"
        visible: view.a.kind === "disk"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "drive-harddisk-symbolic"
            color: "#ff9f0a"
            isMask: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Drive " + Math.round(view.a.value || 0) + "% full"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Click to see why"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Row {
        objectName: "hourAlert"
        visible: view.a.kind === "hour"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "qrc:/data/cross.svg"
            color: palette.accent
            isMask: true
        }
        Text {
            objectName: "hourAlertName"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.name || ""
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            objectName: "hourAlertTime"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.time || ""
            color: palette.placeholderText
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
    }

    Row {
        objectName: "numLockAlert"
        visible: view.a.kind === "numlock"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "input-num-on"
            fallback: "input-keyboard-symbolic"
            color: view.a.on ? "#30d158" : palette.windowText
            isMask: true
        }
        Text {
            objectName: "numLockAlertText"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.on ? "Num Lock on" : "Num Lock off"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    Row {
        objectName: "capsLockAlert"
        visible: view.a.kind === "capslock"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.on ? "caps-on" : "caps-off"
            fallback: "input-keyboard-symbolic"
            color: view.a.on ? "#ff9f0a" : palette.windowText
            isMask: true
        }
        Text {
            objectName: "capsLockAlertText"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.on ? "Caps Lock on" : "Caps Lock off"
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    Row {
        objectName: "privacyAlert"
        visible: view.a.kind === "privacy"
        anchors.centerIn: parent
        spacing: 8
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: view.a.device === "camera" ? "camera-web-symbolic" : "audio-input-microphone-symbolic"
            color: "#ff9f0a"
            isMask: true
        }
        Text {
            objectName: "privacyAlertApp"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 140)
            text: view.a.app || ""
            color: palette.windowText
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            objectName: "privacyAlertText"
            anchors.verticalCenter: parent.verticalCenter
            text: view.a.device === "camera" ? "is using the camera" : "is using the microphone"
            color: palette.placeholderText
            font.pixelSize: 12
        }
    }

    Item {
        visible: view.a.kind === "device"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 6
        readonly property bool on: !!view.a.connected

        Rectangle {
            id: deviceCircle
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: 22
            color: parent.on ? "#0b2a52" : palette.base
            border.color: parent.on ? "#2a5c99" : palette.button
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 20
                height: 20
                source: (view.a.icon || "preferences-system-bluetooth") + "-symbolic"
                fallback: "preferences-system-bluetooth"
                color: deviceCircle.parent.on ? "#5aa9ff" : palette.mid
                isMask: true
            }
        }
        Column {
            anchors.left: deviceCircle.right
            anchors.leftMargin: 12
            anchors.right: badge.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Text {
                objectName: "deviceName"
                width: parent.width
                text: view.a.name || ""
                color: deviceCircle.parent.on ? palette.windowText : palette.placeholderText
                font.pixelSize: 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Rectangle {
                readonly property bool low: view.a.battery >= 0 && view.a.battery <= 15
                visible: view.a.battery >= 0
                width: chipRow.implicitWidth + 16
                height: 22
                radius: 11
                color: palette.base
                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 8
                        radius: 2
                        color: "transparent"
                        border.color: chipRow.parent.low ? "#ff6b6b" : palette.mid
                        Rectangle {
                            x: 1.5
                            y: 1.5
                            width: Math.max(1, (parent.width - 3) * Math.max(0, view.a.battery) / 100)
                            height: parent.height - 3
                            radius: 1
                            color: chipRow.parent.low ? "#ff6b6b" : palette.windowText
                        }
                    }
                    Text {
                        objectName: "deviceBattery"
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.a.battery + "%"
                        color: chipRow.parent.low ? "#ff8a8a" : palette.windowText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
        Rectangle {
            id: badge
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            color: parent.on ? "#30d158" : palette.button
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 12
                height: 12
                source: badge.parent.on ? "checkmark-symbolic" : "window-close-symbolic"
                color: badge.parent.on ? "#000000" : palette.placeholderText
                isMask: true
            }
        }
    }
}
