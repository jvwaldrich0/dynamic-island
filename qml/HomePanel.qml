import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "catholic.js" as C

Item {
    id: panel
    objectName: "homePanel"

    property var player: null
    property var playerChoices: []
    signal playerPicked(var p)
    property string artUrl: ""
    // Fill for music progress and volume, and the colour of active music toggles.
    property color musicTint: palette.brightText
    property color accentTint: palette.accent
    // The island's song clock, for the Music tab.
    property var songClock: null
    // While the pill's cover flies into the panel, the panel's own cover stays hidden.
    property bool coverHidden: false
    property var lyrics: null
    property var holidays: null
    property bool observances: true
    // The cover the pill's cover lands on: the Home card's or the Music tab's, or null.
    function coverTarget() {
        if (tab === "home")
            return findCover(homeTab, "cardCover")
        if (tab === "music")
            return findCover(musicTab, "musicCover")
        return null
    }
    function findCover(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        for (let i = 0; i < item.children.length; ++i) {
            const found = findCover(item.children[i], name)
            if (found)
                return found
        }
        return null
    }
    property var timer: null
    property var weather: null
    property var calendar: null
    // HoursSource for the Liturgy of the Hours and RosaryModel for the Rosary tab, or null while they're off.
    property var hours: null
    property var rosary: null
    property bool hour12: false
    property string tab: "home"
    // Only the tab itself, with no tabs or buttons above it.
    property bool bare: false
    // Esc closes the panel. A focused search box handles its own Esc first.
    signal closeRequested()
    focus: true
    Keys.onEscapePressed: closeRequested()
    // 1-9 and Tab switch tabs; Space plays or pauses; arrows seek. A focused text box keeps its own keys.
    Keys.onPressed: event => {
        const keys = panel.bare ? [] : panel.tabKeys
        const at = keys.indexOf(panel.tab)
        if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            const n = event.key - Qt.Key_1
            if (n < keys.length)
                panel.tab = keys[n]
            event.accepted = true
        } else if (!panel.bare && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
            const back = event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)
            panel.tab = keys[(Math.max(0, at) + (back ? keys.length - 1 : 1)) % keys.length]
            event.accepted = true
        } else if (panel.tab === "rosary" && panel.rosary && [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Right].includes(event.key)) {
            panel.rosary.forward()
            event.accepted = true
        } else if (panel.tab === "rosary" && panel.rosary && (event.key === Qt.Key_Left || event.key === Qt.Key_Backspace)) {
            panel.rosary.back()
            event.accepted = true
        } else if (event.key === Qt.Key_Space && panel.player) {
            panel.player.PlayPause()
            event.accepted = true
        } else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) && panel.player && panel.player.canSeek !== false && panel.player.length > 0) {
            const step = (event.key === Qt.Key_Right ? 1 : -1) * 5000000
            // From the counted time: Plasma's copy of the position can be minutes behind.
            const from = panel.songClock ? panel.songClock.value : panel.player.position
            const to = Math.max(0, Math.min(panel.player.length - 1000000, from + step))
            panel.player.position = to
            if (panel.songClock)
                panel.songClock.moveTo(to)
            event.accepted = true
        }
    }
    // Off in unit tests: the buttons talk to the real system.
    property bool showQuickButtons: true
    property var quickHidden: []
    property bool showTime: true
    property bool showDate: true
    property var sound: null
    property var clipboard: null
    property var notes: null
    // TodoStore for the To-Do tab.
    property var todos: null
    // VaultLink; its tab is shown only with Waldrich KeePass installed.
    property var vault: null
    // NvidiaStats for the System tab.
    property var graphics: null
    readonly property bool hasVault: vault !== null && vault.available
    onHasVaultChanged: if (!hasVault && tab === "vault") tab = "home"
    property var updatePackages: []
    property var btDevices: []
    // BluetoothWatcher; its tab is shown only when the computer has Bluetooth.
    property var bluetooth: null
    readonly property bool hasBluetooth: bluetooth !== null && bluetooth.available
    // An adapter can be unplugged while its tab is open.
    onHasBluetoothChanged: if (!hasBluetooth && tab === "bluetooth") tab = "home"
    // NetworkControl and ProxySettings; their tab is shown while NetworkManager runs.
    property var network: null
    property var proxy: null
    readonly property bool hasNetwork: network !== null && network.available
    onHasNetworkChanged: if (!hasNetwork && tab === "network") tab = "home"
    // ScreenBrightness and NightLight; their tab is shown when there's one to change.
    property var screens: null
    property var night: null
    readonly property bool hasScreens: (screens !== null && screens.displays.length > 0) || (night !== null && night.available)
    onHasScreensChanged: if (!hasScreens && tab === "screens") tab = "home"
    signal upgradeRequested()
    property var shelf: []
    property var convertible: urls => []
    signal convertRequested(var files)
    property bool showJoin: true
    property var links: []
    property var colors: []
    // NotificationHistory; its tab is shown only while saving is on.
    property var history: null
    property int newNotifications: 0
    signal notificationClicked(string desktopEntry, string origin)
    // Leaving the Notifications tab marks everything in it seen. The panel is destroyed on close, so that counts too.
    signal notificationsLeft()
    property string shownTab
    Component.onCompleted: shownTab = tab
    onTabChanged: {
        if (shownTab === "notifications")
            notificationsLeft()
        shownTab = tab
    }
    Component.onDestruction: {
        if (tab === "notifications")
            notificationsLeft()
        // Closing the panel ends any undo offer; its image file (if any) can go.
        finishUndo()
    }
    signal colorPickRequested()
    signal copyRequested(string text)
    signal linkRequested(string url)
    // The keys of the tabs with an icon of their own, in order. The rest are in the ⋯ menu, and get one
    // only while they're open.
    property var pinned: L.pinnedTabs("", "clipboard")
    signal pinnedPicked(var keys)
    signal quickHiddenPicked(var keys)
    property bool menuOpen: false
    readonly property var tabItems: L.PANEL_TABS.filter(t => t.key === "network" ? hasNetwork : t.key === "bluetooth" ? hasBluetooth : t.key === "screens" ? hasScreens
            : t.key === "vault" ? hasVault
            : t.key === "rosary" ? rosary !== null : t.key !== "notifications" || (history !== null && history.settings.save))
        .map(t => t.key === "rosary" ? Object.assign({}, t, { label: (C.LABELS[rosary.language] || C.LABELS.en).rosary }) : t)
    // Network and Bluetooth have a quick button for an icon, so they aren't among the tabs' own.
    readonly property var iconItems: tabItems.filter(t => !t.button)
    readonly property var buttonItems: tabItems.filter(t => t.button && showQuickButtons && !quickHidden.includes(t.button))
    readonly property var pinnedItems: pinned.map(k => iconItems.find(t => t.key === k)).filter(t => t)
    readonly property var otherItems: iconItems.filter(t => !pinned.includes(t.key))
    // The open one, when it has no icon at the top.
    readonly property var guests: tab === "icons" ? [{ key: "icons", label: "Icons", icon: "window-pin" }] : tabItems.filter(t => t.key === tab && !pinnedItems.includes(t) && !buttonItems.includes(t))
    // The tabs the keyboard steps through, in order (the ⋯ menu isn't one).
    readonly property var tabKeys: pinnedItems.concat(guests, buttonItems).map(t => t.key)
    readonly property bool wantsKeyboard: tab === "clipboard" || tab === "notes" || tab === "todo" || tab === "vault" || tab === "rosary"
                                          || (bluetoothTab.item !== null && bluetoothTab.item.wantsCode)
                                          || (networkTab.item !== null && networkTab.item.wantsKeyboard)
    // Home and Screens are shorter than the other tabs; the island shrinks to them. 0 means use the full height.
    readonly property real fitHeight: tab === "home" ? tabContent.y + homeTab.implicitHeight
                                      : tab === "screens" && screensTab.item ? tabContent.y + screensTab.item.implicitHeight : 0
    readonly property bool typing: (clipboardTab.item && clipboardTab.item.typing) || (notesTab.item && notesTab.item.typing)
                                   || (todoTab.item && todoTab.item.typing) || (vaultTab.item && vaultTab.item.typing) || (bluetoothTab.item && bluetoothTab.item.typing)
                                   || (networkTab.item && networkTab.item.typing)
                                   || (iconsTab.item && iconsTab.item.typing)
                                   || (screensTab.item && screensTab.item.typing)
                                   // Praying the rosary keeps the panel open with the pointer elsewhere, too.
                                   || (tab === "rosary" && rosary !== null && rosary.praying) || false

    // "Deleted · Undo" for a few seconds after removing a note, clipboard item or task.
    // undo() puts it back; expire(), if given, runs once undo is no longer offered.
    property var pendingUndo: null
    function offerUndo(text, undo, expire) {
        finishUndo()
        pendingUndo = { text: text, undo: undo, expire: expire || null }
        undoTimer.restart()
    }
    function finishUndo() {
        const p = pendingUndo
        pendingUndo = null
        undoTimer.stop()
        if (p && p.expire)
            p.expire()
    }
    function runUndo() {
        const p = pendingUndo
        pendingUndo = null
        undoTimer.stop()
        if (p)
            p.undo()
    }
    property int undoMs: 6000
    Timer {
        id: undoTimer
        interval: panel.undoMs
        onTriggered: panel.finishUndo()
    }

    // Puts the keyboard where the current tab wants it: the search box of the clipboard and the passwords.
    function focusTab() {
        if (tab === "clipboard" && clipboardTab.item)
            clipboardTab.item.focusSearch()
        else if (tab === "vault" && vaultTab.item)
            vaultTab.item.focusSearch()
    }

    // An addon's popup gives the keyboard to the panel itself.
    onActiveFocusChanged: if (activeFocus && tab === "vault") focusTab()

    function pickTab(key) {
        tab = key
        menuOpen = false
    }
    signal settingsRequested()
    property var now: () => new Date()
    property date clock: now()
    function refreshClock() { clock = now() }

    Timer {
        interval: 10000
        repeat: true
        running: panel.visible
        onTriggered: panel.refreshClock()
    }

    // Centred in the gap between the tabs and the buttons, since the panel may hold no clock.
    Row {
        id: clockRow
        visible: !panel.bare
        readonly property real gap: (quickSlot.item ? quickSlot.x : settingsButton.x) - tabs.width
        x: (tabs.width + (quickSlot.item ? quickSlot.x : settingsButton.x) - width) / 2
        anchors.verticalCenter: tabs.verticalCenter
        spacing: 8
        Text {
            objectName: "panelTime"
            // Never drawn over the tabs or the buttons: a wide open tab may leave no room for it.
            visible: panel.showTime && clockRow.gap >= implicitWidth + 12
            anchors.baseline: parent.children[1].baseline
            text: L.clockTime(panel.clock, panel.hour12)
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            objectName: "panelDate"
            // Dropped when a wide open tab leaves no room beside the time.
            visible: panel.showDate && clockRow.gap >= (panel.showTime ? parent.children[0].implicitWidth + 8 : 0) + implicitWidth + 24
            text: Qt.formatDate(panel.clock, "ddd d MMM")
            color: palette.placeholderText
            font.pixelSize: 13
        }
    }

    Rectangle {
        id: tabs
        objectName: "tabs"
        visible: !panel.bare
        width: tabsRow.implicitWidth + 8
        height: tabsRow.implicitHeight + 8
        radius: height / 2
        color: palette.base

        Row {
            id: tabsRow
            anchors.centerIn: parent
            spacing: 2

            // Apart, so the pinned ones stay the same ones, and glide, while another comes and goes.
            Repeater { model: panel.pinnedItems; delegate: TabIcon {} }
            Repeater { model: [{ divider: true }]; delegate: TabIcon {} }
            Repeater { model: panel.guests; delegate: TabIcon {} }
            Repeater { model: [{ key: "more", label: "More", icon: "overflow-menu" }]; delegate: TabIcon {} }
        }
    }
    component TabIcon: Rectangle {
        required property var modelData
        readonly property bool selected: panel.tab === modelData.key
        // One animated value drives the name, spacing, padding and background together,
        // so the pill never lags behind the name sliding out.
        property real grow: selected ? 1 : 0
        Behavior on grow { NumberAnimation { duration: Motion.ms(280); easing.type: Easing.OutCubic } }
        readonly property bool lit: modelData.key === "more" && panel.menuOpen
        objectName: modelData.divider ? "" : "tab-" + (modelData.key)
        // Icons only; the open tab slides out to show its name.
        width: modelData.divider ? 1 : tabRow.width + 9 + 15 * grow
        height: modelData.divider ? 16 : 30
        anchors.verticalCenter: parent.verticalCenter
        radius: modelData.divider ? 0 : 15
        color: modelData.divider ? palette.button
             : lit ? palette.button
             : tabArea.containsMouse && !selected ? palette.alternateBase
             : Qt.rgba(palette.button.r, palette.button.g, palette.button.b, grow)

        Row {
            id: tabRow
            visible: !modelData.divider
            anchors.centerIn: parent
            spacing: 7 * grow
            scale: tabArea.pressed ? 0.88 : 1
            Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.InOutQuad } }
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 15
                height: 15
                source: modelData.icon || ""
                color: selected || tabArea.containsMouse || (modelData.key === "more" && panel.menuOpen) ? palette.windowText : palette.placeholderText
                isMask: true
            }
            Text {
                objectName: "tabLabel-" + (modelData.key)
                anchors.verticalCenter: parent.verticalCenter
                width: implicitWidth * grow
                clip: true
                opacity: grow
                text: modelData.label || ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Rectangle {
                objectName: modelData.key === "notifications" ? "notificationsBadge" : ""
                visible: modelData.key === "notifications" && panel.newNotifications > 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(16, badgeText.implicitWidth + 10)
                height: 16
                radius: 8
                color: "#ffb340"
                Text {
                    id: badgeText
                    objectName: modelData.key === "notifications" ? "notificationsBadgeText" : ""
                    anchors.centerIn: parent
                    text: panel.newNotifications
                    color: "#1a1205"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
        MouseArea {
            id: tabArea
            anchors.fill: parent
            enabled: !modelData.divider
            hoverEnabled: true
            onClicked: {
                if (modelData.key === "more") {
                    panel.menuOpen = !panel.menuOpen
                } else {
                    panel.tab = modelData.key
                    panel.menuOpen = false
                }
            }
        }
        QQC.ToolTip.visible: tabArea.containsMouse && !selected && !modelData.divider && !(modelData.key === "more" && panel.menuOpen)
        QQC.ToolTip.text: modelData.label || ""
        QQC.ToolTip.delay: 400
    }

    // The quick buttons but the hidden ones, which are the pinned ones in the ⋯ menu's.
    component QuickSlot: Loader {
        id: slot
        property var hidden: []
        source: "QuickButtons.qml"
        Binding { target: slot.item; property: "hidden"; value: slot.hidden; when: slot.item !== null }
        Binding { target: slot.item; property: "devices"; value: panel.btDevices; when: slot.item !== null }
        Binding { target: slot.item; property: "network"; value: panel.network; when: slot.item !== null }
        Binding { target: slot.item; property: "tab"; value: panel.tab; when: slot.item !== null }
        Binding { target: slot.item; property: "tabs"; value: panel.tabItems.map(t => t.key); when: slot.item !== null }
        Connections {
            target: slot.item
            ignoreUnknownSignals: true
            function onTabRequested(tab) { panel.pickTab(tab) }
        }
    }
    QuickSlot {
        id: quickSlot
        objectName: "quickSlot"
        anchors.right: settingsButton.left
        anchors.rightMargin: 4
        anchors.verticalCenter: tabs.verticalCenter
        active: panel.showQuickButtons && !panel.bare
        hidden: panel.quickHidden
    }

    Rectangle {
        id: settingsButton
        objectName: "settingsButton"
        visible: !panel.bare
        anchors.right: parent.right
        anchors.verticalCenter: tabs.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: settingsArea.containsMouse ? palette.button : palette.base
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 15
            height: 15
            source: "configure"
            scale: settingsArea.pressed ? 0.88 : 1
            Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.InOutQuad } }
            color: palette.windowText
            isMask: true
        }
        MouseArea {
            id: settingsArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: panel.settingsRequested()
        }
    }

    Item {
        id: tabContent
        objectName: "tabContent"
        NumberAnimation { id: tabFade; target: tabContent; property: "opacity"; from: 0; to: 1; duration: Motion.ms(200); easing.type: Easing.OutQuad }
        Connections {
            target: panel
            function onTabChanged() { tabFade.restart() }
        }
        anchors.top: panel.bare ? parent.top : tabs.bottom
        anchors.topMargin: panel.bare ? 0 : 16
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        Row {
            id: homeTab
            objectName: "homeTab"
            anchors.fill: parent
            visible: panel.tab === "home"
            spacing: 26

            Column {
                width: 300
                spacing: 16
                MusicCard {
                    width: parent.width
                    player: panel.player
                    clock: panel.songClock
                    artUrl: panel.artUrl
                    tint: panel.musicTint
                    coverHidden: panel.coverHidden
                }
                MonthCalendar {
                    id: monthCalendar
                    width: parent.width
                    calendar: panel.calendar
                    holidays: panel.holidays
                    observances: panel.observances
                    onDayPicked: day => upNext.day = day
                }
            }

            Column {
                width: parent.width - 300 - 200 - 2 * parent.spacing
                spacing: 22
                WeatherCard {
                    objectName: "weatherCard"
                    width: parent.width
                    weather: panel.weather
                    onForecastRequested: url => panel.linkRequested(url)
                }
                UpNext {
                    id: upNext
                    objectName: "upNext"
                    width: parent.width
                    calendar: panel.calendar
                    holidays: panel.holidays
                    observances: panel.observances
                    onDayCleared: {
                        day = null
                        monthCalendar.selected = null
                    }
                    showJoin: panel.showJoin
                    hour12: panel.hour12
                    onLinkRequested: url => panel.linkRequested(url)
                }
            }

            Column {
                width: 200
                spacing: 22
                Loader {
                    width: 200
                    active: panel.timer !== null
                    sourceComponent: TimerCard {
                        width: 200
                        timer: panel.timer
                        hour12: panel.hour12
                    }
                }
                HoursCard {
                    objectName: "hoursCard"
                    width: 200
                    hours: panel.hours
                    now: panel.now
                    hour12: panel.hour12
                    onPicked: key => panel.linkRequested(panel.hours.link(key))
                }
            }
        }
        MusicPlayer {
            id: musicTab
            objectName: "musicPlayer"
            choices: panel.playerChoices
            onPicked: p => panel.playerPicked(p)
            coverHidden: panel.coverHidden
            lyrics: panel.lyrics
            anchors.fill: parent
            visible: panel.tab === "music"
            player: panel.player
            clock: panel.songClock
            artUrl: panel.artUrl
            tint: panel.musicTint
            accentTint: panel.accentTint
        }
        Loader {
            objectName: "mixerTab"
            anchors.fill: parent
            active: panel.tab === "mixer" && panel.sound !== null
            sourceComponent: Mixer {
                Component.onCompleted: panel.sound.monitorMic = true
                Component.onDestruction: panel.sound.monitorMic = false
                outputs: panel.sound.outputs
                inputs: panel.sound.inputs
                apps: panel.sound.apps
                micLevel: panel.sound.micLevel
            }
        }
        Loader {
            id: clipboardTab
            objectName: "clipboardTab"
            anchors.fill: parent
            active: panel.tab === "clipboard" && panel.clipboard !== null
            sourceComponent: ClipboardTab {
                items: panel.clipboard.items
                onCopyRequested: id => panel.clipboard.copy(id)
                onPinRequested: (id, on) => panel.clipboard.pin(id, on)
                onRemoveRequested: id => {
                    const taken = panel.clipboard.take(id)
                    if (taken.item)
                        panel.offerUndo("Clipboard item deleted", () => panel.clipboard.restore(taken), () => panel.clipboard.discard(taken))
                }
                onClearRequested: panel.clipboard.clear()
            }
        }
        Loader {
            objectName: "shelfTab"
            anchors.fill: parent
            active: panel.tab === "shelf"
            sourceComponent: ShelfTab {
                files: panel.shelf
                convertible: panel.convertible
                onConvertRequested: list => panel.convertRequested(list)
                onEdited: list => panel.shelf = list
            }
        }
        Loader {
            objectName: "linksTab"
            anchors.fill: parent
            active: panel.tab === "links"
            sourceComponent: QuickLinksTab {
                links: panel.links
                onOpenRequested: url => panel.linkRequested(url)
                onSettingsRequested: panel.settingsRequested()
            }
        }
        Loader {
            objectName: "colorTab"
            anchors.fill: parent
            active: panel.tab === "color"
            sourceComponent: ColorTab {
                colors: panel.colors
                onPickRequested: panel.colorPickRequested()
                onCopyRequested: text => panel.copyRequested(text)
            }
        }
        Loader {
            id: notesTab
            objectName: "notesTab"
            anchors.fill: parent
            active: panel.tab === "notes" && panel.notes !== null
            sourceComponent: NotesTab {
                hour12: panel.hour12
                notes: panel.notes.notes
                readNote: id => panel.notes.read(id)
                writeNote: (id, text) => panel.notes.write(id, text)
                newId: () => panel.notes.newId()
                canOpen: panel.notes.canOpen()
                onOpenRequested: id => {
                    if (panel.notes.open(id))
                        panel.closeRequested()
                }
                onDeleteRequested: (id, text) => {
                    panel.notes.write(id, "")
                    panel.offerUndo("Note deleted", () => {
                        panel.notes.write(id, text)
                        if (notesTab.item)
                            notesTab.item.open(id)
                    })
                }
            }
        }
        Loader {
            objectName: "notificationsTab"
            anchors.fill: parent
            active: panel.tab === "notifications" && panel.history !== null
            sourceComponent: NotificationsTab {
                groups: panel.history.groups
                lastSeen: panel.history.lastSeen
                onOpenRequested: (id, entry, origin) => {
                    panel.history.markSeen(id)
                    if (entry)
                        panel.notificationClicked(entry, origin)
                }
                onRemoveRequested: id => panel.history.remove(id)
                onClearRequested: panel.history.clear()
            }
        }
        Loader {
            objectName: "timerTab"
            anchors.fill: parent
            active: panel.tab === "timer" && panel.timer !== null
            sourceComponent: TimerTab {
                timer: panel.timer
                hour12: panel.hour12
            }
        }
        Loader {
            objectName: "updatesTab"
            anchors.fill: parent
            active: panel.tab === "updates"
            sourceComponent: UpdatesTab {
                packages: panel.updatePackages
                onUpgradeRequested: panel.upgradeRequested()
            }
        }
        Loader {
            objectName: "systemTab"
            anchors.fill: parent
            active: panel.tab === "system"
            sourceComponent: SystemTab { stats: SystemStats; graphics: panel.graphics }
        }
        // Which icons are pinned and which go in the ⋯ menu.
        Loader {
            id: iconsTab
            objectName: "iconsTab"
            anchors.fill: parent
            active: panel.tab === "icons"
            sourceComponent: Item {
                readonly property bool typing: tabPicker.held !== "" || buttonPicker.held !== ""
                IconPicker {
                    id: tabPicker
                    objectName: "tabPicker"
                    width: buttonPicker.visible ? (parent.width - 32) * 0.6 : parent.width
                    title: "Tabs"
                    items: panel.iconItems
                    pinned: panel.pinned
                    onPicked: keys => panel.pinnedPicked(L.keepPinned(panel.pinned, panel.iconItems, keys))
                }
                IconPicker {
                    id: buttonPicker
                    objectName: "buttonPicker"
                    visible: panel.showQuickButtons
                    anchors.right: parent.right
                    width: (parent.width - 32) * 0.4
                    title: "Quick buttons"
                    ordered: false
                    items: L.QUICK_BUTTONS
                    pinned: L.QUICK_BUTTONS.map(b => b.key).filter(k => !panel.quickHidden.includes(k))
                    onPicked: keys => panel.quickHiddenPicked(L.QUICK_BUTTONS.map(b => b.key).filter(k => !keys.includes(k)))
                }
                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    text: "Click one to pin it or put it away, or drag it. Tabs go in the order you want."
                    color: palette.placeholderText
                    font.pixelSize: 11
                }
            }
        }
        Loader {
            id: networkTab
            objectName: "networkTab"
            anchors.fill: parent
            active: panel.tab === "network" && panel.hasNetwork
            sourceComponent: NetworkTab {
                source: panel.network
                proxy: panel.proxy
            }
        }
        Loader {
            id: bluetoothTab
            objectName: "bluetoothTab"
            anchors.fill: parent
            active: panel.tab === "bluetooth" && panel.hasBluetooth
            sourceComponent: BluetoothTab { source: panel.bluetooth }
        }
        Loader {
            id: screensTab
            objectName: "screensTab"
            width: parent.width
            active: panel.tab === "screens" && panel.hasScreens
            sourceComponent: LightCard {
                screens: panel.screens
                night: panel.night
                hour12: panel.hour12
                accent: palette.accent
            }
        }
        Loader {
            objectName: "rosaryTab"
            anchors.fill: parent
            active: panel.tab === "rosary" && panel.rosary !== null
            sourceComponent: RosaryTab { rosary: panel.rosary }
        }
        Loader {
            id: todoTab
            objectName: "todoTab"
            anchors.fill: parent
            active: panel.tab === "todo" && panel.todos !== null
            sourceComponent: TodoList {
                items: panel.todos.items
                addItem: text => panel.todos.add(text)
                setDone: (id, done) => panel.todos.setDone(id, done)
                removeItem: id => {
                    const removed = panel.todos.remove(id)
                    if (removed.item)
                        panel.offerUndo("Task deleted", () => panel.todos.restore(removed))
                }
                clearDone: () => panel.todos.clearDone()
                openItem: panel.todos.linked ? id => {
                    panel.todos.show(id)
                    panel.closeRequested()
                } : null
                hour12: panel.hour12
                now: panel.clock
            }
        }
        Loader {
            id: vaultTab
            objectName: "vaultTab"
            anchors.fill: parent
            active: panel.tab === "vault" && panel.hasVault
            onLoaded: panel.focusTab()
            sourceComponent: VaultTab {
                source: panel.vault
                onCloseRequested: panel.closeRequested()
            }
        }
    }

    Rectangle {
        objectName: "undoBar"
        visible: opacity > 0
        opacity: panel.pendingUndo ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
        z: 20
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        // Clear of the To-Do tab's add bar.
        anchors.bottomMargin: panel.tab === "todo" ? 52 : 4
        width: undoRow.implicitWidth + 28
        height: 34
        radius: 17
        color: palette.button
        border.color: palette.dark
        Row {
            id: undoRow
            anchors.centerIn: parent
            spacing: 14
            Text {
                objectName: "undoText"
                anchors.verticalCenter: parent.verticalCenter
                text: panel.pendingUndo ? panel.pendingUndo.text : ""
                color: palette.windowText
                font.pixelSize: 12
            }
            Text {
                objectName: "undoButton"
                anchors.verticalCenter: parent.verticalCenter
                text: "Undo"
                color: undoArea.containsMouse ? Qt.lighter(palette.accent, 1.2) : palette.accent
                font.pixelSize: 12
                font.weight: Font.DemiBold
                MouseArea {
                    id: undoArea
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.runUndo()
                }
            }
        }
    }

    // Clicking anywhere else closes the menu.
    MouseArea {
        anchors.fill: parent
        visible: panel.menuOpen
        z: 9
        onClicked: panel.menuOpen = false
    }

    Rectangle {
        id: moreMenu
        objectName: "moreMenu"
        visible: panel.menuOpen
        z: 10
        x: tabs.width - width
        y: tabs.height + 6
        width: Math.max(190, moreButtons.any ? moreButtons.width + 24 : 0)
        height: menuList.height + menuFoot.height + 12
        radius: 16
        color: palette.base
        border.color: palette.button

        // As tall as the panel leaves room for.
        Flickable {
            id: menuList
            x: 6
            y: 6
            width: parent.width - 12
            height: Math.min(menuColumn.height, panel.height - moreMenu.y - menuFoot.height - 12)
            contentHeight: menuColumn.height
            interactive: contentHeight > height
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            QQC.ScrollBar.vertical: QQC.ScrollBar { policy: menuList.interactive ? QQC.ScrollBar.AlwaysOn : QQC.ScrollBar.AlwaysOff }
            Column {
                id: menuColumn
                width: parent.width
                Repeater {
                    model: panel.otherItems
                    delegate: MenuRow {
                        required property var modelData
                        objectName: "menu-" + modelData.key
                        text: modelData.label
                        icon: modelData.icon
                        lit: panel.tab === modelData.key
                        onClicked: panel.pickTab(modelData.key)
                    }
                }
            }
        }
        Column {
            id: menuFoot
            x: 6
            anchors.top: menuList.bottom
            width: parent.width - 12
            spacing: 4
            Item {
                width: parent.width
                height: 38
                visible: moreButtons.any
                QuickSlot {
                    id: moreButtons
                    objectName: "moreButtons"
                    anchors.centerIn: parent
                    active: panel.menuOpen && panel.showQuickButtons && panel.quickHidden.length > 0
                    // Not its own visible, which waits for this row's.
                    readonly property bool any: item !== null && item.any
                    hidden: L.QUICK_BUTTONS.map(b => b.key).filter(k => !panel.quickHidden.includes(k))
                }
            }
            MenuRow {
                objectName: "menu-icons"
                text: "Choose icons…"
                icon: "window-pin"
                onClicked: panel.pickTab("icons")
            }
        }
    }
    component MenuRow: Rectangle {
        id: menuRow
        property string text
        property string icon
        property bool lit: false
        signal clicked()
        width: parent.width
        height: 36
        radius: 10
        color: itemArea.containsMouse ? palette.button : "transparent"
        Row {
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            Rectangle {
                width: 24
                height: 24
                radius: 7
                color: menuRow.lit ? palette.accent : palette.button
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    source: menuRow.icon
                    color: menuRow.lit ? palette.highlightedText : palette.windowText
                    isMask: true
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: menuRow.text
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
        }
        MouseArea {
            id: itemArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: menuRow.clicked()
        }
    }
}
