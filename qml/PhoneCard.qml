import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A

// The devices paired with KDE Connect, in its addon's popup, with what each one can be asked.
Column {
    id: card
    property var devices: []
    signal picked(string id, string action)
    spacing: 16

    Repeater {
        model: card.devices
        delegate: Column {
            id: device
            required property var modelData
            objectName: "phone-" + modelData.id
            width: card.width
            spacing: 8
            Item {
                width: parent.width
                height: 18
                opacity: device.modelData.reachable ? 1 : 0.55
                Kirigami.Icon {
                    id: icon
                    width: 16
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    source: A.phoneIcon(device.modelData.type)
                    color: palette.windowText
                    isMask: true
                }
                Text {
                    anchors.left: icon.right
                    anchors.leftMargin: 8
                    anchors.right: state.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: device.modelData.name
                    elide: Text.ElideRight
                    color: palette.windowText
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Text {
                    id: state
                    objectName: "phoneState"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: A.phoneState(device.modelData)
                    color: palette.placeholderText
                    font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
            }
            Flow {
                width: parent.width
                spacing: 6
                visible: device.modelData.actions.length > 0
                Repeater {
                    model: A.PHONE_ACTIONS.filter(a => device.modelData.actions.includes(a.key))
                    delegate: Rectangle {
                        id: button
                        required property var modelData
                        objectName: "phoneAction-" + modelData.key
                        width: words.implicitWidth + 24
                        height: 28
                        radius: 14
                        color: area.containsMouse ? palette.mid : palette.button
                        Behavior on color { ColorAnimation { duration: 150 } }
                        scale: hop.value
                        Hop { id: hop; pointed: area.containsMouse; pressed: area.pressed; high: 1.04; low: 0.95 }
                        Text {
                            id: words
                            anchors.centerIn: parent
                            text: button.modelData.label
                            color: palette.windowText
                            font.pixelSize: 12
                        }
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: card.picked(device.modelData.id, button.modelData.key)
                        }
                    }
                }
            }
        }
    }
}
