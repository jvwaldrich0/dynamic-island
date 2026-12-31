import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "chat.js" as C

// The floating window of a Conversation: its questions and answers, and a line to go on asking.
FocusScope {
    id: card
    required property var talk
    // Island's colours, and how opaque it is.
    property var theme: null
    property string claudeIcon: ""
    property color accent: "#0a84ff"
    property color accentInk: "#ffffff"
    property real fillOpacity: 1
    property real radius: 24
    property real topRadius: radius
    property real mostHeight: 520
    // The frame grows and shrinks around its content, which stays laid out as wide as it will be.
    property real fullWidth: 600
    property real contentOpacity: 1
    signal copyRequested(string text)
    signal linkRequested(string url)
    // By how much its bar is dragged, in this item's units.
    signal dragged(real dx, real dy)
    // Pressed anywhere, a button included.
    signal pressed()

    readonly property int head: 50
    readonly property int foot: 62
    readonly property real fitHeight: Math.min(mostHeight, head + Math.max(40, list.turnsHeight) + 8 + foot)

    palette.window: theme ? theme.window : "#000000"
    palette.windowText: theme ? theme.windowText : "#ffffff"
    palette.text: theme ? theme.text : "#e5e9f0"
    palette.placeholderText: theme ? theme.placeholderText : "#9aa3ad"
    palette.mid: theme ? theme.mid : "#8a929c"
    palette.base: theme ? theme.base : "#141414"
    palette.alternateBase: theme ? theme.alternateBase : "#1c1c1c"
    palette.button: theme ? theme.button : "#262626"
    palette.dark: theme ? theme.dark : "#333333"
    palette.accent: accent
    palette.highlightedText: accentInk
    palette.link: Qt.lighter(accent, theme && theme.light ? 1 : 1.3)

    function focusInput() { input.take() }

    NotchShape {
        anchors.fill: parent
        r: Math.min(card.radius, height / 2)
        topR: Math.min(card.topRadius, height / 2)
        fill: Qt.alpha(card.palette.window, card.fillOpacity)
        edged: true
        edge: Qt.alpha(card.palette.windowText, 0.12)
    }
    // Presses and the wheel stop here.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    Keys.onEscapePressed: talk.minimise()

    Item {
        anchors.fill: parent
        clip: true
        opacity: card.contentOpacity
        visible: opacity > 0

        Item {
            id: content
            anchors.horizontalCenter: parent.horizontalCenter
            width: card.fullWidth
            height: parent.height

            Item {
                id: bar
                width: parent.width
                height: card.head
                MouseArea {
                    id: handle
                    objectName: "chatHandle"
                    anchors.fill: parent
                    property point from
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: mouse => from = Qt.point(mouse.x, mouse.y)
                    // The bar moves along, so this is always how far the pointer has got ahead of it.
                    onPositionChanged: mouse => card.dragged(mouse.x - from.x, mouse.y - from.y)
                }
                Sparkle {
                    id: star
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    busy: card.talk.busy
                    icon: card.claudeIcon
                }
                Text {
                    objectName: "chatModel"
                    anchors.left: star.right
                    anchors.leftMargin: 11
                    anchors.verticalCenter: parent.verticalCenter
                    text: C.modelName(card.talk.source ? card.talk.source.model : "")
                    color: palette.windowText
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    BarButton {
                        objectName: "chatPin"
                        iconName: "window-pin"
                        hint: card.talk.pinned ? "Unpin: it goes into the island when you pick another window" : "Pin: it stays in front of the other windows"
                        iconColor: card.talk.pinned ? palette.accent : palette.windowText
                        rotation: card.talk.pinned ? 0 : 35
                        Behavior on rotation { NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                        onClicked: card.talk.pinned = !card.talk.pinned
                    }
                    BarButton {
                        objectName: "chatMinimise"
                        iconName: "window-minimize"
                        hint: "Into the island"
                        onClicked: card.talk.minimise()
                    }
                    BarButton {
                        objectName: "chatClose"
                        iconName: "window-close"
                        hint: "Close and forget this conversation"
                        onClicked: card.talk.close()
                    }
                }
            }

            ChatList {
                id: list
                y: card.head
                width: parent.width
                height: Math.max(0, parent.height - card.head - card.foot)
                room: card.fitHeight - card.head - card.foot
                talk: card.talk
                claudeIcon: card.claudeIcon
                onCopyRequested: text => card.copyRequested(text)
                onLinkRequested: url => card.linkRequested(url)
                onTyped: text => input.add(text)
            }

            ChatInput {
                id: input
                x: 14
                width: parent.width - 28
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                focus: true
                talk: card.talk
                placeholder: "Ask something else"
                onAsked: list.follow = true
            }
        }
    }

    // Over everything, to see every press without taking any.
    Item {
        anchors.fill: parent
        PointHandler {
            acceptedButtons: Qt.AllButtons
            onActiveChanged: if (active) card.pressed()
        }
    }

    component BarButton: ControlButton {
        id: button
        property string hint
        iconSize: 16
        HoverHandler { id: over }
        QQC.ToolTip.visible: over.hovered
        QQC.ToolTip.text: hint
        QQC.ToolTip.delay: 600
    }
}
