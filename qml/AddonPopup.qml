import QtQuick
import "addons.js" as A
import "logic.js" as L

// What a click on an addon opens, below its block: a card of its own, or one of the panel's tabs. It
// floats, so the blocks and the island stay where they are.
Item {
    id: popup
    // AddonBar, which holds the sources.
    required property var bar
    property bool open: false
    // The addon it's for; kept while the popup fades out.
    property string addonId: ""
    readonly property var plan: A.popup(addonId) || { kind: "", w: 0, h: 0 }
    // Typing a note or a search holds it open, and it needs the keyboard for that.
    readonly property bool wantsKeyboard: open && !bar.peeking && content.item !== null && content.item.wantsKeyboard === true
    readonly property bool typing: content.item !== null && content.item.typing === true
    onWantsKeyboardChanged: if (wantsKeyboard) content.item.forceActiveFocus()
    // The clicked addon's block, which it grows out of and goes back behind: { x, y, w, h }.
    property var from: ({ x: 0, y: 0, w: 0, h: 0 })
    // The middle of what was clicked.
    property real centre: 0
    // For the Global menu: which title it is, and where that starts.
    property string part: ""
    property real leftEdge: 0
    property var titles: []
    readonly property bool hovered: hover.hovered
    readonly property int padding: plan.pad || 20
    readonly property real contentW: plan.w > 0 ? plan.w : content.item ? content.item.implicitWidth : 0

    // From below the blocks to the end of the window.
    readonly property real room: bar.height - cardTop - 2 * padding - 8
    readonly property real tabH: A.popupHeight(plan, bar.popupStretch, room)

    // Its place once open. These glide only from one addon's popup to another's: a card that grows by
    // itself is already animated.
    property bool switching: false
    property real cardW: contentW + 2 * padding
    property real cardH: (plan.h > 0 ? tabH : content.item ? content.item.implicitHeight : 0) + 2 * padding
    property real cardX: Math.max(8, Math.min(bar.width - (contentW + 2 * padding) - 8, Math.round(plan.kind === "menu" ? leftEdge : centre - contentW / 2 - padding)))
    readonly property real cardTop: bar.blocksTop + bar.blockHeight + 8
    // Steps down while a notification needs its place.
    readonly property bool inTheWay: open && bar.alertRect.width > 0 && cardX < bar.alertRect.right + 8 && cardX + cardW > bar.alertRect.left - 8
    readonly property real dodge: inTheWay ? Math.max(0, bar.alertRect.bottom + 8 - cardTop) : 0
    property real stepped: dodge
    Behavior on stepped { Glide {} }
    readonly property real cardY: cardTop + stepped
    component Glide: NumberAnimation { duration: Motion.ms(420); easing.type: Easing.OutBack; easing.overshoot: 1.2 }
    Behavior on cardW { enabled: popup.switching; Glide {} }
    Behavior on cardH { enabled: popup.switching; Glide {} }
    Behavior on cardX { enabled: popup.switching; Glide {} }
    Timer {
        id: switchEnd
        interval: 450
        onTriggered: popup.switching = false
    }

    // 0 behind the block, 1 open. The island's own times and spring (see Island's width and height),
    // and like the island it folds away without one.
    property real grown: 0
    NumberAnimation {
        id: grow
        target: popup
        property: "grown"
        easing.overshoot: 1.2
    }
    onOpenChanged: {
        switching = false
        grow.stop()
        grow.to = open ? 1 : 0
        grow.duration = Motion.ms(open ? 420 : 260)
        grow.easing.type = open ? Easing.OutBack : Easing.InCubic
        grow.start()
        if (open)
            fade.restart()
    }
    function glide() {
        switching = true
        switchEnd.restart()
    }
    onAddonIdChanged: if (open) {
        glide()
        fade.restart()
    }
    onPartChanged: if (open) glide()
    function between(a, b) { return a + (b - a) * grown }

    x: between(from.x, cardX)
    y: between(from.y, cardY)
    width: Math.max(0, between(from.w, cardW))
    height: Math.max(0, between(from.h, cardH))
    readonly property real corner: Math.min(height / 2, bar.square ? L.RECT_RADIUS : between(Math.min(from.h / 2, 12), plan.corner || 22))
    readonly property var shape: ({ rect: Qt.rect(x, y, width, height), radius: corner, topRadius: corner, ear: 0 })
    visible: grown > 0
    // Behind the blocks, so it comes out from under its own.
    z: -1

    Rectangle {
        anchors.fill: parent
        radius: popup.corner
        color: Qt.rgba(palette.window.r, palette.window.g, palette.window.b, popup.bar.fillOpacity)
        border.width: popup.bar.lightLook ? 1 : 0
        border.color: Qt.rgba(0, 0, 0, 0.14)
    }
    HoverHandler {
        id: hover
        // Gone into: it's being used.
        onHoveredChanged: if (hovered) popup.bar.peeking = false
    }

    // Only what's in it is clipped: Qt's software renderer moves a clip a frame late, which would
    // square off the background's corners.
    Item {
        anchors.fill: parent
        clip: popup.grown < 1
        Loader {
            id: content
            // In place from the start, uncovered as the popup grows over it.
            x: (popup.width - width) / 2
            y: popup.padding
            width: popup.contentW
            // On the way out it's gone before the popup has folded.
            opacity: popup.open ? shown : Math.max(0, 2 * popup.grown - 1)
            property real shown: 1
            NumberAnimation { id: fade; target: content; property: "shown"; from: 0; to: 1; duration: Motion.ms(260); easing.type: Easing.OutQuad }
            // Built for each opening, so it starts on this month with no day picked.
            active: popup.visible
            focus: true
            sourceComponent: !popup.addonId ? null : ({ agenda: agendaCard, gpu: gpuCard, profile: profileCard, session: sessionCard, menu: menuCard, hours: hoursCard, phone: phoneCard, prices: pricesCard, bluetooth: bluetoothCard,
                                                             jobs: jobsCard, failures: failuresCard, disks: disksCard, store: storeCard, backup: backupCard, games: gamesCard, firewall: firewallCard, brightness: brightnessCard, nightlight: nightCard })[popup.plan.kind] || tabCard
        }
    }

    Component {
        id: tabCard
        IslandPanel {
            island: popup.bar.island
            bare: true
            tab: popup.plan.kind
            height: popup.tabH
            onCloseRequested: popup.bar.closePopup()
        }
    }
    Component {
        id: gpuCard
        GpuCard { gpu: popup.bar.gpu }
    }
    Component {
        id: profileCard
        ProfileCard {
            // Its own options: the popup's are already the next addon's while this card is leaving.
            person: A.profile(popup.bar.addonFor("profile").options, popup.bar.session)
            uptime: popup.bar.stats ? popup.bar.stats.extras().uptime : 0
        }
    }
    Component {
        id: hoursCard
        HoursCard {
            objectName: "hoursPopup"
            hours: popup.bar.hours
            now: () => popup.bar.now
            hour12: popup.bar.hour12
            onPicked: key => {
                popup.bar.closePopup()
                popup.bar.linkRequested(popup.bar.hours.link(key))
            }
        }
    }
    Component {
        id: phoneCard
        PhoneCard {
            devices: popup.bar.phones ? popup.bar.phones.devices : []
            onPicked: (id, action) => {
                // The window to choose a file takes over from here.
                if (action === "file")
                    popup.bar.closePopup()
                popup.bar.phones.run(id, action)
            }
        }
    }
    Component {
        id: pricesCard
        PricesCard {
            rows: popup.bar.prices ? popup.bar.prices.rows : []
            news: popup.bar.news
            maxHeight: popup.room
            onPicked: url => {
                popup.bar.closePopup()
                popup.bar.linkRequested(url)
            }
        }
    }
    Component {
        id: bluetoothCard
        BluetoothCard {
            source: popup.bar.bluetooth
            accent: popup.bar.accent
            maxHeight: popup.room
            onPairing: {
                popup.bar.closePopup()
                popup.bar.bluetooth.pair()
            }
        }
    }
    Component {
        id: jobsCard
        JobsCard {
            jobs: popup.bar.island ? popup.bar.island.jobs : { shown: [], count: 0, percent: 0 }
            maxHeight: popup.room
            onCancelled: job => popup.bar.island.jobCancelRequested(job)
        }
    }
    Component {
        id: failuresCard
        FailuresCard {
            failures: popup.bar.logs ? popup.bar.logs.failures : []
            now: popup.bar.now.getTime()
            maxHeight: popup.room
            onPicked: failure => {
                popup.bar.closePopup()
                popup.bar.logs.open(failure.user, failure.unit)
            }
            onCleared: {
                popup.bar.closePopup()
                popup.bar.logs.forget()
            }
        }
    }
    Component {
        id: storeCard
        StoreCard {
            now: popup.bar.store ? popup.bar.store.state : ({})
            onPicked: page => {
                if (page === "look")
                    return popup.bar.store.look()
                popup.bar.closePopup()
                popup.bar.store.open(page)
            }
        }
    }
    Component {
        id: firewallCard
        FirewallCard {
            now: popup.bar.firewall ? popup.bar.firewall.state : ({})
            asking: !!popup.bar.firewall && popup.bar.firewall.asking
            clock: popup.bar.now
            onPicked: what => {
                if (what === "on" || what === "off")
                    return popup.bar.firewall.turn(what === "on")
                if (what === "keep" || what === "undo")
                    return popup.bar.firewall[what]()
                popup.bar.closePopup()
                popup.bar.firewall.open(what)
            }
        }
    }
    Component {
        id: gamesCard
        GamesCard {
            now: popup.bar.games ? popup.bar.games.state : ({})
            clock: popup.bar.now
            at: now && clock && popup.bar.games ? popup.bar.games.clock() : 0
            onHoldPicked: on => popup.bar.games.hold(on)
            onStarted: key => {
                popup.bar.closePopup()
                popup.bar.games.start(key)
            }
            onOpened: page => {
                popup.bar.closePopup()
                popup.bar.games.open(page)
            }
        }
    }
    Component {
        id: backupCard
        BackupCard {
            now: popup.bar.backup ? popup.bar.backup.state : ({})
            clock: popup.bar.now
            hour12: popup.bar.hour12
            onPicked: page => {
                if (page === "backup" || page === "stop")
                    return popup.bar.backup[page]()
                popup.bar.closePopup()
                popup.bar.backup.open(page)
            }
        }
    }
    Component {
        id: disksCard
        DisksCard {
            disks: popup.bar.disks ? popup.bar.disks.disks : []
            maxHeight: popup.room
            // What it said may be minutes old.
            Component.onCompleted: if (popup.bar.disks) popup.bar.disks.look()
            onPicked: path => {
                popup.bar.closePopup()
                popup.bar.disks.open(path)
            }
        }
    }
    Component {
        id: brightnessCard
        LightCard {
            screens: popup.bar.screens
            accent: popup.bar.accent
        }
    }
    Component {
        id: nightCard
        LightCard {
            night: popup.bar.night
            accent: popup.bar.accent
            hour12: popup.bar.hour12
        }
    }
    Component {
        id: menuCard
        MenuCard {
            objectName: "menuCard"
            app: popup.bar.app
            part: popup.part
            titles: popup.titles
            maxHeight: popup.room
            // Still coming out: it just comes out bigger.
            onResizing: if (popup.grown > 0.3) popup.glide()
            onDone: popup.bar.closePopup()
        }
    }
    Component {
        id: sessionCard
        SessionCard {
            actions: A.sessionActions(popup.bar.session ? popup.bar.session.actions : [], popup.bar.addonFor("session").options)
            onPicked: key => {
                popup.bar.closePopup()
                popup.bar.session.run(key)
            }
        }
    }
    Component {
        id: agendaCard
        Row {
            spacing: 28
            Column {
                width: 270
                spacing: 14
                Column {
                    spacing: 0
                    Text {
                        objectName: "agendaTime"
                        text: L.clockTime(popup.bar.now, popup.bar.hour12)
                        color: palette.windowText
                        font.pixelSize: 44
                        font.weight: Font.ExtraLight
                        font.letterSpacing: -1
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        text: Qt.formatDate(popup.bar.now, "dddd, d MMMM yyyy")
                        color: palette.placeholderText
                        font.pixelSize: 13
                    }
                }
                MonthCalendar {
                    id: month
                    objectName: "agendaMonth"
                    width: parent.width
                    calendar: popup.bar.calendar
                    holidays: popup.bar.holidays
                    observances: popup.bar.observances
                    onDayPicked: day => next.day = day
                }
            }
            Column {
                width: parent.width - 270 - parent.spacing
                spacing: 24
                WeatherCard {
                    width: parent.width
                    weather: popup.bar.weather
                    onForecastRequested: url => popup.bar.linkRequested(url)
                }
                UpNext {
                    id: next
                    objectName: "agendaNext"
                    width: parent.width
                    // The window ends not far below, unless the popups were made taller.
                    dayLimit: 3 + Math.floor((A.popupHeight({ h: 334 }, popup.bar.popupStretch, popup.room) - 334) / 48)
                    calendar: popup.bar.calendar
                    holidays: popup.bar.holidays
                    observances: popup.bar.observances
                    hour12: popup.bar.hour12
                    onDayCleared: {
                        day = null
                        month.selected = null
                    }
                    onLinkRequested: url => popup.bar.linkRequested(url)
                }
            }
        }
    }
}
