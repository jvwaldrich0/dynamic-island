import QtQuick

// The layouts in the island while a window is held over it. KWin has the pointer during a drag, so
// what's under it comes from Tiling, not from hovering.
Item {
    id: choices
    property var tiling: null
    property bool shown: false
    // Still growing or shrinking: nothing may stick out of the island.
    clip: true
    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.ms(choices.shown ? 200 : 110) } }

    Item {
        width: choices.tiling ? choices.tiling.grid.w : 0
        height: choices.tiling ? choices.tiling.grid.h : 0
        anchors.horizontalCenter: parent.horizontalCenter

        Repeater {
            model: choices.visible && choices.tiling ? choices.tiling.layouts.length : 0
            Item {
                id: card
                required property int index
                objectName: "tileChoice" + index
                readonly property var place: choices.tiling.grid.cards[index] || { x: 0, y: 0, w: 0, h: 0 }
                readonly property bool current: choices.tiling.picked.layout === index
                x: place.x
                y: place.y
                width: place.w
                height: place.h
                scale: current ? 1.05 : 1
                Behavior on scale { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutBack } }

                // One after the other, as the island opens around them.
                property real arrived: 0
                opacity: arrived
                transform: Translate { y: -14 * (1 - card.arrived) }
                SequentialAnimation {
                    running: true
                    PauseAnimation { duration: Motion.ms(60 + 28 * card.index) }
                    NumberAnimation { target: card; property: "arrived"; to: 1; duration: Motion.ms(260); easing.type: Easing.OutCubic }
                }

                // The one in use on this screen.
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -5
                    radius: 10
                    color: Qt.alpha(palette.windowText, card.current ? 0.1 : 0)
                    border.color: palette.accent
                    border.width: choices.tiling.usedIndex === card.index ? 1.5 : 0
                    Behavior on color { ColorAnimation { duration: Motion.ms(140) } }
                }
                LayoutThumb {
                    anchors.fill: parent
                    tiles: choices.tiling.layouts[card.index] ? choices.tiling.layouts[card.index].tiles : []
                    lit: card.current ? choices.tiling.chosen : []
                    accent: palette.accent
                    ink: palette.windowText
                }
            }
        }
    }
}
