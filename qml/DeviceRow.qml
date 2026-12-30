import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A

// One device, network or VPN: its icon, filled in while it's connected, its name and how it's doing.
Rectangle {
    id: row
    // { path, name, icon, connected, busy, failed, battery }, such as BluetoothWatcher's; nothing for a
    // moment when the list gets shorter.
    property var device
    readonly property var of: device || { path: "", name: "", icon: "", connected: false, busy: false, failed: false, battery: -1 }
    property color accent: "#0a84ff"
    property string detail
    // A small icon after the name, such as a lock.
    property string mark
    property string fallbackIcon: "network-bluetooth"
    // Offers to forget the device while the pointer is on the row. It asks once more before doing it.
    property bool canForget: false
    property bool confirming: false
    readonly property alias hovered: hover.hovered
    signal clicked()
    signal forgotten()
    onOfChanged: if (of.path !== lastPath) { lastPath = of.path; confirming = false }
    property string lastPath

    height: 40
    radius: 10
    color: hovered ? palette.button : "transparent"
    HoverHandler {
        id: hover
        onHoveredChanged: if (!hovered) row.confirming = false
    }
    MouseArea {
        anchors.fill: parent
        onClicked: row.clicked()
    }
    Rectangle {
        id: badge
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        radius: 14
        color: row.of.connected ? row.accent : Qt.alpha(palette.windowText, 0.14)
        Behavior on color { ColorAnimation { duration: Motion.ms(160) } }
        SequentialAnimation on opacity {
            running: row.of.busy && !Motion.reduced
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
            fallback: row.fallbackIcon
            color: row.of.connected ? A.textOn(row.accent) : palette.windowText
            isMask: true
        }
    }
    Text {
        id: title
        anchors.left: badge.right
        anchors.leftMargin: 10
        width: Math.min(implicitWidth, state.x - x - 8 - (sign.visible ? 18 : 0))
        anchors.verticalCenter: parent.verticalCenter
        text: row.of.name
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: palette.windowText
        font.pixelSize: 13
        font.weight: row.of.connected ? Font.DemiBold : Font.Normal
    }
    Kirigami.Icon {
        id: sign
        visible: row.mark !== ""
        anchors.left: title.right
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 12
        source: row.mark
        color: palette.placeholderText
        isMask: true
    }
    Text {
        id: state
        objectName: "rowState"
        anchors.right: forget.visible ? forget.left : parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: row.detail
        color: row.of.failed || (row.of.connected && row.of.battery >= 0 && row.of.battery <= 15) ? "#ff6b6b" : palette.placeholderText
        font.pixelSize: 12
        font.features: { "tnum": 1 }
    }
    Rectangle {
        id: forget
        objectName: "rowForget"
        visible: row.canForget && row.hovered && !row.of.busy
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: row.confirming ? sure.implicitWidth + 20 : 26
        height: 26
        radius: 13
        color: row.confirming ? "#ff453a" : forgetArea.containsMouse ? palette.mid : "transparent"
        Kirigami.Icon {
            visible: !row.confirming
            anchors.centerIn: parent
            width: 14
            height: 14
            source: "edit-delete-symbolic"
            color: palette.windowText
            isMask: true
        }
        Text {
            id: sure
            visible: row.confirming
            anchors.centerIn: parent
            text: "Forget?"
            color: "#ffffff"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: forgetArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                if (!row.confirming) {
                    row.confirming = true
                    return
                }
                row.confirming = false
                row.forgotten()
            }
        }
    }
}
