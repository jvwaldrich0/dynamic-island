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
    readonly property real fitHeight: Math.min(mostHeight, head + Math.max(40, turns.height) + 8 + foot)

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

    function focusInput() { input.forceActiveFocus() }
    function send() {
        if (!input.text.trim())
            return
        const text = input.text
        input.clear()
        list.follow = true
        talk.ask(text)
    }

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

            Flickable {
                id: list
                objectName: "chatList"
                // Stays at the end while an answer grows, unless scrolled up to read.
                property bool follow: true
                y: card.head
                width: parent.width
                height: Math.max(0, parent.height - card.head - card.foot)
                contentHeight: turns.height + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                // The mouse marks text; the wheel and the bar scroll.
                acceptedButtons: Qt.NoButton
                // By the height it's growing to, or the top would leave for a moment.
                readonly property real end: Math.max(0, contentHeight - (card.fitHeight - card.head - card.foot))
                onEndChanged: if (follow) contentY = end
                onMovementEnded: follow = contentY >= end - 24
                onContentYChanged: if (scroll.pressed) follow = contentY >= end - 24
                QQC.ScrollBar.vertical: QQC.ScrollBar { id: scroll; policy: list.end > 1 ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }

                Column {
                    id: turns
                    x: 20
                    width: list.width - 40
                    spacing: 18
                    Repeater {
                        model: card.talk.turns
                        ChatTurn {
                            required property var model
                            width: turns.width
                            question: model.question
                            answer: model.answer
                            commands: model.commands
                            claudeIcon: card.claudeIcon
                            trustable: !card.talk.spoken
                            onAllowed: (id, yes, all) => card.talk.allow(id, yes, all)
                            progress: model.state
                            problem: model.problem
                            stage: busy && card.talk.source ? card.talk.source.stage : ""
                            onCopyRequested: text => card.copyRequested(text)
                            onLinkRequested: url => card.linkRequested(url)
                            onRetryRequested: card.talk.retry()
                            onTyped: text => {
                                card.focusInput()
                                input.insert(input.length, text)
                            }
                        }
                    }
                }
            }

            Rectangle {
                x: 14
                width: parent.width - 28
                height: 42
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                radius: 21
                color: palette.alternateBase
                border.width: 1
                border.color: Qt.alpha(palette.accent, input.activeFocus ? 0.7 : 0)
                Behavior on border.color { ColorAnimation { duration: Motion.ms(160) } }
                TextInput {
                    id: input
                    objectName: "chatInput"
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.right: go.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    focus: true
                    clip: true
                    color: palette.windowText
                    selectionColor: palette.accent
                    selectedTextColor: palette.highlightedText
                    font.pixelSize: 14
                    onAccepted: card.send()
                    // Not Enter alone, which may be meant for what was being typed.
                    Keys.onPressed: event => {
                        if (!(event.modifiers & Qt.ControlModifier) || (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter))
                            return
                        event.accepted = true
                        const asks = card.talk.busy ? card.talk.source.commands.find(c => c.state === "asks") : null
                        if (asks)
                            card.talk.allow(asks.id, true, false)
                    }
                    Text {
                        visible: !input.text && !input.preeditText
                        text: "Ask something else"
                        color: palette.placeholderText
                        font: input.font
                    }
                    HoverHandler { cursorShape: Qt.IBeamCursor }
                }
                // Sends what's typed, or stops the answer being written.
                Rectangle {
                    id: go
                    objectName: "chatGo"
                    readonly property bool stops: card.talk.busy && !input.text.trim()
                    readonly property bool ready: stops || input.text.trim() !== ""
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: 15
                    color: ready ? palette.accent : palette.button
                    scale: goArea.pressed ? 0.86 : ready ? 1 : 0.9
                    Behavior on color { ColorAnimation { duration: Motion.ms(180) } }
                    Behavior on scale { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutBack } }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: go.stops ? "media-playback-stop" : "go-up"
                        color: go.ready ? palette.highlightedText : palette.placeholderText
                        isMask: true
                    }
                    MouseArea {
                        id: goArea
                        anchors.fill: parent
                        enabled: go.ready
                        cursorShape: Qt.PointingHandCursor
                        onClicked: go.stops ? card.talk.stop() : card.send()
                    }
                }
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
