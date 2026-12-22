import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A

// How bright each screen is and how warm Night Light makes them: one of the two in an addon's popup,
// or both side by side in the panel's Screens tab.
Row {
    id: card
    // ScreenBrightness and NightLight; null leaves that part out.
    property var screens: null
    property var night: null
    property color accent: "#0a84ff"
    property bool hour12: false
    // A slider is held: whatever this is in stays open, even with the pointer gone from it.
    property int held: 0
    readonly property bool typing: held > 0
    readonly property bool both: screens !== null && night !== null
    readonly property real partWidth: both ? (width - spacing) / 2 : width
    spacing: 40
    Component.onCompleted: {
        if (screens)
            screens.refresh()
        if (night)
            night.refresh()
    }

    component Title: Text {
        anchors.verticalCenter: parent.verticalCenter
        color: palette.windowText
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }
    component Hint: Text {
        width: parent.width
        wrapMode: Text.WordWrap
        color: palette.placeholderText
        font.pixelSize: 12
    }
    component Amount: Text {
        color: palette.placeholderText
        font.pixelSize: 12
        font.features: { "tnum": 1 }
    }
    component Level: Row {
        id: level
        property string icon
        property alias slider: bar
        width: parent.width
        spacing: 12
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: level.icon
            color: palette.windowText
            isMask: true
        }
        VolumeSlider {
            id: bar
            width: parent.width - 28
            onHeldChanged: card.held += held ? 1 : -1
        }
    }

    Column {
        visible: card.screens !== null
        width: card.partWidth
        spacing: 10
        readonly property var displays: card.screens ? card.screens.displays : []
        Item {
            width: parent.width
            height: 24
            Title { text: "Brightness" }
        }
        Repeater {
            // By count: a slider stays under the pointer while its number changes.
            model: parent.displays.length
            delegate: Column {
                id: screen
                required property int index
                readonly property var of: card.screens.displays[index] || { id: "", name: "", internal: false, percent: -1 }
                objectName: "screen-" + of.id
                width: parent.width
                spacing: 2
                Item {
                    width: parent.width
                    height: 18
                    Text {
                        width: parent.width - amount.width - 8
                        elide: Text.ElideRight
                        text: screen.of.name
                        color: palette.windowText
                        font.pixelSize: 12
                    }
                    Amount {
                        id: amount
                        objectName: "screenPercent"
                        anchors.right: parent.right
                        text: screen.of.percent < 0 ? "No answer" : screen.of.percent + "%"
                    }
                }
                Level {
                    icon: screen.of.internal ? "computer-laptop-symbolic" : "video-display-symbolic"
                    slider.objectName: "screenSlider"
                    slider.enabled: screen.of.percent >= 0
                    slider.fill: card.accent
                    slider.value: Math.max(0, screen.of.percent) / 100
                    slider.onMoved: v => card.screens.setPercent(screen.of.id, Math.round(v * 100))
                }
            }
        }
        Hint {
            objectName: "screensHint"
            visible: text !== ""
            text: A.screensMissing(card.screens)
        }
    }
    Column {
        visible: card.night !== null
        width: card.partWidth
        spacing: 10
        Item {
            width: parent.width
            height: 24
            Title { text: "Night Light" }
            SlideSwitch {
                objectName: "nightSwitch"
                visible: card.night !== null && card.night.available
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                on: card.night !== null && card.night.on
                accent: card.accent
                onToggled: card.night.setOn(!card.night.on)
            }
        }
        Column {
            visible: card.night !== null && card.night.available
            width: parent.width
            spacing: 2
            Item {
                width: parent.width
                height: 18
                Text {
                    objectName: "nightState"
                    text: A.nightState(card.night, card.hour12)
                    color: palette.windowText
                    font.pixelSize: 12
                }
                Amount {
                    objectName: "nightWarmth"
                    anchors.right: parent.right
                    text: card.night ? card.night.warmth + "%" : ""
                }
            }
            Level {
                icon: "redshift-status-on"
                slider.objectName: "nightSlider"
                slider.fill: "#ff9f0a"
                slider.dimmed: card.night !== null && !card.night.on
                slider.value: card.night ? card.night.warmth / 100 : 0
                slider.onMoved: v => card.night.setWarmth(Math.round(v * 100))
            }
        }
        Hint {
            visible: card.night !== null && !card.night.available
            text: "KWin can't change this screen's colours."
        }
    }
}
