import QtQuick
import "catholic.js" as C

// The Rosary tab: the five decades as beads on the left, the prayer being said on the right.
Item {
    id: tab

    // A RosaryModel.
    required property var rosary
    readonly property var step: rosary.current
    readonly property var words: C.LABELS[rosary.language] || C.LABELS.en
    readonly property var sets: (C.MYSTERIES[rosary.language] || C.MYSTERIES.en)

    Component.onCompleted: if (!rosary.praying) rosary.refresh()

    component Pill: Rectangle {
        id: pill
        property string text
        property bool lit: false
        signal clicked()
        width: pillText.implicitWidth + 28
        height: 32
        radius: 16
        color: lit ? palette.accent : pillArea.containsMouse ? palette.button : palette.alternateBase
        Behavior on color { ColorAnimation { duration: 150 } }
        opacity: enabled ? 1 : 0.4
        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.text
            color: pill.lit ? "#ffffff" : palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }

    Column {
        id: beads
        width: 230
        spacing: 12

        Repeater {
            model: 4
            delegate: Item {
                id: choice
                required property int index
                readonly property string key: C.SET_KEYS[index]
                readonly property bool chosen: tab.rosary.set === key
                objectName: "rosarySet-" + key
                width: beads.width
                height: 18
                Text {
                    text: tab.sets[choice.key].name
                    color: choice.chosen ? palette.accent : choiceArea.containsMouse ? palette.windowText : palette.placeholderText
                    Behavior on color { ColorAnimation { duration: 150 } }
                    font.pixelSize: 13
                    font.weight: choice.chosen ? Font.DemiBold : Font.Normal
                }
                Text {
                    anchors.right: parent.right
                    visible: tab.rosary.daySet === choice.key
                    text: tab.words.today
                    color: palette.placeholderText
                    font.pixelSize: 11
                }
                MouseArea {
                    id: choiceArea
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: tab.rosary.pick(choice.key)
                }
            }
        }

        Item { width: 1; height: 4 }

        Repeater {
            model: 5
            delegate: Row {
                id: decade
                required property int index
                readonly property bool active: tab.step.decade === index
                readonly property int done: C.beadsDone(tab.step.index, index)
                objectName: "rosaryDecade-" + index
                height: 16
                spacing: 7
                Text {
                    width: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: decade.index + 1
                    color: decade.active ? palette.accent : palette.placeholderText
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                Repeater {
                    model: 10
                    delegate: Rectangle {
                        required property int index
                        readonly property bool now: decade.active && tab.step.prayer === "hail" && index === decade.done - 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: now ? 14 : 10
                        height: width
                        radius: width / 2
                        color: index < decade.done ? palette.accent : palette.button
                        border.width: now ? 2 : 0
                        border.color: palette.windowText
                    }
                }
            }
        }
    }

    Item {
        anchors.left: beads.right
        anchors.leftMargin: 34
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        Column {
            id: heading
            width: parent.width
            spacing: 4
            Text {
                objectName: "rosaryMystery"
                width: parent.width
                elide: Text.ElideRight
                text: tab.step.mystery ? tab.step.mystery : tab.step.setName
                color: palette.accent
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
            Text {
                text: tab.step.verse || " "
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Row {
                spacing: 10
                topPadding: 8
                Text {
                    id: prayerTitle
                    objectName: "rosaryPrayer"
                    text: tab.step.title
                    color: palette.windowText
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                Text {
                    objectName: "rosaryCount"
                    anchors.baseline: prayerTitle.baseline
                    visible: tab.step.of > 1
                    text: tab.step.n + " / " + tab.step.of
                    color: palette.placeholderText
                    font.pixelSize: 15
                    font.features: { "tnum": 1 }
                }
            }
        }

        Text {
            objectName: "rosaryText"
            anchors.top: heading.bottom
            anchors.topMargin: 12
            anchors.bottom: buttons.top
            anchors.bottomMargin: 12
            width: parent.width
            text: tab.step.text
            wrapMode: Text.Wrap
            color: palette.windowText
            lineHeight: 1.15
            // The Creed is long: it shrinks to fit rather than being cut.
            font.pixelSize: 16
            minimumPixelSize: 11
            fontSizeMode: Text.Fit
        }

        Row {
            id: buttons
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            spacing: 8
            Pill {
                objectName: "rosaryRestart"
                visible: tab.rosary.praying
                text: tab.words.restart
                onClicked: tab.rosary.restart()
            }
            Pill {
                objectName: "rosaryBack"
                enabled: tab.rosary.praying
                text: tab.words.back
                onClicked: tab.rosary.back()
            }
            Pill {
                objectName: "rosaryNext"
                lit: true
                text: tab.rosary.atEnd ? tab.words.done : tab.words.next
                onClicked: tab.rosary.forward()
            }
        }
    }
}
