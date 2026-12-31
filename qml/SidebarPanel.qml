import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "sidebar.js" as S

// What a sidebar looks like and holds: the island's outline turned to the side of the screen, with the
// parts one below the other. It fills its window, which is as tall as the room there is.
FocusScope {
    id: panel
    property string side: "right"
    // The island, for its look and for what the parts show.
    required property var island
    // SidebarHubs.all: what stands behind some of the parts, by id.
    property var hubs: ({})
    // S.parse's list.
    property var parts: []
    property int cardWidth: 380
    property bool open: false
    property bool pinned: false
    property date now: new Date()
    signal closeRequested()
    // It has folded away.
    signal closed()
    signal pinRequested()
    signal settingsRequested()
    // The quick buttons open the island's panel on one of its tabs.
    signal tabRequested(string tab)
    // Something to type in was pressed.
    signal typingWanted()

    readonly property var shown: parts.filter(p => p.on && has(p.id))
    // Off, or without what it shows.
    function has(id) {
        return id === "quick" ? island.systemControls : id === "notifications" ? !!island.history && island.history.settings.save === true
             : id === "todo" ? !!island.todos : id === "timer" ? !!island.timer : S.entry(id).sides ? !!hubs[id] : true
    }
    // Opened to type: into the first part, if it's one to type in.
    function begin() {
        const first = stack.count ? stack.itemAt(0).item : null
        if (first && first.take)
            first.take()
    }
    // Something in it opened a window of its own, which is where one looks next.
    function leave() { if (!pinned) closeRequested() }

    // Prefs.style.look: the island itself is no pill while it's part of the top bar.
    property string look: "notch"
    readonly property var theme: island.theme
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.dark: theme.dark
    palette.mid: theme.mid
    palette.base: theme.base
    palette.alternateBase: theme.alternateBase
    palette.button: theme.button
    palette.brightText: theme.brightText
    palette.accent: island.palette.accent
    palette.highlightedText: island.palette.highlightedText

    readonly property int padding: 18
    readonly property real ear: look === "notch" ? Math.min(island.earSize, width / 2) : 0
    readonly property real gap: Math.max(S.GAP, ear)
    readonly property real most: Math.max(0, height - 2 * gap)
    // As tall as its parts, up to the room there is; then they scroll.
    property real cardHeight: Math.min(most, flick.y + flick.contentHeight + padding - 6)
    Behavior on cardHeight { enabled: panel.grown === 1 && panel.open; NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutCubic } }

    // 0 beyond the edge, 1 open: the popups' times and spring (AddonPopup).
    property real grown: 0
    NumberAnimation {
        id: grow
        target: panel
        property: "grown"
        easing.overshoot: 1.2
        onFinished: if (!panel.open) panel.closed()
    }
    onOpenChanged: {
        grow.stop()
        grow.to = open ? 1 : 0
        grow.duration = Motion.ms(open ? 420 : 260)
        grow.easing.type = open ? Easing.OutBack : Easing.InCubic
        grow.start()
    }
    readonly property var box: S.outline({ side: side, look: look, room: width, width: cardWidth, height: cardHeight, top: gap, grown: grown })
    readonly property real corner: look === "rect" ? L.RECT_RADIUS : 22
    // For InputRegion.
    readonly property var shape: ({ rect: Qt.rect(box.x, box.y, box.w, box.h), radius: outline.r, topRadius: outline.topR, ear: outline.ear, side: side })
    // A file over it isn't told as the pointer.
    readonly property bool hovered: hover.hovered || dragged.containsDrag || (!!hubs.image && hubs.image.dropping)

    focus: true
    Keys.onEscapePressed: closeRequested()

    // Drawn hanging from the top, as the island is, then turned.
    NotchShape {
        id: outline
        objectName: "sidebarShape"
        width: panel.box.h
        height: panel.box.w
        x: panel.box.x + (panel.box.w - width) / 2
        y: panel.box.y + (panel.box.h - height) / 2
        rotation: panel.side === "left" ? -90 : 90
        visible: height > 0.5
        r: Math.min(panel.corner, height / 2)
        ear: Math.min(panel.ear, height / 2)
        topR: panel.look === "pill" ? r : 0
        fill: Qt.rgba(palette.window.r, palette.window.g, palette.window.b, panel.island.fillOpacity)
        edged: panel.island.lightLook
        edge: Qt.rgba(0, 0, 0, 0.14)
    }
    Item {
        id: card
        objectName: "sidebarCard"
        // It comes along with the inner edge.
        x: panel.side === "left" ? panel.box.x + panel.box.w - width : panel.box.x
        y: panel.box.y
        width: panel.cardWidth
        height: panel.box.h
        HoverHandler { id: hover }
        DropArea {
            id: dragged
            anchors.fill: parent
            enabled: !!panel.hubs.image
            // Takes nothing: the part does.
            onDropped: drop => drop.accepted = false
        }

        Text {
            id: today
            x: panel.padding
            anchors.verticalCenter: buttons.verticalCenter
            text: Qt.formatDate(panel.now, "dddd, d MMMM")
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Row {
            id: buttons
            anchors.right: parent.right
            anchors.rightMargin: panel.padding - 6
            y: 10
            spacing: 2
            ControlButton {
                objectName: "sidebarPin"
                iconName: panel.pinned ? "window-unpin" : "window-pin"
                iconSize: 15
                iconColor: panel.pinned ? palette.accent : palette.windowText
                toolTip: panel.pinned ? "Let it close by itself" : "Keep it open"
                onClicked: panel.pinRequested()
            }
            ControlButton {
                objectName: "sidebarSettings"
                iconName: "configure"
                iconSize: 15
                toolTip: "Choose what's in it"
                onClicked: {
                    panel.leave()
                    panel.settingsRequested()
                }
            }
        }

        Flickable {
            id: flick
            objectName: "sidebarFlick"
            y: buttons.y + buttons.height + 8
            width: parent.width
            readonly property real room: parent.height - y
            height: room - (interactive ? 10 : 0)
            contentHeight: column.implicitHeight + 6
            interactive: contentHeight > room + 1
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            QQC.ScrollBar.vertical: SlimScrollBar {}

            Column {
                id: column
                // Room for a ring around the first and the last one.
                y: 4
                x: panel.padding
                width: parent.width - 2 * x
                spacing: 14
                Repeater {
                    id: stack
                    // By id, so a changed option doesn't build them all again.
                    readonly property string wanted: panel.shown.map(p => p.id).join(" ")
                    model: wanted ? wanted.split(" ") : []
                    delegate: Column {
                        id: part
                        required property string modelData
                        required property int index
                        readonly property var options: (panel.parts.find(p => p.id === modelData) || { options: S.entry(modelData).options }).options
                        objectName: "part-" + modelData
                        width: column.width
                        spacing: column.spacing
                        Rectangle {
                            visible: part.index > 0
                            width: parent.width
                            height: 1
                            color: Qt.alpha(palette.windowText, 0.08)
                        }
                        readonly property alias item: holder.item
                        Loader {
                            id: holder
                            width: parent.width
                            property var options: part.options
                            sourceComponent: ({ quick: quick, notifications: notifications, calendar: calendar, todo: todo, timer: timer, assistant: talk, translate: translate, dictation: dictation, image: image })[part.modelData]
                        }
                    }
                }
                Column {
                    objectName: "sidebarEmpty"
                    visible: panel.shown.length === 0
                    width: parent.width
                    spacing: 12
                    bottomPadding: 6
                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "Nothing is turned on for this side."
                        color: palette.placeholderText
                        font.pixelSize: 13
                    }
                    Pill {
                        height: 30
                        text: "Choose what's in it"
                        onClicked: {
                            panel.leave()
                            panel.settingsRequested()
                        }
                    }
                }
            }
        }
        UndoBar {
            id: undoBar
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
        }
    }

    // Tab can go to something further down.
    readonly property Item at: Window.activeFocusItem
    onAtChanged: {
        for (let up = at ? at.parent : null; up && up !== panel; up = up.parent) {
            if (up.contentY === undefined)
                continue
            const y = at.mapToItem(up.contentItem, 0, 0).y
            const to = y - 12 < up.contentY ? y - 12 : Math.max(up.contentY, y + at.height + 12 - up.height)
            up.contentY = Math.max(0, Math.min(to, up.contentHeight - up.height))
        }
    }

    Component {
        id: quick
        Item {
            implicitHeight: 30
            Loader {
                id: buttonRow
                anchors.horizontalCenter: parent.horizontalCenter
                // Not by name: it needs the island's C++ side, which the tests don't have.
                Component.onCompleted: setSource("QuickButtons.qml", {
                    hidden: Qt.binding(() => options.hidden), devices: Qt.binding(() => panel.island.btDevices), network: Qt.binding(() => panel.island.network),
                    tabs: Qt.binding(() => ["mixer", "network", "bluetooth"].filter(k => !panel.island.tabsOff.includes(k) && (k === "mixer" || panel.island[k] && panel.island[k].available)))
                })
                Connections {
                    target: buttonRow.item
                    ignoreUnknownSignals: true
                    function onTabRequested(tab) {
                        panel.leave()
                        panel.tabRequested(tab)
                    }
                }
            }
        }
    }
    Component {
        id: notifications
        NotificationsTab {
            implicitHeight: Math.min(fitHeight, options.height)
            groups: panel.island.history.groups
            lastSeen: panel.island.history.lastSeen
            onOpenRequested: (id, entry, origin) => {
                panel.island.history.markSeen(id)
                if (entry) {
                    panel.leave()
                    panel.island.notificationClicked(entry, origin)
                }
            }
            onRemoveRequested: id => panel.island.history.remove(id)
            onClearRequested: panel.island.history.clear()
            // Looked at, as when leaving the panel's tab.
            Component.onDestruction: panel.island.notificationsLeft()
        }
    }
    Component {
        id: calendar
        Column {
            spacing: 16
            MonthCalendar {
                id: month
                width: parent.width
                calendar: panel.island.calendar
                holidays: panel.island.holidays
                observances: panel.island.observances
                onDayPicked: day => next.day = day
            }
            UpNext {
                id: next
                objectName: "sidebarNext"
                // Without it, it's still there for a day that's picked.
                visible: options.next || day !== null
                width: parent.width
                calendar: panel.island.calendar
                holidays: panel.island.holidays
                observances: panel.island.observances
                showJoin: panel.island.glances.meetings !== false
                hour12: panel.island.hour12
                onDayCleared: {
                    day = null
                    month.selected = null
                }
                onLinkRequested: url => {
                    panel.leave()
                    panel.island.linkRequested(url)
                }
            }
        }
    }
    Component {
        id: todo
        TodoTab {
            implicitHeight: Math.min(fitHeight, options.height)
            store: panel.island.todos
            undo: undoBar
            tabStop: true
            hour12: panel.island.hour12
            now: panel.now
            onOpened: panel.leave()
            onTypingWanted: panel.typingWanted()
        }
    }
    Component {
        id: talk
        AssistantPart {
            hub: panel.hubs.assistant
            Component.onCompleted: hub = hub
            claudeIcon: panel.island.claudeIcon
            tallest: options.height
            onCopyRequested: text => panel.island.copyRequested(text)
            onLinkRequested: url => {
                panel.leave()
                panel.island.linkRequested(url)
            }
            onSettingsRequested: {
                panel.leave()
                panel.settingsRequested()
            }
            onTypingWanted: panel.typingWanted()
        }
    }
    // Turned off while it's open, a part can lose what stands behind it a moment before it goes itself: each
    // holds on to its own (hub = hub ends the binding).
    // To the translator, where it's looked at before it's sent.
    function passOn(text) {
        hubs.translate.take(text)
        for (let i = 0; i < stack.count; ++i)
            if (stack.itemAt(i).modelData === "translate")
                bringUp(stack.itemAt(i))
    }
    function bringUp(item) { flick.contentY = Math.max(0, Math.min(item.y - 8, flick.contentHeight - flick.height)) }
    Component {
        id: translate
        TranslatorPart {
            hub: panel.hubs.translate
            Component.onCompleted: hub = hub
            onCopyRequested: text => panel.island.copyRequested(text)
            onSettingsRequested: {
                panel.leave()
                panel.settingsRequested()
            }
            onTypingWanted: panel.typingWanted()
        }
    }
    Component {
        id: dictation
        DictationPart {
            hub: panel.hubs.dictation
            Component.onCompleted: hub = hub
            translates: !!panel.hubs.translate
            onCopyRequested: text => panel.island.copyRequested(text)
            onTranslateRequested: text => panel.passOn(text)
            onTypingWanted: panel.typingWanted()
        }
    }
    Component {
        id: image
        ImageTextPart {
            hub: panel.hubs.image
            Component.onCompleted: hub = hub
            translates: !!panel.hubs.translate
            onCopyRequested: text => panel.island.copyRequested(text)
            onTranslateRequested: text => panel.passOn(text)
            onTypingWanted: panel.typingWanted()
        }
    }
    Component {
        id: timer
        TimerCard {
            timer: panel.island.timer
            hour12: panel.island.hour12
        }
    }
}
