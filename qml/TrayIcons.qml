import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "addons.js" as A

// The apps' tray icons: a click opens the app, right-click its menu, middle-click and the wheel do
// what the app does with them (play or pause, volume).
Row {
    id: tray
    // TrayHost.
    property var host: null
    property var options: A.entry("tray").options
    // Never past the edges of a low block.
    readonly property int iconSize: Math.min(options.size, height > 0 ? height - 2 : options.size)
    readonly property var shown: host ? A.trayShown(host.items, options) : []
    spacing: 4

    Repeater {
        model: tray.shown
        delegate: Item {
            id: cell
            required property var modelData
            objectName: "trayIcon-" + A.trayId(modelData)
            width: tray.iconSize + 6
            height: tray.height

            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: Math.min(width, parent.height)
                radius: 6
                color: palette.windowText
                opacity: area.pressed ? 0.2 : area.containsMouse ? 0.12 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: tray.iconSize
                height: tray.iconSize
                scale: hop.value
                Hop { id: hop; pointed: area.containsMouse; pressed: area.pressed; high: 1.14; low: 0.9 }
                source: cell.modelData.iconName || cell.modelData.icon || "application-x-executable"
                fallback: "application-x-executable"
                // One-colour icons take the island's text colour; the others keep their own.
                isMask: cell.modelData.glyph === true || /-symbolic$/.test(cell.modelData.iconName || "")
                color: palette.windowText
            }
            // The app wants attention.
            Rectangle {
                visible: cell.modelData.status === "NeedsAttention"
                anchors.right: parent.right
                y: (parent.height - tray.iconSize) / 2 - 2
                width: 6
                height: 6
                radius: 3
                color: "#ff9f0a"
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: mouse => {
                    const at = cell.mapToItem(null, 0, cell.height)
                    const key = cell.modelData.key
                    if (mouse.button === Qt.RightButton)
                        tray.host.openMenu(key, cell.Window.window, at)
                    else if (mouse.button === Qt.MiddleButton)
                        tray.host.secondaryActivate(key, cell.Window.window, at)
                    else
                        tray.host.activate(key, cell.Window.window, at)
                }
                onWheel: wheel => tray.host.scroll(cell.modelData.key, wheel.angleDelta.y)
            }
            QQC.ToolTip.visible: area.containsMouse && !area.pressed
            QQC.ToolTip.text: A.trayName(modelData)
            QQC.ToolTip.delay: 500
        }
    }
}
