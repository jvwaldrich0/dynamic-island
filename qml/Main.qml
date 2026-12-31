import QtQuick
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L
import "catholic.js" as C
import "addons.js" as A

Window {
    id: root

    readonly property var addonList: A.parse(prefs.addons.list)
    readonly property bool addonsOn: addonList.some(a => a.on)
    readonly property var tabsOff: L.tabsOff(prefs.panel.tabsOff)
    // Whether one of the panel's tabs is there, or an addon that shows the same.
    function wanted(tab, addons) { return !tabsOff.includes(tab) || addons.some(id => A.isOn(addonList, id)) }
    // The top bar for maximized windows. Its room is always kept free, not only while it shows: a window
    // would be resized twice to maximize it, and the desktop's icons moved each time.
    readonly property bool topBarOn: prefs.topBar.enabled
    readonly property int stripHeight: Math.max(prefs.shape.height, prefs.addonHeight)
    readonly property int reserved: topBarOn && !island.hiddenByUser ? Math.ceil(stripHeight * zoom) : 0
    // Where a dock on the top edge can start: also below what floats, and below a notch that reserves
    // nothing. In the corners too, the docks at the sides start there.
    readonly property string addonLook: prefs.addons.look === "same" ? prefs.style.look : prefs.addons.look
    readonly property int taken: island.hiddenByUser ? 0 : Math.max(reserved, L.reachDown({ look: prefs.style.look, height: prefs.shape.height },
                                                                                          addonsOn ? { look: addonLook, height: prefs.addonHeight } : null, zoom))
    readonly property bool cornersTaken: addonsOn && prefs.addons.place === "edges"
    onReservedChanged: reserve()
    onTakenChanged: reserve()
    onCornersTakenChanged: reserve()
    onHomeChanged: reserve()
    function reserve() {
        InputRegion.reserve(root, reserved)
        Shell.setReserved(home.name, reserved)
        Shell.setTaken(home.name, taken, cornersTaken)
    }
    // Going from one maximized window or desktop to another, there can be a moment with none.
    property bool filled: false
    Timer {
        interval: fullScreen.filled ? 0 : 120
        running: root.filled !== fullScreen.filled
        onTriggered: root.filled = fullScreen.filled
    }
    // The main screen, which it's on. Not the window's own: Qt may take that for another while the window
    // is being placed, or when it's as wide as the screen it comes from, and the island's size would follow.
    readonly property var home: Qt.application.screens.find(s => Qt.platform.pluginName !== "xcb" && s.name === fullScreen.primary) || Qt.application.screens[0]
    readonly property string screenSize: Math.round(home.width) + "x" + Math.round(home.height)
    readonly property real zoom: L.islandScale(prefs.shape.scale, prefs.shape.followScreen, prefs.shape.scaleScreen, home.width, home.height)
    onZoomChanged: updateInputRegion()
    // The first screen it runs on is the one its size is measured by, until another is chosen.
    function noteScreen() {
        if (visible && !prefs.shape.scaleScreen && home.width > 0)
            prefs.shape.scaleScreen = screenSize
    }
    onScreenSizeChanged: noteScreen()
    // main.cpp shows it, once it's where it belongs; from then on Plasma's edit mode hides it for a while.
    property bool started: false
    onVisibleChanged: {
        started = true
        noteScreen()
    }
    // The island alone needs 900, or more for a wider panel; the addons can go as far as the screen's corners.
    readonly property int islandRoom: Math.max(900, Math.min(prefs.shape.openWidth + 40, Math.floor(home.width / zoom)))
    width: addonsOn || topBarOn ? Math.max(Math.ceil(islandRoom * zoom), home.width) : Math.ceil(islandRoom * zoom)
    // An app's menu can be long, and a popup steps down for a notification.
    readonly property bool menuOn: A.isOn(addonList, "menu")
    height: Math.ceil(Math.max(addonsOn ? Math.min(640 + A.extraHeight(prefs.addons.popupHeight / 100), home.height / zoom * 0.85) : 0, 500, Math.min(prefs.shape.openHeight + 40, home.height / zoom * 0.85), menuOn ? Math.min(760, home.height / zoom * 0.85) : 0,
                             prefs.tiling.enabled ? tiles.grid.h + 40 : 0) * zoom)
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint

    // `waldrich-island --trace` logs how long opening the panel takes, step by step.
    readonly property bool trace: Qt.application.arguments.indexOf("--trace") >= 0
    property real traceStart: 0
    function traceStep(what) {
        if (!trace)
            return
        if (what === "click")
            traceStart = Date.now()
        console.log("trace", new Date().toISOString().slice(11, 23), "+" + (traceStart ? Date.now() - traceStart : 0) + " ms", what)
    }
    property bool traceFrame: false
    onFrameSwapped: if (traceFrame) {
        traceFrame = false
        traceStep("first frame drawn")
    }

    // The panel is done typing: the keyboard goes back to the window it came from, which isn't the user
    // going to another app.
    property bool hadKeyboard: false
    Timer {
        id: handingBack
        interval: 400
    }
    function updateKeyboard() {
        const wanted = island.wantsKeyboard || addonBar.wantsKeyboard
        InputRegion.setKeyboard(root, wanted, island.openedByKeyboard || island.searching)
        if (hadKeyboard && !wanted) {
            handingBack.restart()
            WindowActivator.handBack()
        }
        hadKeyboard = wanted
        // Back to the island, whose panel expects the keys.
        if (!addonBar.wantsKeyboard && !island.searching)
            island.forceActiveFocus()
    }
    // The window's regions are in its own units; what's in the world is measured before the zoom.
    function updateInputRegion() {
        // What opens from a pill has rounder corners than it: under the pointer they stay the pill's.
        const top = Math.min(island.barHeight, addonBar.blockHeight) / 2
        InputRegion.set(root, [islandShape()].concat(addonBar.shapes).map(s => L.scaledShape(Object.assign({}, s, { topRadius: Math.min(s.topRadius, top) }), root.zoom)))
        updateBlur()
    }
    function islandShape() { return { rect: Qt.rect(islandRect.x, islandRect.y + island.inBar, islandRect.width, islandRect.height - island.inBar), radius: island.blurRadius, topRadius: island.blurTopRadius, ear: island.blurEar } }
    function updateBlur() {
        InputRegion.setBlur(root, [islandShape()].concat(addonBar.shapes).map(s => L.scaledShape(s, root.zoom)),
                            island.blurBehind && island.translucent && (island.height > 0.5 || addonBar.shapes.length > 0))
    }
    readonly property rect islandRect: Qt.rect(stage.x + island.x, stage.y + island.y, island.width, island.height)
    onIslandRectChanged: updateInputRegion()

    Prefs {
        id: prefs
        location: "file://" + AppConfig.path
        look: waldrichLook.look
    }
    WaldrichLook { id: waldrichLook }
    Binding {
        target: Motion
        property: "asked"
        value: prefs.look.reducedMotion === true
    }

    Connections {
        target: prefs.shape
        // Back to the defaults: this screen is the measure again.
        function onScaleScreenChanged() { root.noteScreen() }
    }

    BlurSettings { id: blurSettings }

    SettingsWindow {
        id: settingsWindow
        prefs: prefs
        calendar: calendarSource
        google: googleAccount
        country: root.country
        appConfig: AppConfig
        shortcuts: shortcuts
        onShortcutsRequested: root.showShortcuts()
        search: appSearch
        chat: claudeChat
        hubs: sidebars.item ? sidebars.item.behind : null
        blur: blurSettings
        tray: trayHost
        assistants: [claudeUsage, codexUsage]
        phones: kdeConnect
        prices: priceSource
        bluetooth: btWatcher
        network: networkControl
        screens: screenBrightness.item
        night: nightLight.item
        gpu: nvidiaStats
        finder: songFinder.item
        session: userSession
        kzonesLayouts: windowTiler.kzonesLayouts
        islandScale: root.zoom
        screenSize: root.screenSize
        onChimeRequested: root.chime(true)
        onOpenSizePicked: island.previewOpen()
        onNotificationRequested: {
            island.open = false
            root.alert({ kind: "notification", title: "João V. Waldrich", icon: "mail-message",
                         body: "Shall we meet at the café by the station at six? I'll bring the drawings, and there's still time to change the colours before we send them." }, 6000)
            root.chime()
        }
        hasDock: Shell.hasDock
        onDockSettingsRequested: Shell.openDockSettings()
        onTourRequested: {
            settingsWindow.close()
            island.startTour()
        }
    }

    MprisPlayers { id: mpris }

    SoundSource {
        id: soundSource
        monitorOutput: prefs.style.liveBars && (island.wantsLevel || addonBar.wantsLevel)
    }

    ClipboardHistory { id: clipboardHistory }

    NotesStore { id: notesStore }

    TodoStore { id: todoStore }

    Loader {
        id: vaultLink
        active: root.wanted("vault", ["vault"])
        sourceComponent: VaultLink {
            // With its tab on show, the tab says so.
            onCleared: {
                if (allowed && !island.open && !addonBar.popupOpen && !root.silent())
                    root.queueAlert({ kind: "job", ok: true, title: "Clipboard cleared", body: "What Waldrich KeePass copied is gone from it" }, 3000)
            }
        }
    }

    NotificationLog { id: notificationLog }

    NotificationHistory {
        id: history
        items: notificationLog.items
        lastSeen: prefs.history.lastSeen
        settings: ({ save: prefs.history.save, system: prefs.history.system, apps: prefs.history.apps, others: prefs.history.others,
                     off: L.toList(prefs.history.off), days: prefs.history.days })
        apps: L.parseKnownApps(prefs.history.known)
        onItemsEdited: items => notificationLog.save(items)
        onAppsEdited: apps => prefs.history.known = JSON.stringify(apps)
        onLastSeenChanged: prefs.history.lastSeen = lastSeen
        Component.onCompleted: prune()
    }

    NotificationWatcher {
        id: notificationWatcher
        onNotified: n => {
            // Saved before the pop-up switch: history keeps notifications even with island pop-ups off.
            history.add(n)
            // A change of the firewall goes back by itself without an answer: the question stays for all of that time, with Do Not Disturb
            // and over a full-screen app too.
            if (L.firewallAsks(n) && firewallLink.state.installed && prefs.show.notifications) {
                PlasmaSettings.hidePopupsFor(n.desktopEntry)
                island.open = false
                island.showAlert(Object.assign({ kind: "notification", trial: true }, n), 20000)
                return
            }
            // What rings has an alert of its own, that stays.
            const ringing = clockLink.linked && n.desktopEntry === "lu.waldrich.Clock" && n.urgency === 2
            if (ringing && prefs.show.notifications)
                PlasmaSettings.hidePopupsFor(n.desktopEntry)
            if (ringing)
                return
            if (!prefs.show.notifications)
                return
            PlasmaSettings.hidePopupsFor(n.desktopEntry)
            if (root.silent(n.urgency === 2))
                return
            // With the panel open there is no pop-up, only the sound.
            const shown = island.open || root.alert(Object.assign({ kind: "notification" }, n), 5000)
            if (shown && L.chimes(n))
                root.chime()
        }
    }

    BluetoothWatcher {
        id: btWatcher
        onDeviceChanged: d => {
            if (prefs.show.devices && !island.open)
                root.alert(Object.assign({ kind: "device" }, d), 4000)
        }
    }

    NetworkControl {
        id: networkControl
        function makeWay() {
            island.open = false
            addonBar.closePopup()
        }
        onSettingsOpened: makeWay()
        onImportWanted: {
            makeWay()
            vpnDialog.open()
        }
        // The section the Network tab opens on next, when not its usual one.
        property string wanted: ""
        // Who is new in the network, and the window that says more, told by Waldrich Network.
        readonly property NetworkLink neighbours: neighbourLoader.item
        // Back to the list the window to choose the file took the place of: the VPN is in it, or why it isn't.
        onImported: {
            if (root.tabsOff.includes("network")) {
                root.queueAlert({ kind: "job", ok: !importError, title: importError ? "The VPN wasn't added" : "VPN added", body: importError || "It's in the Network addon" }, 4000)
                return
            }
            wanted = "vpn"
            if (!island.open)
                island.openTabFromKeyboard("network")
        }
    }

    Loader {
        id: neighbourLoader
        active: proxySettings.active
        sourceComponent: NetworkLink {}
    }
    Loader {
        id: proxySettings
        active: root.wanted("network", ["network"])
        sourceComponent: ProxySettings {}
    }

    FileDialog {
        id: vpnDialog
        title: "Choose a VPN's file"
        nameFilters: ["VPN (*.conf *.ovpn)", "All files (*)"]
        onAccepted: networkControl.importVpn(selectedFile)
    }

    JobWatcher {
        id: jobWatcher
        enabled: prefs.show.jobs
        onUpdated: (key, props) => jobsModel.update(key, props)
        onEnded: (key, code, error) => jobsModel.end(key, code, error)
        onOwnerGone: sender => jobsModel.dropSender(sender)
    }

    JobsModel {
        id: jobsModel
        onFinished: job => {
            if (!root.silent())
                root.queueAlert({ kind: "job", ok: true, title: L.jobDoneTitle(job), body: job.name, folder: job.folder, image: ImageOpener.image(job.file) }, 4000)
        }
        onFailed: (job, error) => root.queueAlert({ kind: "job", ok: false, title: L.jobFailTitle(job), body: job.name + (error ? " · " + error : ""), folder: job.folder }, 4000)
    }
    readonly property bool jobsOn: prefs.show.jobs
    onJobsOnChanged: {
        if (!jobsOn)
            jobsModel.clear()
        showBackup()
    }

    // Every alert goes through here. Over a full-screen app only the kinds chosen in Settings show.
    FullScreenWatcher {
        id: fullScreen
        enabled: true
        screenName: root.home.name
    }
    // Clicking into another app closes the panel; the pointer may never have touched it.
    Connections {
        target: fullScreen
        function onSwitched() {
            if (handingBack.running)
                return
            island.open = false
            root.closeSidebars()
        }
    }
    WindowTiler {
        id: windowTiler
        handler: tiles
        enabled: prefs.tiling.enabled
    }
    Tiling {
        id: tiles
        saved: prefs.tiling.layouts
        savedInUse: prefs.tiling.inUse
        onInUseEdited: text => prefs.tiling.inUse = text
        reach: prefs.tiling.reach
        thumb: prefs.tiling.thumb
        innerGap: prefs.tiling.innerGap
        outerGap: prefs.tiling.outerGap
        overlay: prefs.tiling.overlay
        edges: prefs.tiling.edges
        restoreSize: prefs.tiling.restoreSize
        ctrl: windowTiler.ctrl
        alt: windowTiler.alt
        islandScreen: root.home.name
        screenSize: Qt.size(root.home.width, root.home.height)
        screenWidths: {
            const widths = {}
            for (const s of Qt.application.screens)
                widths[s.name] = s.width
            return widths
        }
        zoom: root.zoom
        drop: island.pill ? L.FLOAT_GAP : 0
        closedSize: Qt.size(island.closedWidth, island.barHeight)
        onDropped: island.settling = true
    }
    TileOverlay {
        tiling: tiles
        speed: Motion.ms(prefs.tiling.speed)
        accent: prefs.accent
        Component.onCompleted: InputRegion.setOverlay(this)
    }
    ContactsLink { id: contactsLink }
    LogsLink { id: logsLink }
    DisksLink { id: disksLink }
    StoreLink { id: storeLink }
    BackupLink {
        id: backupLink
        onChanged: root.showBackup()
    }
    // Its service tells the end when there is something to tell, so here it only goes away.
    function showBackup() {
        const job = L.backupJob(backupLink.state)
        if (job && jobsOn)
            jobsModel.update("backup", job)
        else
            jobsModel.end("backup", 1, "")
    }
    FirewallLink {
        id: firewallLink
        // Answered somewhere else, or it went back.
        readonly property bool trial: !!state.until
        onTrialChanged: {
            if (!trial && island.alert !== null && island.alert.trial)
                island.alert = null
        }
    }
    GamesLink {
        id: gamesLink
        // The answer of dndActive() is what was read the last time: a hold that begins or ends is read now, not at the next notice.
        readonly property bool holding: !!state.holding
        onHoldingChanged: SystemStatus.dndActive()
        onRefused: why => root.queueAlert({ kind: "job", ok: false, title: "The game didn't start", body: L.gameTrouble(why) }, 5000)
    }
    function silent(critical) {
        return L.gameHolds(gamesLink.state, critical) || SystemStatus.dndActive(fullScreen.active || !!gamesLink.state.holding)
    }
    AppSearch {
        id: appSearch
        games: gamesLink
        recents: prefs.search.recents
        files: prefs.search.files
        own: prefs.shortcuts.enabled ? [{ key: "shortcuts", title: "Shortcuts", subtitle: "Look up and change every keyboard shortcut", icon: "preferences-desktop-keyboard-shortcut",
                                          words: "keyboard keys hotkeys cheat sheet atalhos teclas teclado" }] : []
        onOwnChosen: root.showShortcuts()
    }
    Connections {
        target: appSearch
        enabled: root.trace
        function onQueryChanged() {
            root.traceStart = Date.now()
            root.traceStep("searched for " + appSearch.query.length + " letters")
        }
        function onResultsChanged() {
            if (!appSearch.results.length)
                return
            root.traceStep(appSearch.results.length + " results")
            root.traceFrame = true
        }
    }
    // The usage widget brings the first, the desktop app the second.
    readonly property string claudeIcon: appSearch.themeIcon(["claude-symbol", "claude-desktop"])
    ClaudeChat {
        id: claudeChat
        terminal: prefs.search.terminal
    }
    VoiceInput { id: voiceInput }
    Conversation {
        id: conversation
        source: claudeChat
    }
    ChatWindow {
        id: chatWindow
        talk: conversation
        claudeIcon: root.claudeIcon
        screen: root.home
        zoom: root.zoom
        theme: island.theme
        accent: prefs.accent
        accentInk: prefs.accentInk
        fillOpacity: island.fillOpacity
        // The island's window is in the middle of the screen, and may be narrower.
        readonly property real side: (width - root.width) / 2 / root.zoom
        islandRect: Qt.rect(root.islandRect.x + side, root.islandRect.y, root.islandRect.width, root.islandRect.height)
        islandRadius: island.blurRadius
        corner: island.square ? L.RECT_RADIUS : 24
        onCopyRequested: text => clipboardHistory.copyText(text)
        onLinkRequested: url => Qt.openUrlExternally(url)
        onKeyboardWanted: (on, atOnce) => InputRegion.setKeyboard(this, on, atOnce)
        onShapeChanged: (shape, clicks) => {
            const drawn = L.scaledShape(shape, root.zoom)
            InputRegion.set(this, clicks ? [drawn] : [])
            InputRegion.setBlur(this, [drawn], visible && island.blurBehind && island.translucent)
        }
        Component.onCompleted: InputRegion.setFloating(this)
    }
    Loader {
        id: sidebars
        // With both turned off there is nothing of theirs.
        active: prefs.sidebars.left || prefs.sidebars.right
        // By these names they would be its own.
        readonly property var uses: ({ prefs: prefs, island: island, covered: fullScreen.active })
        sourceComponent: Sidebars {
            prefs: sidebars.uses.prefs
            island: sidebars.uses.island
            id: both
            hubs: behind.all
            property alias behind: behind
            screen: root.home
            zoom: root.zoom
            // On Wayland what is kept free up there, by the island and by others, is left out already.
            from: Qt.platform.pluginName === "xcb" ? root.taken : Math.max(0, root.taken - (fullScreen.freeTop < 0 ? root.reserved : fullScreen.freeTop))
            fullScreen: sidebars.uses.covered
            now: addonBar.now
            onOpening: {
                addonBar.now = new Date()
                SystemStatus.refresh()
                calendarSource.refreshIfStale()
                behind.look()
            }
            onSettingsRequested: root.showSettings("Sidebars")
            onTabRequested: tab => island.openTabFromKeyboard(tab)
            onKeyboardLeft: handingBack.restart()
            SidebarHubs {
                id: behind
                prefs: sidebars.uses.prefs
                open: both.sides.left.open
                onHiding: both.hide()
                onShowing: both.unhide("left")
            }
            Loader {
                active: ["left", "right"].some(s => prefs.sidebars[s] && prefs.sidebars[s + "Edge"])
                sourceComponent: EdgeWatcher {
                    origin: Qt.point(root.home.virtualX, root.home.virtualY)
                    sides: ["left", "right"].filter(s => prefs.sidebars[s] && prefs.sidebars[s + "Edge"])
                    onPushed: side => sidebars.item.sides[side].show(false)
                }
            }
        }
    }
    function closeSidebars() { if (sidebars.item) sidebars.item.closeLoose() }
    // Another window has been picked: like a menu, the search goes away.
    onActiveChanged: if (!active) island.searching = false
    PanelShortcut {
        id: shortcuts
        onSearchActivated: {
            claudeChat.look()
            island.toggleSearch()
        }
        onVoiceActivated: {
            claudeChat.look()
            island.toggleVoice()
        }
        onActivated: island.toggleFromKeyboard()
        onClipboardActivated: island.openTabFromKeyboard("clipboard")
        sides: ["left", "right"].filter(s => prefs.sidebars[s])
        onSideActivated: side => sidebars.item.toggle(side, true)
        // Not before the settings are read.
        lists: root.started && prefs.shortcuts.enabled
        onListActivated: root.showShortcuts()
    }
    // Made for each opening, with what reads and changes them.
    Loader {
        id: shortcutsWindow
        active: false
        sourceComponent: ShortcutsWindow {
            list: ShortcutList {}
            screen: root.home
            visible: true
            onClosing: Qt.callLater(() => shortcutsWindow.active = false)
            onSettingsRequested: {
                root.showSettings("Shortcuts")
                close()
            }
        }
    }
    function showShortcuts() {
        if (!prefs.shortcuts.enabled)
            return
        shortcutsWindow.active = true
        shortcutsWindow.item.raise()
        shortcutsWindow.item.requestActivate()
    }

    // replace: cut the one still playing, for trying sounds one after another.
    function chime(replace = false) { SoundPlayer.chime(L.chimeFile(prefs.chime.sound, prefs.chime.file), prefs.chime.volume, replace) }
    function alert(a, ms) {
        const f = prefs.fullScreen
        if (fullScreen.active && !L.fullScreenAllowed(a, { levels: f.levels, jobs: f.jobs, privacy: f.privacy, devices: f.devices, power: f.power,
                                                            allNotifications: f.allNotifications, urgent: L.toList(f.urgent), prayer: f.prayer }))
            return false
        island.showAlert(a, ms)
        return true
    }

    // Job and privacy alerts wait while the panel is open or another alert is up, then play one by one.
    property var queuedAlerts: []
    function queueAlert(a, ms) {
        queuedAlerts = queuedAlerts.concat([{ alert: a, ms: ms }])
        flushAlerts()
    }
    // An earthquake goes ahead of any waiting ones.
    function urgentAlert(a, ms) {
        queuedAlerts = [{ alert: a, ms: ms }].concat(queuedAlerts)
        flushAlerts()
    }
    function flushAlerts() {
        if (ringKey && !answered && !island.open && !island.searching && island.alert === null) {
            island.showAlert(L.ringAlert(timerModel.rings, clockLink.snoozeMinutes, island.hour12), 11 * 60000)
            return
        }
        if (!queuedAlerts.length || island.open || island.searching || island.alert !== null)
            return
        const next = queuedAlerts[0]
        queuedAlerts = queuedAlerts.slice(1)
        // A dropped one changes nothing that would flush the rest, so move on now.
        if (!root.alert(next.alert, next.ms))
            flushAlerts()
    }
    Connections {
        target: island
        function onOpenChanged() {
            root.flushAlerts()
            if (island.open)
                root.closeSidebars()
        }
        function onSearchingChanged() {
            root.updateKeyboard()
            root.flushAlerts()
        }
        function onAlertChanged() { root.flushAlerts() }
    }

    // An alert per app that starts using the mic or camera. Before levelsReady, apps already
    // recording at startup are only remembered.
    property var lastMic: []
    property var lastCamera: []
    function privacyAlerts(now, last, device) {
        if (levelsReady && prefs.show.privacy && !island.open)
            for (const app of L.newApps(last, now))
                queueAlert({ kind: "privacy", app: app, device: device }, 3000)
        return now
    }
    Connections {
        target: soundSource
        function onRecordersChanged() { root.lastMic = root.privacyAlerts(soundSource.recorders, root.lastMic, "microphone") }
    }
    Connections {
        target: cameraWatcher
        function onAppsChanged() { root.lastCamera = root.privacyAlerts(cameraWatcher.apps, root.lastCamera, "camera") }
    }

    UpdatesWatcher {
        id: updatesWatcher
        enabled: prefs.idle.mode === "glances" && prefs.idle.updates
    }

    CameraWatcher {
        id: cameraWatcher
        enabled: prefs.show.privacy
    }

    // Plasma's Caps Lock and Num Lock boxes go with its other on-screen boxes when levels are on, so these take their place.
    CapsLockWatcher {
        id: capsLockWatcher
        enabled: prefs.show.levels
        onCapsLockPressed: if (root.levelsReady && !island.open)
            root.alert({ kind: "capslock", on: on }, 1500)
        onNumLockPressed: if (root.levelsReady && !island.open)
            root.alert({ kind: "numlock", on: numLock }, 1500)
    }

    // Plasma's own box and popups go away while the island shows the same thing.
    readonly property bool islandLevels: prefs.show.levels
    readonly property bool islandNotifications: prefs.show.notifications
    onIslandLevelsChanged: PlasmaSettings.setOsdEnabled(!islandLevels)
    onIslandNotificationsChanged: PlasmaSettings.setPopupsEnabled(!islandNotifications)

    // Volume reports a burst of changes while the sound devices load at startup.
    property bool levelsReady: false
    Timer {
        interval: 3000
        running: true
        onTriggered: root.levelsReady = true
    }
    // Not shown for the first reading at startup, only for a real plug or unplug.
    readonly property bool plugged: SystemStatus.charging
    onPluggedChanged: if (levelsReady && prefs.show.power && !island.open)
        root.alert({ kind: "power", value: SystemStatus.battery, plugged: plugged }, 3000)
    // Internet check: Arch's NetworkManager test page, once a minute while Wi-Fi is on. NetworkManager's
    // own check is often switched off, and then it calls any Wi-Fi link "full" internet.
    property int netFails: 0
    property var netRequest: null
    Timer {
        interval: 60000
        repeat: true
        triggeredOnStart: true
        running: prefs.show.internet && SystemStatus.wifi
        onRunningChanged: if (!running) root.netFails = 0
        onTriggered: {
            // A request still hanging after a minute counts as a miss.
            if (root.netRequest)
                root.netRequest.abort()
            const xhr = new XMLHttpRequest()
            root.netRequest = xhr
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return
                if (root.netRequest === xhr)
                    root.netRequest = null
                const r = L.netCheck(root.netFails, xhr.status === 200 && xhr.responseText.trim() === "NetworkManager is online")
                root.netFails = r.fails
                if (r.alert)
                    root.queueAlert({ kind: "internet", online: r.alert === "up" }, r.alert === "up" ? 2500 : 4000)
            }
            xhr.open("GET", "http://ping.archlinux.org/nm-check.txt")
            xhr.send()
        }
    }

    property bool diskWarned: false
    Timer {
        interval: 10 * 60000
        repeat: true
        triggeredOnStart: true
        // Waldrich Cleaner tells the same, for every disk.
        running: prefs.show.disk && !disksLink.notices
        onTriggered: {
            const used = SystemStatus.diskUsedPercent()
            const r = L.diskCheck(used, root.diskWarned)
            root.diskWarned = r.warned
            if (r.alert)
                root.queueAlert({ kind: "disk", value: used }, 5000)
        }
    }

    // Headphones or Bluetooth audio going away: pause every player, so the music doesn't carry on
    // out of the speakers. Unplugging wired ones can change the port on the same sink, or the sink.
    readonly property var outputDevice: soundSource.defaultOutput
    readonly property bool privateOutput: outputDevice !== null && L.privateOutput(outputDevice.name,
        outputDevice.ports && outputDevice.ports.length ? outputDevice.ports[outputDevice.activePortIndex].name : "",
        outputDevice.properties ? outputDevice.properties["device.form_factor"] : "")
    onPrivateOutputChanged: if (!privateOutput && levelsReady && prefs.behaviour.pauseOnUnplug)
        for (const p of mpris.list)
            if (p.playbackStatus === L.Status.Playing)
                p.Pause()

    // Memory at its limit, and the processor at its heat or use for a whole minute; each again after
    // 10 under it. Read every 15 seconds, from small files the kernel keeps.
    property var warned: ({ cpu: false, memory: false, heat: false })
    property var lastUses: []
    property var lastTemps: []
    function checkLimit(kind, value, shown) {
        const limit = prefs.limits[kind]
        const r = L.levelCheck(value, warned[kind], limit, limit - 10)
        warned[kind] = r.warned
        if (r.alert)
            queueAlert({ kind: kind, value: shown }, 6000)
    }
    Timer {
        interval: 15000
        repeat: true
        running: prefs.show.memory || prefs.show.heat || prefs.show.cpu
        onTriggered: {
            if (prefs.show.memory) {
                const used = SystemStatus.memoryUsedPercent()
                root.checkLimit("memory", used, used)
            }
            if (prefs.show.heat) {
                const s = L.sustained(root.lastTemps, SystemStatus.cpuTemperature())
                root.lastTemps = s.readings
                root.checkLimit("heat", s.lowest, s.readings[s.readings.length - 1])
            }
            if (prefs.show.cpu) {
                const s = L.sustained(root.lastUses, SystemStats.cpuSinceLast("alert"))
                root.lastUses = s.readings
                root.checkLimit("cpu", s.lowest, s.readings[s.readings.length - 1])
            }
        }
    }

    // A reminder 5 minutes before each timed calendar event; clicking it joins the meeting, if there's a link.
    property var firedEvents: []
    Timer {
        interval: 30000
        repeat: true
        triggeredOnStart: true
        running: prefs.show.events && calendarSource.configured
        onTriggered: {
            const r = L.eventReminder(calendarSource.upNext(20), Date.now(), root.firedEvents)
            if (!r)
                return
            root.firedEvents = root.firedEvents.concat([r.id]).slice(-20)
            if (!root.silent())
                root.queueAlert({ kind: "event", title: r.title, time: "in " + r.minutes + " min", link: r.link }, 8000)
        }
    }

    // Earthquakes felt near you, from BMKG's public list; Indonesia only. It's fetched whole, so
    // BMKG never learns where you are.
    property var firedQuakes: []
    Timer {
        interval: 2 * 60000
        repeat: true
        triggeredOnStart: true
        running: prefs.show.quakes && weatherSource.country === "ID" && !isNaN(weatherSource.latitude)
        onTriggered: {
            const xhr = new XMLHttpRequest()
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200)
                    return
                let list = []
                try { list = JSON.parse(xhr.responseText).Infogempa.gempa } catch (e) { return }
                for (const q of L.nearbyQuakes(list, weatherSource.latitude, weatherSource.longitude, Date.now(), root.firedQuakes)) {
                    root.firedQuakes = root.firedQuakes.concat([q.id]).slice(-30)
                    root.urgentAlert({ kind: "quake", magnitude: q.magnitude, km: q.km, place: q.place,
                                       link: "https://www.bmkg.go.id/gempabumi/gempabumi-dirasakan" }, 8000)
                }
            }
            xhr.open("GET", "https://data.bmkg.go.id/DataMKG/TEWS/gempadirasakan.json")
            xhr.send()
        }
    }

    // A VPN coming up or dropping; the ones already up at startup are only remembered.
    property var lastVpns: []
    readonly property var vpns: SystemStatus.vpns
    onVpnsChanged: {
        if (levelsReady && prefs.show.vpn) {
            for (const name of L.newApps(lastVpns, vpns))
                queueAlert({ kind: "vpn", name: name, on: true }, 3000)
            for (const name of L.newApps(vpns, lastVpns))
                queueAlert({ kind: "vpn", name: name, on: false }, 4000)
        }
        lastVpns = vpns
    }

    function showLevel(kind, value, muted) {
        if (levelsReady && prefs.show.levels && !island.open)
            root.alert({ kind: kind, value: value, muted: muted }, 1500)
    }
    Connections {
        target: soundSource.defaultOutput
        function onVolumeChanged() { root.showLevel("volume", soundSource.defaultOutput.volume / 65536 * 100, soundSource.defaultOutput.muted) }
        function onMutedChanged() { root.showLevel("volume", soundSource.defaultOutput.volume / 65536 * 100, soundSource.defaultOutput.muted) }
    }

    ClockLink { id: clockLink }
    // What rings in Waldrich Clock stays on show until it is answered, there or here: with Do Not Disturb
    // too, and in place of the open panel. Another alert only covers it for its moment.
    readonly property string ringKey: timerModel.rings.map(r => r.id).join()
    onRingKeyChanged: {
        answered = false
        if (ringKey) {
            island.open = false
            addonBar.closePopup()
        }
        if (island.alert !== null && island.alert.ring)
            island.alert = null
        else
            flushAlerts()
    }
    // Clicked, and the clock hasn't said yet that it's silent.
    property bool answered: false
    Timer {
        interval: 2000
        running: root.answered
        onTriggered: {
            root.answered = false
            root.flushAlerts()
        }
    }
    TimerModel {
        id: timerModel
        link: clockLink
        onFinished: Notifier.timerDone()
        onPhaseFinished: (ended, next) => {
            const m = L.pomodoroMessage(ended, next, next === "work" ? workMinutes : next === "longBreak" ? longBreakMinutes : breakMinutes)
            Notifier.timerDone(m.title, m.body)
        }
    }

    WeatherSource {
        id: weatherSource
        override: prefs.weather.city !== ""
            ? { latitude: prefs.weather.latitude, longitude: prefs.weather.longitude, city: prefs.weather.city, country: prefs.weather.country }
            : null
        fahrenheit: prefs.weather.fahrenheit
        onLocated: (lat, lon, countryCode) => {
            if (countryCode)
                prefs.weather.lastCountry = countryCode
            if (prefs.weather.city && !prefs.weather.country && countryCode)
                prefs.weather.country = countryCode
        }
    }

    // Where the weather is for: a city picked in Settings, else the place found by IP, else the last
    // one known. It picks the holidays and the language of the prayers.
    readonly property string country: (prefs.weather.city !== "" ? prefs.weather.country : "") || weatherSource.country || prefs.weather.lastCountry

    readonly property string catholicLanguage: C.language(prefs.catholic.language, Qt.locale().name, country)
    HoursSource {
        id: hoursSource
        prefs: prefs
        language: root.catholicLanguage
    }
    RosaryModel {
        id: rosaryModel
        language: root.catholicLanguage
    }
    // An alert when it's time for one of the Hours; a click opens its text.
    property var firedHours: []
    Timer {
        interval: 15000
        repeat: true
        running: prefs.catholic.hours
        onTriggered: {
            const due = L.hourDue(hoursSource.day(0), Date.now(), root.firedHours)
            if (!due)
                return
            root.firedHours = root.firedHours.concat([L.dayKeyOf(due.ms) + due.key]).slice(-20)
            if (!root.silent())
                root.queueAlert({ kind: "hour", name: due.name, time: L.clockTime(new Date(due.ms), prefs.panel.hour12), link: hoursSource.link(due.key) }, 8000)
        }
    }

    // Public holidays and festivals, from Google's calendar for the chosen country.
    readonly property string holidayCountry: L.holidayCountry(prefs.calendar.holidays, Qt.locale().name, country)
    CalendarSource {
        id: holidaySource
        urls: root.holidayCountry ? [L.holidayUrl(root.holidayCountry)] : []
        refreshMinutes: 24 * 60
    }

    GoogleAccount {
        id: googleAccount
        enabled: prefs.calendar.google
        onRemembered: on => prefs.calendar.google = on
        onBrowserRequested: url => Qt.openUrlExternally(url)
    }

    CalendarSource {
        id: calendarSource
        account: googleAccount
        link: CalendarLink { }
        contacts: contactsLink
        urls: L.toList(prefs.calendar.icsUrls).filter(u => !L.toList(prefs.calendar.disabled).includes(u))
        refreshMinutes: prefs.calendar.refreshMinutes
    }

    LyricsSource {
        id: lyricsSource
        enabled: prefs.behaviour.lyrics
        // The pill asks too, while it shows the current line in place of the title.
        wantedPill: island.wantsLyrics || addonBar.wantsLyrics
        off: L.toList(prefs.behaviour.lyricSourcesOff)
        artist: source.player ? source.player.artist || "" : ""
        title: source.player ? source.player.track || "" : ""
        album: source.player ? source.player.album || "" : ""
        lengthUs: source.player ? source.player.length || 0 : 0
    }

    Loader {
        id: songFinder
        active: prefs.recognition.enabled && root.wanted("music", ["music"])
        sourceComponent: SongFinder { microphone: prefs.recognition.microphone }
    }

    CoverColor {
        id: coverColor
        source: prefs.style.coverTint ? source.artUrl : ""
    }

    PlayerSource {
        id: source
        players: mpris.list
        pauseTimeoutMs: prefs.behaviour.pausedMinutes * 60000
        coverLookup: prefs.behaviour.coverLookup
    }

    // A song starting over (repeat one, previous) seeks to 0, which Plasma doesn't pass on when its
    // copy of the position already reads 0; the player's own Seeked signal is taken straight.
    Connections {
        target: MprisSeeks
        function onSeeked(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title)
                island.songClock.moveTo(position)
        }
        // A new song can take a moment to start after it says it's at 0:00, and a player can stall,
        // so the counted time is checked against the player's own while it's shown. Smaller
        // differences are left alone, so the time never twitches.
        function onPositionRead(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title && Math.abs(island.songClock.value - position) > 250000)
                island.songClock.moveTo(position)
        }
    }
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: island.songClock.active && island.songClock.player !== null
        onTriggered: if (source.player) MprisSeeks.askPosition(source.player.identity || "", source.player.track || "")
    }

    TrayHost {
        id: trayHost
        enabled: A.isOn(root.addonList, "tray")
    }
    ClaudeUsage {
        id: claudeUsage
        enabled: A.isOn(root.addonList, "claude")
    }
    CodexUsage {
        id: codexUsage
        enabled: claudeUsage.enabled
    }
    VirtualDesktops {
        id: virtualDesktops
        enabled: A.isOn(root.addonList, "desktops")
    }
    KdeConnect {
        id: kdeConnect
        enabled: A.isOn(root.addonList, "phone")
    }
    PriceSource {
        id: priceSource
        readonly property var options: root.addonList.find(a => a.id === "prices").options
        // Nobody is looking while the screen is off or an app fills it.
        enabled: A.isOn(root.addonList, "prices") && !addonBar.asleep
        list: options.items
        currency: options.currency
        keys: ({ brapi: prefs.prices.brapi, twelve: prefs.prices.twelve })
        saved: prefs.prices.last
        onEdited: text => prefs.prices.last = text
    }
    NewsSource {
        id: newsSource
        items: priceSource.items
        language: priceSource.options.news
    }
    NvidiaStats {
        id: nvidiaStats
        // How many System tabs are open.
        property int viewers: 0
        enabled: viewers > 0 || A.isOn(root.addonList, "gpu") && !addonBar.asleep
    }
    UserSession { id: userSession }
    Loader {
        id: screenBrightness
        active: root.wanted("screens", ["brightness"])
        sourceComponent: ScreenBrightness { enabled: A.isOn(root.addonList, "brightness") }
    }
    Loader {
        id: nightLight
        active: root.wanted("screens", ["nightlight"])
        sourceComponent: NightLight {}
    }
    Loader {
        id: activeApp
        // Follows every window, so only while the addon is on.
        active: root.menuOn
        sourceComponent: ActiveApp { held: root.active }
    }
    // Everything on screen, drawn at the size chosen in Settings.
    Item {
        id: world
        width: root.width / root.zoom
        height: root.height / root.zoom
        scale: root.zoom
        transformOrigin: Item.TopLeft
        // A window let go into a layout leaves the pointer over the island or an addon. Neither opens
        // by itself until the pointer really moves there.
        HoverHandler {
            enabled: island.settling
            property var from: null
            onHoveredChanged: if (!hovered && from) { from = null; island.settling = false }
            onPointChanged: {
                if (!hovered)
                    return
                const p = point.position
                if (!from)
                    from = Qt.point(p.x, p.y)
                else if (Math.hypot(p.x - from.x, p.y - from.y) > 16) {
                    from = null
                    island.settling = false
                }
            }
        }
        AddonBar {
            id: addonBar
            island: island
            gpu: nvidiaStats
            session: userSession
            app: activeApp.item
            anchors.fill: parent
            addons: root.addonList
            place: prefs.addons.place
            joined: prefs.addons.joined
            gap: prefs.addons.gap
            islandRect: root.islandRect
            closedWidth: island.closedWidth
            alertRect: island.notifying ? Qt.rect((width - island.size.w) / 2, 0, island.size.w, island.size.h + (island.detached ? 12 + island.topBar : island.drop)) : Qt.rect(0, 0, 0, 0)
            pill: root.addonLook === "pill"
            square: root.addonLook === "rect"
            barHeight: prefs.addonHeight
            topBar: root.topBarOn && root.filled
            stripHeight: root.stripHeight
            roundScreen: prefs.topBar.corners && !island.square
            onDoubleClicked: fullScreen.toggleMaximized()
            popupStretch: prefs.addons.popupHeight / 100
            openOnHover: prefs.addons.openOnHover && !island.settling
            cornerRadius: prefs.shape.radius
            earSize: prefs.shape.ears
            fillOpacity: island.fillOpacity
            lightLook: island.lightLook
            theme: island.theme
            hour12: prefs.panel.hour12
            folded: fullScreen.active || island.hiddenByUser
            userIdle: SystemStatus.userIdle
            tray: trayHost
            assistants: [claudeUsage, codexUsage]
            hours: hoursSource
            desktops: virtualDesktops
            phones: kdeConnect
            logs: logsLink
            disks: disksLink
            store: storeLink
            backup: backupLink
            games: gamesLink
            firewall: firewallLink
            prices: priceSource
            news: newsSource
            bluetooth: btWatcher
            network: networkControl
            screens: screenBrightness.item
            night: nightLight.item
            weather: weatherSource
            stats: SystemStats
            status: SystemStatus
            accent: prefs.accent
            accentInk: prefs.accentInk
            calendar: calendarSource
            holidays: holidaySource
            observances: prefs.calendar.observances
            panelOpen: island.open || island.searching || tiles.choosing
            onPopupOpened: id => {
                if (id === "date" || id === "weather")
                    calendarSource.refreshIfStale()
                else if (id === "prices")
                    newsSource.look()
            }
            sidebars: sidebars.item
            onSidebarRequested: side => {
                closePopup()
                sidebars.item.toggle(side)
            }
            onWantsKeyboardChanged: root.updateKeyboard()
            onLinkRequested: url => Qt.openUrlExternally(url)
            onSearchRequested: {
                closePopup()
                shortcuts.searchActivated()
            }
            // Every block reports each step of an animation; once per round is enough.
            onShapesChanged: Qt.callLater(root.updateInputRegion)
        }

        // The island keeps its own space in the middle, however wide the window is.
        Item {
            id: stage
            width: root.islandRoom
            height: parent.height
            anchors.horizontalCenter: parent.horizontalCenter
            focus: true
            Island {
                id: island
                anchors.horizontalCenter: parent.horizontalCenter
                // The pill floats a little below the screen edge.
                y: island.drop
                pill: prefs.style.look === "pill" && !addonBar.topBar
                square: prefs.style.look === "rect"
                topBar: addonBar.stripBottom
                joinedUp: addonBar.joinedUp
                fitAlerts: prefs.notification.fit
                alertWidest: prefs.notification.width
                alertRoom: addonBar.alertRoom
                detachAlerts: prefs.notification.detach
                palette.accent: prefs.accent
                palette.highlightedText: prefs.accentInk
                player: source.player
                playerChoices: source.choices
                onPlayerPicked: p => source.pin(p)
                onVolumeStep: steps => {
                    const out = soundSource.defaultOutput
                    if (!out)
                        return
                    const v = L.volumeAfterSteps(out.volume, steps, 65536)
                    const muted = L.mutedAfter(v, out.muted, steps > 0)
                    out.volume = v
                    if (muted !== out.muted)
                        out.muted = muted
                }
                artUrl: source.artUrl
                highContrast: prefs.look.highContrast === true
                lightTheme: prefs.theme === "light" || (prefs.theme === "system" && Kirigami.Theme.backgroundColor.hslLightness > 0.5)
                customColor: prefs.style.color || "transparent"
                fillOpacity: highContrast ? 1 : L.islandOpacity(prefs.style.opacity, prefs.style.translucent) / 100
                blurBehind: prefs.style.translucent
                onBlurRadiusChanged: root.updateInputRegion()
                onBlurTopRadiusChanged: root.updateInputRegion()
                onBlurEarChanged: root.updateBlur()
                onTranslucentChanged: root.updateBlur()
                onBlurBehindChanged: root.updateBlur()
                audioLevel: prefs.style.liveBars ? soundSource.outputLevel : -1
                pillLyrics: prefs.behaviour.pillLyrics
                coverTinted: coverColor.valid
                coverTint: coverColor.valid ? coverColor.color : "transparent"
                timer: timerModel
                weather: weatherSource
                calendar: calendarSource
                sound: soundSource
                micApps: prefs.show.privacy ? soundSource.recorders : []
                jobs: jobsModel.summary
                games: gamesLink
                onJobCancelRequested: job => job.key === "backup" ? backupLink.stop() : jobWatcher.cancel(job.key, job.waldrichCancel)
                cameraApps: cameraWatcher.apps
                onNotificationClicked: (entry, origin) => WindowActivator.activate(entry, WindowActivator.originHint(origin), true)
                onNotificationAction: (serverId, key, entry, origin) => {
                    notificationWatcher.invokeAction(serverId, key)
                    // The app gets the click but can't raise itself on Wayland; bring its window forward
                    // once it has switched to the right tab or chat.
                    if (key === "default" && entry)
                        Qt.callLater(() => activateLater.activateSoon(entry, origin))
                }
                onRingAnswered: key => {
                    root.answered = true
                    key === "snooze" ? timerModel.snooze() : timerModel.stopRinging()
                }
                onLinkRequested: url => Qt.openUrlExternally(url)
                onImageRequested: url => ImageOpener.open(url)
                convertible: urls => Converter.convertible(urls)
                onConvertRequested: files => Converter.open(files)
                onDiskUsageRequested: disksLink.disks.length ? disksLink.open("") : SystemStatus.openDiskUsage()
                clipboard: clipboardHistory
                notes: notesStore
                todos: todoStore
                vault: vaultLink.item
                graphics: nvidiaStats
                lyrics: lyricsSource
                finder: songFinder.item
                holidays: holidaySource
                observances: prefs.calendar.observances
                onTodoDone: id => todoStore.setDone(id, true)
                history: history
                newNotifications: history.newCount
                onNotificationsLeft: history.leave()
                links: L.parseLinks(prefs.tools.links)
                colors: L.toList(prefs.tools.colors)
                onColorPickRequested: SystemStatus.pickColor()
                onCopyRequested: text => clipboardHistory.copyText(text)
                search: appSearch
                asksClaude: prefs.search.ask && claudeChat.available
                chatMark: conversation.mark
                claudeIcon: root.claudeIcon
                onChatRequested: conversation.restore()
                voice: voiceInput
                onAskRequested: (question, spoken) => {
                    claudeChat.apps = appSearch.installed()
                    chatWindow.comeFrom(chatWindow.islandRect, island.blurRadius, !island.pill)
                    conversation.ask(question, spoken)
                }
                tiling: prefs.tiling.enabled ? tiles : null
                pinned: L.pinnedTabs(prefs.panel.pinned, prefs.panel.extraTool)
                tabsOff: root.tabsOff
                shelfElsewhere: A.isOn(root.addonList, "shelf")
                onPinnedPicked: keys => prefs.panel.pinned = JSON.stringify(keys)
                onQuickHiddenPicked: keys => prefs.quickButtons.hidden = keys
                focus: true
                onWantsKeyboardChanged: root.updateKeyboard()
                onOpenedByKeyboardChanged: root.updateKeyboard()
                musicMoved: addonBar.musicOn
                songElsewhere: addonBar.wantsSong
                barHeight: addonBar.topBar ? root.stripHeight : prefs.shape.height
                alwaysTime: prefs.shape.alwaysTime && !A.withDate(root.addonList, "clock")
                idleWidth: prefs.shape.idleWidth
                compactWidth: prefs.shape.compactWidth
                openWidth: prefs.shape.openWidth
                openHeight: prefs.shape.openHeight
                cornerRadius: prefs.shape.radius
                earSize: prefs.shape.ears
                cycleInterval: prefs.behaviour.cycleSeconds * 1000
                swipeHold: prefs.behaviour.swipeHoldSeconds * 1000
                openOnHover: prefs.behaviour.openOnHover
                quickHidden: L.toList(prefs.quickButtons.hidden)
                panelTime: prefs.panel.time
                panelDate: prefs.panel.date
                hour12: prefs.panel.hour12
                battery: SystemStatus.battery
                charging: SystemStatus.charging
                batteryState: SystemStatus.batteryState
                batteryMinutes: SystemStatus.batteryMinutes
                idleMode: prefs.idle.mode
                glances: ({ events: prefs.idle.events, battery: prefs.idle.battery, time: prefs.idle.time && !A.withDate(root.addonList, "clock"), weather: prefs.idle.weather && !A.withDate(root.addonList, "weather"), updates: prefs.idle.updates, todo: prefs.idle.todo, meetings: prefs.show.meetings })
                hours: prefs.catholic.hours ? hoursSource : null
                rosary: prefs.catholic.rosary ? rosaryModel : null
                updates: updatesWatcher.count
                updatePackages: updatesWatcher.packages
                btDevices: btWatcher.devices
                bluetooth: btWatcher
                network: networkControl
                proxy: proxySettings.item
                screens: screenBrightness.item
                night: nightLight.item
                onUpgradeRequested: updatesWatcher.upgrade()
                idleAnimation: prefs.idle.animation || "builtin:aurora"
                animateOnHoverOnly: prefs.idle.animateOnHoverOnly
                userIdle: SystemStatus.userIdle
                onSettingsRequested: root.showSettings()
                onTourFinished: prefs.behaviour.tourSeen = true
                dnd: SystemStatus.dnd
                onMenuAction: key => {
                    if (key === "dnd-hour") {
                        SystemStatus.setDnd(true)
                        dndHour.restart()
                    } else if (key === "dnd-off") {
                        dndHour.stop()
                        SystemStatus.setDnd(false)
                    } else if (key === "hide-hour") {
                        island.hiddenByUser = true
                        hideHour.restart()
                    } else if (key === "show") {
                        island.hiddenByUser = false
                    } else if (key === "settings") {
                        root.showSettings()
                    }
                }
                onPressedForTrace: root.traceStep("click")
                onPanelReady: {
                    root.traceStep("panel built")
                    root.traceFrame = root.trace
                }
                onOpenChanged: if (open) {
                    root.traceStep("open")
                    // Opening the panel (Meta+N) brings a hidden island back.
                    hiddenByUser = false
                    SystemStatus.refresh()
                    calendarSource.refreshIfStale()
                }
                coveredByFullScreen: fullScreen.active
                onWantsFrontChanged: InputRegion.setLayer(root, wantsFront)
            }
        }
    }

    // The tour waits until startup's burst of alerts is over.
    Timer {
        interval: 4000
        running: !prefs.behaviour.tourSeen
        onTriggered: island.startTour()
    }

    Timer {
        id: activateLater
        interval: 200
        property string entry
        property string origin
        function activateSoon(e, o) {
            entry = e
            origin = o
            restart()
        }
        onTriggered: WindowActivator.activate(entry, WindowActivator.originHint(origin))
    }

    // On a page, or where it was.
    function showSettings(page) {
        if (page)
            settingsWindow.page = settingsWindow.pages.findIndex(p => p.label === page)
        settingsWindow.show()
        settingsWindow.raise()
        settingsWindow.requestActivate()
    }
    // "Pause notifications for 1 hour" and "Hide for 1 hour" from the pill's menu.
    Timer {
        id: dndHour
        interval: 3600000
        onTriggered: SystemStatus.setDnd(false)
    }
    // Turned off elsewhere (Plasma's tray): the hour is over, so it can't end a later pause.
    Connections {
        target: SystemStatus
        function onChanged() { if (!SystemStatus.dnd) dndHour.stop() }
    }
    Timer {
        id: hideHour
        interval: 3600000
        onTriggered: island.hiddenByUser = false
    }

    // A backstop for the charge level; plugging in and pulling the charger arrive from UPower at once.
    Timer {
        interval: 20000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: SystemStatus.refreshBattery()
    }

    // Plasma's edit mode puts its toolbar where the island sits. It sends no change signal, so ask once a second.
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: SystemStatus.refreshEditMode()
    }

    Connections {
        target: SystemStatus
        function onChanged() {
            if (root.started && root.visible === SystemStatus.editMode) {
                island.open = false
                root.closeSidebars()
                root.visible = !SystemStatus.editMode
                root.updateInputRegion()
            }
        }
        function onAboutToScreenshot() {
            island.open = false
            root.closeSidebars()
        }
        function onColorPicked(hex) {
            prefs.tools.colors = L.pushColor(L.toList(prefs.tools.colors), hex)
            clipboardHistory.copyText(L.colorFormats(hex).hex)
            root.alert({ kind: "color", value: hex }, 2500)
        }
        function onBrightnessChanged(percent) { root.showLevel("brightness", percent, false) }
    }

    Component.onCompleted: {
        // The first To-Do version's list, moved over once.
        todoStore.importLegacy()
        updateInputRegion()
        reserve()
        PlasmaSettings.setOsdEnabled(!islandLevels)
        PlasmaSettings.setPopupsEnabled(!islandNotifications)
        if (Qt.application.arguments.indexOf("--settings") >= 0)
            showSettings()
    }
    Connections {
        target: Shell
        function onSettingsRequested() { root.showSettings() }
    }
    // Without the island Plasma shows them itself.
    Connections {
        target: Qt.application
        function onAboutToQuit() {
            if (root.islandLevels)
                PlasmaSettings.setOsdEnabled(true)
            if (root.islandNotifications)
                PlasmaSettings.setPopupsEnabled(true)
        }
    }
}
