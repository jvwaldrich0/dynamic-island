import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "weather.js" as W

// A focus scope, so the focus Main.qml gives the island goes on to the open panel.
FocusScope {
    id: island

    property var player: null
    // The position to show, counted on between the player's own updates.
    readonly property real livePosition: clock.value
    readonly property LivePosition songClock: clock
    LivePosition { id: clock; player: island.player; active: island.mode === "peek" || island.mode === "open" || island.wantsLyrics || island.songElsewhere }
    // Players to pick from in the Music tab (PlayerSource.choices), and the pick.
    property var playerChoices: []
    signal playerPicked(var p)
    // The player's cover as PlayerSource holds it; player.artUrl itself can blink out.
    property string artUrl: ""
    // The cover's colour (CoverColor), when there is one; music controls use musicTint.
    // Theme: light or dark colours for everything inside, and a see-through fill KWin blurs behind.
    property bool lightTheme: false
    // A background colour of the user's own (transparent for the theme's), how opaque the island
    // is (0..1), and whether KWin blurs what shows through.
    property color customColor: "transparent"
    property real fillOpacity: 1
    property bool blurBehind: false
    readonly property bool translucent: fillOpacity < 0.999
    property bool highContrast: false
    readonly property var theme: L.themeColors(lightTheme, customColor.a > 0 ? customColor : "", highContrast)
    // Dark text on a custom colour counts as the light look (it gets the faint edge too).
    readonly property bool lightLook: customColor.a > 0 ? theme.light === true : lightTheme
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.mid: theme.mid
    palette.base: theme.base
    palette.alternateBase: theme.alternateBase
    palette.button: theme.button
    palette.dark: theme.dark
    palette.brightText: theme.brightText
    palette.highlightedText: "#ffffff"
    // What the window's blur should cover: the island's shape while it's visible.
    readonly property real blurRadius: notch.r
    readonly property real blurTopRadius: notch.topR
    readonly property real blurEar: notch.ear
    // Where the outline starts: below the top bar, while there is one.
    readonly property real inBar: notch.y
    // The speakers' level (0..1) for the bars, or -1; wantsLevel says when it's needed.
    property real audioLevel: -1
    readonly property bool wantsLevel: playing && mode === "compact" && activity === "music"
    // The current lyric line takes the title's place on the pill. wantsLyrics says when lyrics
    // are worth asking for; LyricsSource does the asking (and only then).
    property bool pillLyrics: true
    // The music addon is on: the song shows there, and the pill leaves it out.
    property bool musicMoved: false
    // Something outside the island follows the song's time (songClock).
    property bool songElsewhere: false
    readonly property bool wantsLyrics: pillLyrics && playing && mode === "compact" && activity === "music"
    readonly property bool showsLyricLine: wantsLyrics && lyrics !== null && lyrics.state === "synced"
    readonly property string pillLyric: showsLyricLine ? L.lyricTextAt(lyrics.lines, clock.value / 1000) : ""
    // The line's own width, so the pill can grow to fit it rather than scroll it.
    TextMetrics {
        id: lyricMetrics
        font.pixelSize: 12
        font.weight: Font.DemiBold
        text: island.pillLyric
    }
    // The width the compact pill needs for the line, and the most it may take on the screen.
    // 8 + 18 for the cover, 8 either side of the words, 18 for the bars and 10 at the edge.
    readonly property int compactPillWidth: {
        if (!showsLyricLine)
            return compactWidth
        const room = Math.ceil(lyricMetrics.advanceWidth) + 8 + 18 + 8 + 8 + 18 + 10 + 4
        if (room <= compactWidth)
            return compactWidth
        // A line that needs a wider pill gets a little air on either side of it.
        const most = Math.max(compactWidth, (parent ? parent.width : 900) - 20 - indicatorWidth - timeInset)
        return Math.min(room + 24, most)
    }
    property bool coverTinted: false
    property color coverTint: "transparent"
    readonly property color musicTint: coverTinted ? coverTint : palette.accent
    Behavior on coverTint { ColorAnimation { duration: Motion.ms(400) } }
    property var timer: null
    property var weather: null
    property var calendar: null
    property var sound: null
    property var clipboard: null
    property var notes: null
    property var todos: null
    // VaultLink, for the panel's Passwords tab.
    property var vault: null
    // NvidiaStats, for the panel's System tab.
    property var graphics: null
    property var lyrics: null
    // SongFinder, null while it's off.
    property var finder: null
    // Holiday calendar (CalendarSource) for the panel's calendar and Up next.
    property var holidays: null
    property bool observances: true
    // Ticks a task off from the idle pill.
    signal todoDone(string id)
    // NotificationHistory for the Notifications tab, and its new count for the tab's badge.
    property var history: null
    property int newNotifications: 0
    // The amber chip only joins the glances: an animation or an empty pill stays as it is.
    readonly property bool showHistoryChip: mode === "idle" && idleMode === "glances" && newNotifications > 0 && !tabsOff.includes("notifications")
    readonly property real historyChipWidth: showHistoryChip ? historyChip.width + 8 : 0
    signal notificationsLeft()
    property var pinned: L.pinnedTabs("", "clipboard")
    // The panel's tabs switched off (L.tabsOff). What would open one opens Home.
    property var tabsOff: []
    function tabFor(key) { return tabsOff.includes(key) ? "home" : key }
    // The Shelf addon is on, so files can be kept without its tab.
    property bool shelfElsewhere: false
    readonly property bool takesFiles: !tabsOff.includes("shelf") || shelfElsewhere
    signal pinnedPicked(var keys)
    signal quickHiddenPicked(var keys)
    // The clipboard and notes tabs need typing; the rest of the time the island never takes the keyboard.
    readonly property bool wantsKeyboard: searching || open && panelLoader.item !== null && (panelLoader.item.wantsKeyboard || openedByKeyboard)
    property bool systemControls: true
    property bool open: false
    readonly property bool hovered: hover.hovered
    // Not named `state`: Item already has a `state` property.
    readonly property bool timerActive: timer !== null && (timer.running || timer.paused)
    readonly property var activities: L.activities(island.playing && !musicMoved, timerActive, jobs.count > 0, game !== null)
    property int current: 0
    readonly property string activity: activities.length > 0 ? activities[current % activities.length] : ""
    property int cycleInterval: 6000
    property int swipeHold: 15000
    property int idleWidth: 180
    property int compactWidth: 260
    property int openWidth: 860
    property int openHeight: 420
    property int barHeight: 32
    property int cornerRadius: 12
    property int earSize: 8
    // Floating capsule instead of a notch joined to the top edge.
    property bool pill: false
    // On the edge like the notch, with straight corners and no curves.
    property bool square: false
    // A notification comes off the top edge as a pill of its own, and goes back into it after.
    property bool detachAlerts: false
    readonly property bool notifying: mode === "alert" && alert.kind === "notification"
    readonly property bool detached: detachAlerts && !pill && notifying
    // How far below the top edge the island is; follows the notch/pill morph.
    readonly property real drop: L.FLOAT_GAP * notch.look + (12 + topBar) * lift
    // How much of the top the bar takes (AddonBar.stripBottom), and whether the island is part of it.
    // Then only what hangs below the bar has an outline, and a notification comes off its lower edge.
    property real topBar: 0
    property bool joinedUp: false
    // 0 on the edge, 1 hanging free. stretch is the pull just before it lets go.
    property real lift: 0
    property real stretch: 0
    onDetachedChanged: {
        letGo.stop()
        rejoin.stop()
        if (detached)
            alertView.bounce()
        const next = detached ? letGo : rejoin
        next.start()
    }
    SequentialAnimation {
        id: letGo
        // It grows as a notch first.
        PauseAnimation { duration: Motion.ms(160) }
        ParallelAnimation {
            NumberAnimation { target: notch; property: "off"; to: 1; duration: Motion.ms(420); easing.type: Easing.InOutCubic }
            SequentialAnimation {
                // Its curves at the top are gone by now.
                PauseAnimation { duration: Motion.ms(200) }
                ParallelAnimation {
                    NumberAnimation { target: island; property: "lift"; to: 0.5; duration: Motion.ms(300); easing.type: Easing.InOutQuad }
                    NumberAnimation { target: island; property: "stretch"; to: 1; duration: Motion.ms(300); easing.type: Easing.InOutQuad }
                }
                ParallelAnimation {
                    NumberAnimation { target: island; property: "lift"; to: 1; duration: Motion.ms(380); easing.type: Easing.OutBack; easing.overshoot: 3.2 }
                    NumberAnimation { target: island; property: "stretch"; to: 0; duration: Motion.ms(520); easing.type: Easing.OutElastic; easing.period: 0.5 }
                }
            }
        }
    }
    ParallelAnimation {
        id: rejoin
        NumberAnimation { target: island; property: "lift"; to: 0; duration: Motion.ms(230); easing.type: Easing.InCubic }
        NumberAnimation { target: island; property: "stretch"; to: 0; duration: Motion.ms(120) }
        NumberAnimation { target: notch; property: "off"; to: 0; duration: Motion.ms(480); easing.type: Easing.InOutCubic }
    }
    transform: Scale {
        origin.x: island.width / 2
        xScale: 1 - 0.02 * island.stretch
        yScale: 1 + 0.07 * island.stretch
    }
    property bool openOnHover: false
    property var quickHidden: []
    // Running jobs as JobsModel.summary gives them: { shown, count, percent }.
    property var jobs: ({ shown: [], count: 0, percent: 0 })
    // At most 4 rows when pointed at; past that, 3 rows and a "+N more" row.
    // GamesLink, or null: the game that runs has a turn on the pill.
    property var games: null
    readonly property var game: games && games.state.running && games.state.running[0] || null
    property string gameText: ""
    Timer {
        interval: 15000
        repeat: true
        triggeredOnStart: true
        running: island.showGame
        onTriggered: island.gameText = L.playTime(island.games.clock() - island.game.from)
    }
    readonly property int jobRows: Math.min(jobs.count, 4)
    property bool panelTime: true
    property bool panelDate: true
    property bool hour12: false
    property var now: () => new Date()
    property int battery: -1
    property bool charging: false
    // For the battery ring's tooltip.
    property string batteryState: ""
    property int batteryMinutes: -1
    // "glances", "animation" or "nothing".
    property string idleMode: "glances"
    property var glances: ({ events: true, battery: true, time: true, weather: true, updates: false, todo: true })
    // Repo packages waiting for an update; -1 while unknown. updatePackages lists them.
    property int updates: -1
    property var updatePackages: []
    // Connected Bluetooth devices (BluetoothWatcher.devices).
    property var btDevices: []
    // BluetoothWatcher, for the panel's Bluetooth tab.
    property var bluetooth: null
    // NetworkControl and ProxySettings, for its Network tab.
    property var network: null
    property var proxy: null
    // ScreenBrightness and NightLight, for the panel's Screens tab.
    property var screens: null
    property var night: null
    signal upgradeRequested()
    // A file URL, or "builtin:<name>" for one of IdleArt's animations.
    property string idleAnimation: "builtin:aurora"
    property bool animateOnHoverOnly: true
    // Nobody is using the computer, so nobody is watching the animation.
    property bool userIdle: false
    // HoursSource and RosaryModel, or null while they're off.
    property var hours: null
    property var rosary: null
    property int glanceTick: 0
    readonly property var glance: {
        // Read only so refreshGlance() re-evaluates this binding.
        glanceTick
        const next = calendar && calendar.upNext ? calendar.upNext(1) : []
        return L.idleGlance({
            now: now(), hour12: hour12, show: glances, event: next.length ? next[0] : null,
            battery: battery, charging: charging,
            temperature: weather ? weather.temperature : NaN, updates: updates, devices: btDevices,
            todo: todos && todos.nextOpen && todos.nextOpen.id ? todos.nextOpen : null
        })
    }
    function refreshGlance() { glanceTick++ }

    // The time at the left end of the closed pill whatever else it shows. The idle pill's own
    // clock already does that job, so the two never show together.
    property bool alwaysTime: false
    readonly property bool idleClock: idleMode === "glances" && glance.kind === "clock" && glance.showTime
    readonly property bool showPinnedTime: alwaysTime && (mode === "compact" || mode === "peek" || mode === "alert" || (mode === "idle" && !idleClock))
    // An idle pill with nothing else in it has the time in the middle.
    readonly property bool pinnedTimeAlone: mode === "idle" && (idleMode === "nothing" || (idleMode === "glances" && glance.kind === "none"))
    readonly property real timeInset: chatInset + (showPinnedTime && !pinnedTimeAlone ? Math.ceil(pinnedTime.implicitWidth) + 14 : 0)
    Timer {
        // Fires just after each minute starts, so the time is never behind.
        interval: 60050 - island.now().getTime() % 60000
        running: island.alwaysTime
        onTriggered: {
            island.refreshGlance()
            interval = 60050 - island.now().getTime() % 60000
            restart()
        }
    }
    // A pill never wider than the window it's drawn in, the curves at its top included.
    function fitted(w) { return Math.min(w, (parent && parent.width > 0 ? parent.width : 900) - 20) }
    // A notification as wide as its words need, up to alertWidest and what the addons leave
    // (alertRoom); past that it gets more lines. Narrower than 280 there's no reading it.
    property bool fitAlerts: false
    property int alertWidest: 640
    property real alertRoom: 900
    readonly property real alertLimit: Math.max(280, Math.floor(Math.min(fitted(alertWidest), alertRoom))) - timeInset
    // How wide the island is while nothing else is going on.
    readonly property real closedWidth: activities.length > 0 ? sizes.compact.w : sizes.idle.w
    function withTime(s) { return { w: fitted(s.w + timeInset), h: s.h, r: s.r } }
    signal settingsRequested()
    // Bring the app forward (its window showing the site, for a browser), starting it if it isn't open.
    signal notificationClicked(string desktopEntry, string origin)
    // First-run tour: a card per step of L.TOUR, until finished or skipped.
    property bool tourActive: false
    property int tourStep: 0
    signal tourFinished()
    function startTour() {
        open = false
        menuOpen = false
        tourStep = 0
        tourActive = true
    }
    function nextTourStep() {
        if (tourStep + 1 < L.TOUR.length) {
            tourStep++
        } else {
            tourActive = false
            tourFinished()
        }
    }
    function skipTour() {
        tourActive = false
        tourFinished()
    }

    // Right-click menu. Its timer rows start the timer here; the rest go out as menuAction(key).
    property bool menuOpen: false
    property bool dnd: false
    // Folded into a sliver at the top edge, like behind a full-screen app, until shown again.
    property bool hiddenByUser: false
    readonly property var menuRows: L.pillMenu({ dnd: dnd, hidden: hiddenByUser })
    signal menuAction(string key)
    // For `--trace`: a press on the pill, and the panel finished building.
    signal pressedForTrace()
    signal panelReady()
    function pickMenu(key, minutes) {
        menuOpen = false
        if (key === "timers") {
            if (timer)
                timer.start(minutes)
            return
        }
        menuAction(key)
    }
    // One of a notification's own actions: a button on its alert, or "default" for a click on it.
    signal notificationAction(int serverId, string key, string desktopEntry, string origin)
    // Scrolling up or down over the closed pill: steps of 5% speaker volume, positive is louder.
    signal volumeStep(int steps)
    // "snooze" or "stop", on the alert of what rings in Waldrich Clock.
    signal ringAnswered(string key)
    signal linkRequested(string url)
    signal jobCancelRequested(var job)
    signal imageRequested(string url)
    signal diskUsageRequested()

    // Tiling, while windows can be dragged here: the island turns into the layouts to drop them on.
    property var tiling: null
    // The pointer is still on the island after a drop; that isn't someone pointing at it.
    property bool settling: false
    Connections {
        target: island.tiling
        function onChoosingChanged() {
            if (!island.tiling.choosing)
                return
            island.open = false
            island.menuOpen = false
        }
    }

    // A short alert (volume, notification, device, charger, colour) that takes over the closed pill.
    property var alert: null
    function showAlert(a, ms) {
        sliverWidth = L.alertSize(a.kind, barHeight, cornerRadius, a).w * 0.4
        alert = a
        alertTimer.interval = ms
        alertTimer.restart()
    }
    // AppSearch, and whether the island is its search box now.
    property var search: null
    property bool searching: false
    // Claude answers what the search doesn't find; the answers have a window of their own.
    property bool asksClaude: false
    // For Sparkle.
    property string claudeIcon: ""
    // spoken: said into the microphone, not typed.
    signal askRequested(string question, bool spoken)
    // VoiceInput. Speaking happens in the search box.
    property var voice: null
    function toggleVoice() {
        if (!searching)
            toggleSearch()
        if (searchLoader.item)
            searchLoader.item.listen()
    }
    // A conversation waiting in the island (Conversation.mark), and a click on its star.
    property string chatMark: ""
    signal chatRequested()
    readonly property real chatInset: chatMark ? 28 : 0
    function toggleSearch() {
        if (!search || searching) {
            searching = false
            return
        }
        runChosen()
        open = false
        menuOpen = false
        alert = null
        search.prepare()
        searching = true
    }
    onSearchingChanged: {
        if (searching) {
            // Over the panel's own focus, which it gets back after.
            searchLoader.forceActiveFocus()
        } else {
            if (voice)
                voice.cancel()
            panelLoader.focus = true
            if (!chosen)
                search.clear()
        }
    }
    // Closing gives the keyboard back to the window that had it. That has to be over before another
    // window is asked for, or the old one ends up in front of it.
    property var chosen: null
    function choose(what) {
        chosen = what
        searching = false
        chosenTimer.restart()
    }
    function runChosen() {
        if (!chosen)
            return
        const it = chosen
        chosen = null
        chosenTimer.stop()
        if (it.app)
            search.launch(it.key)
        else
            search.run(it.key, it.action)
        search.clear()
    }
    Timer { id: chosenTimer; interval: 80; onTriggered: island.runChosen() }
    onTourActiveChanged: if (tourActive) searching = false

    // Opened with Meta+N: the pointer is usually elsewhere, so hover-out only closes it once
    // the pointer has been on the panel (touched).
    property bool openedByKeyboard: false
    property bool touched: false
    // Opens straight to a tab from a shortcut (clipboard history), or closes when it's showing.
    function openTabFromKeyboard(key) {
        const tab = tabFor(key)
        if (open && panelLoader.item && panelLoader.item.tab === tab) {
            open = false
            return
        }
        openedByKeyboard = true
        requestedTab = tab
        if (open && panelLoader.item)
            panelLoader.item.tab = tab
        open = true
        if (panelLoader.item)
            panelLoader.item.focusTab()
    }
    // Open for a moment, on a tab as tall as the panel gets, while its size is being chosen in Settings.
    function previewOpen() {
        if (searching || tourActive)
            return
        previewing.restart()
        const tall = ["system", "music", "timer", "mixer", "todo", "links", "shelf", "color"].find(k => !tabsOff.includes(k)) || "home"
        if (!open) {
            requestedTab = tall
            open = true
        } else if (panelLoader.item && panelLoader.item.fitHeight > 0) {
            panelLoader.item.tab = tall
        }
    }
    Timer { id: previewing; interval: 1500 }
    function toggleFromKeyboard() {
        if (open) {
            open = false
            return
        }
        openedByKeyboard = true
        open = true
    }
    onHoveredChanged: if (open && hovered) touched = true
    onOpenChanged: {
        if (!open) {
            openedByKeyboard = false
            touched = false
        }
        if (open) {
            alert = null
            menuOpen = false
            searching = false
        } else {
            requestedTab = ""
            if (flyer.visible)
                landCover()
        }
    }
    Timer {
        id: alertTimer
        // A notification stays while the pointer is on it.
        onTriggered: island.hovered && island.alert && island.alert.kind === "notification" ? restart() : island.alert = null
    }

    property var micApps: []
    property var cameraApps: []
    // File URLs dropped on the island, held until dragged out or removed.
    property var shelf: []
    property var convertible: urls => []
    signal convertRequested(var files)
    property var links: []
    property var colors: []
    signal colorPickRequested()
    signal copyRequested(string text)
    property string requestedTab: ""
    function addToShelf(urls) {
        shelf = shelf.concat(urls.filter(u => !shelf.includes(u)))
        if (tabsOff.includes("shelf"))
            return
        requestedTab = "shelf"
        open = true
        if (panelLoader.item)
            panelLoader.item.tab = "shelf"
    }
    // With the battery ring showing, the mic dot sits inside it instead of taking its own space.
    readonly property bool micInRing: micApps.length > 0 && batteryRing.visible
    readonly property bool showIndicators: (micApps.length > 0 && !micInRing) || cameraApps.length > 0 || showShelfCount
    readonly property bool showShelfCount: shelf.length > 0 && takesFiles
    readonly property real indicatorWidth: showIndicators ? indicators.implicitWidth + 10 : 0
    readonly property bool cyclePaused: swipePause.running
    property int wheelAccum: 0
    property bool swipeUsed: false
    readonly property string mode: L.islandState(activities.length > 0, hovered, open, alert !== null, menuOpen, tourActive, tiling !== null && tiling.choosing, searching)
    readonly property bool playing: player !== null && player.playbackStatus === L.Status.Playing

    // The music peek is taller when the song has a length, to fit its seek bar.
    readonly property bool peekHasBar: activity === "music" && player !== null && player.length > 0

    readonly property var sizes: ({
        idle: { w: fitted((idleMode !== "glances" ? idleWidth
                    : glance.kind === "event" ? Math.max(idleWidth, glance.link ? 290 : 230)
                    : glance.kind === "todo" ? Math.max(idleWidth, 250)
                    : glance.kind === "deviceLow" ? Math.max(idleWidth, 230)
                    : glance.kind === "clock" && glance.showBattery && glance.showTime && glance.showWeather ? Math.max(idleWidth, 200) + (glance.updates > 0 ? 44 : 0)
                    : glance.kind === "clock" && glance.updates > 0 ? Math.max(idleWidth + 44, glanceRow.implicitWidth + 24)
                    : glance.kind === "clock" ? Math.max(idleWidth, glanceRow.implicitWidth + 24)
                    : idleWidth) + indicatorWidth + historyChipWidth + timeInset), h: barHeight, r: cornerRadius },
        compact: { w: fitted(compactPillWidth + indicatorWidth + timeInset), h: barHeight, r: cornerRadius },
        // Music is wider for its previous / play-pause / next buttons. Never narrower than the pill
        // it grows from, or lower, or it would shrink away from the pointer.
        peek: activity === "jobs" ? { w: fitted(Math.max(360, compactWidth) + timeInset), h: Math.max(barHeight, 22 + jobRows * 42), r: 20 }
            : { w: fitted(Math.max(activity === "music" ? 390 : 330, compactWidth) + timeInset), h: Math.max(barHeight, peekHasBar ? 78 : 60), r: peekHasBar ? 24 : 20 },
        // 14 + 18: panelLoader's top and bottom margins.
        tour: { w: 420, h: 116, r: 26 },
        tiles: tiling ? { w: tiling.grid.w, h: tiling.grid.h, r: 26 } : { w: idleWidth, h: barHeight, r: cornerRadius },
        search: { w: fitted(660), h: searchLoader.item ? searchLoader.item.fitHeight : 64, r: 26 },
        menu: { w: 290, h: 16 + menuRows.length * 36, r: 22 },
        open: { w: Math.min(Math.max(openWidth, idleWidth, compactWidth), (parent && parent.width > 0 ? parent.width : 900) - 40),
                h: panelLoader.item && panelLoader.item.fitHeight > 0 ? panelLoader.item.fitHeight + 14 + 18 : Math.min(openHeight, parent && parent.height > 0 ? parent.height - 20 : openHeight), r: 30 }
    })
    // Behind a full-screen app the pill folds into a sliver at the top edge; an alert grows out of it.
    property bool coveredByFullScreen: false
    property real sliverWidth: 120
    readonly property bool tucked: (coveredByFullScreen || hiddenByUser) && (mode === "idle" || mode === "compact" || mode === "peek")
    readonly property var size: mode === "alert" && alertView.fits ? { w: alertView.fitWidth + timeInset, h: alertView.fitHeight, r: alertView.fitHeight > 64 ? 24 : 22 }
                              : mode === "alert" ? withTime(L.alertSize(alert.kind, barHeight, cornerRadius, alert))
                              : tucked ? { w: sliverWidth, h: 0, r: 6 }
                              : sizes[mode]
    // In front of the full-screen app while it has something to show, until it has folded away, and
    // of the tiles drawn over the screen.
    readonly property bool wantsFront: (coveredByFullScreen && (open || searching || alert !== null || height > 0.5)) || (tiling !== null && (tiling.dragging || tiling.flashing))

    width: size.w
    height: size.h
    // Tucked behind a full-screen app the pill is a zero-height sliver; its contents mustn't spill out.
    clip: tucked

    // Folding away uses no spring, so it never dips below the top edge. A pill growing or
    // shrinking for a lyric line settles quietly instead.
    Behavior on width {
        NumberAnimation {
            duration: Motion.ms(island.showsLyricLine ? 240 : (island.tucked ? 260 : 420))
            easing.type: island.showsLyricLine ? Easing.OutCubic : (island.tucked ? Easing.InCubic : Easing.OutBack)
            easing.overshoot: 1.2
        }
    }
    // A list that changes with every letter shouldn't bounce each time.
    readonly property bool calmHeight: tucked || (searchLoader.item !== null && searchLoader.item.settled)
    Behavior on height { NumberAnimation { duration: Motion.ms(island.calmHeight ? 260 : 420); easing.type: island.tucked ? Easing.InCubic : island.calmHeight ? Easing.OutCubic : Easing.OutBack; easing.overshoot: 1.2 } }

    // The position timer only runs while playing, so fetch once on open.
    onModeChanged: {
        if ((mode === "open" || mode === "peek") && player && player.updatePosition)
            player.updatePosition()
        // Whether the cover was on the pill just before the panel opened, for its flight in.
        if (mode !== "open" && mode !== "alert")
            musicWasShown = musicShown
    }

    function step(dir) {
        if (activities.length > 1)
            current = ((current + dir) % activities.length + activities.length) % activities.length
    }

    HoverHandler { id: hover }

    // Keeps the clock and "in N min" current; cheap enough not to align to the minute.
    Timer {
        interval: 15000
        repeat: true
        running: island.mode === "idle" && island.idleMode === "glances"
        onTriggered: island.refreshGlance()
    }
    Connections {
        target: island.calendar && island.calendar.changed ? island.calendar : null
        ignoreUnknownSignals: true
        function onChanged() { island.refreshGlance() }
    }

    Timer {
        interval: island.cycleInterval
        repeat: true
        running: island.activities.length > 1 && island.mode === "compact" && !island.cyclePaused
        onTriggered: island.step(1)
    }

    // A swipe holds the chosen activity on screen for a while before cycling resumes.
    Timer {
        id: swipePause
        interval: island.swipeHold
    }

    // A swipe ends once wheel events stop for a moment; until then it can step only once.
    Timer {
        id: swipeEnd
        interval: 250
        onTriggered: {
            island.swipeUsed = false
            island.wheelAccum = 0
        }
    }

    // Layer-shell surfaces get no clicks outside their input region, so the open
    // island closes when the pointer stays away for a moment instead.
    Timer {
        interval: 300
        running: island.openOnHover && island.hovered && !island.settling && !island.open && !island.menuOpen && island.mode !== "tour"
        onTriggered: island.open = true
    }

    // The menu closes once the pointer has left it for a moment.
    Timer {
        interval: 500
        running: island.menuOpen && !island.hovered
        onTriggered: island.menuOpen = false
    }

    Timer {
        id: closeTimer
        interval: 600
        // Stays open while typing a note or a search, even with the pointer elsewhere.
        running: island.open && !island.hovered && !previewing.running && !(panelLoader.item && panelLoader.item.typing)
                 && (!island.openedByKeyboard || island.touched)
        onTriggered: island.open = false
    }

    Timer {
        interval: 1000
        repeat: true
        // The music peek has a seek bar too.
        running: (island.mode === "open" || island.musicShown && island.mode === "peek" || island.songElsewhere) && island.playing
        onTriggered: island.player.updatePosition()
    }

    // What still holds a notification to the top edge as it lets go: it narrows from both ends to a
    // thread in the middle, and parts.
    Shape {
        id: neck
        objectName: "islandNeck"
        readonly property real gap: island.lift > 0 ? Math.max(0, island.drop - L.FLOAT_GAP * notch.look - island.topBar) : 0
        readonly property real held: Math.max(0, 1 - gap / 9)
        readonly property real waist: Math.max(0, (width / 2 - notch.topR) * held * held)
        readonly property real foot: Math.min(width / 2 - notch.topR, waist + 2.2 * gap * held)
        visible: gap > 0.05 && held > 0
        y: -gap
        width: parent.width
        height: gap
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: notch.fill
            strokeWidth: -1
            startX: neck.width / 2 - neck.foot; startY: 0
            PathLine { x: neck.width / 2 + neck.foot; y: 0 }
            PathQuad { x: neck.width / 2 + neck.foot; y: neck.gap; controlX: neck.width / 2 + 2 * neck.waist - neck.foot; controlY: neck.gap / 2 }
            PathLine { x: neck.width / 2 - neck.foot; y: neck.gap }
            PathQuad { x: neck.width / 2 - neck.foot; y: 0; controlX: neck.width / 2 - 2 * neck.waist + neck.foot; controlY: neck.gap / 2 }
        }
    }

    // Notch: flush with the screen top, with small curves into the panel. Pill: four rounded corners. Rect: neither.
    // Switching shrinks the curves away first, then rounds the top corners.
    NotchShape {
        id: notch
        objectName: "islandShape"
        // 0 is notch, 1 is pill.
        readonly property real p: Math.max(look, off)
        // As chosen in Settings, and for a notification that came off the edge.
        property real look: island.pill ? 1 : 0
        property real off: 0
        Behavior on look { NumberAnimation { duration: Motion.ms(450); easing.type: Easing.InOutCubic } }
        property real notchR: island.size.r
        // A capsule while closed; what opens from a tall one keeps its own corners.
        property real pillR: Math.min(island.size.h / 2, island.size.h > island.barHeight ? island.size.r : Math.max(island.size.r, island.barHeight / 2))
        Behavior on notchR { NumberAnimation { duration: Motion.ms(350) } }
        Behavior on pillR { NumberAnimation { duration: Motion.ms(350) } }
        // 1 with straight corners.
        property real straight: island.square ? 1 : 0
        Behavior on straight { NumberAnimation { duration: Motion.ms(450); easing.type: Easing.InOutCubic } }
        readonly property real round: notchR + (pillR - notchR) * p
        readonly property real topShare: Math.max(0, 2 * p - 1)
        // The corners of one side never need more than its height.
        r: Math.min(round + (L.RECT_RADIUS - round) * straight, hanging ? height * 0.6 : (height - ear) / (1 + topShare))
        ear: Math.min(island.earSize * Math.max(0, 1 - 2 * p) * (1 - straight), height * (hanging ? 0.4 : 0.5))
        topR: r * topShare
        // Coming off the bar it's whole again: cut in two there, the seam would show as it moves.
        // It covers the bar's own faint edge.
        y: island.joinedUp && off === 0 && island.lift === 0 ? Math.min(island.height, Math.max(0, island.topBar - island.drop - (island.lightLook && island.height > island.topBar + 1 ? 1 : 0))) : 0
        width: parent.width
        height: parent.height - y
        hanging: y > 0
        visible: height > 0 || !hanging
        fill: Qt.rgba(island.palette.window.r, island.palette.window.g, island.palette.window.b, island.fillOpacity)
        // A thin edge in the cover's colour while the music turn shows; a faint one in the light theme.
        readonly property bool tintEdge: island.coverTinted && island.musicShown
        edged: tintEdge || island.lightLook
        edge: tintEdge ? Qt.rgba(island.coverTint.r, island.coverTint.g, island.coverTint.b, 0.55) : Qt.rgba(0, 0, 0, 0.14)
    }

    readonly property bool musicShown: activity === "music" && player !== null && (mode === "compact" || mode === "peek")
    property real verticalAccum: 0
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onPressed: island.pressedForTrace()
        onClicked: mouse => {
            if (island.mode === "tiles" || island.mode === "search")
                return
            if (island.mode === "tour")
                return
            if (mouse.button === Qt.RightButton) {
                if (!island.open) {
                    island.menuOpen = !island.menuOpen
                }
                return
            }
            if (island.mode === "menu") {
                island.menuOpen = false
                return
            }
            if (mouse.button === Qt.MiddleButton) {
                if (island.player && !island.open)
                    island.player.PlayPause()
                return
            }
            if (island.mode === "alert" && island.alert.kind === "notification") {
                // The app's own default action opens the right chat or page; otherwise just the app.
                if (island.alert.hasDefault && island.alert.serverId > 0)
                    island.notificationAction(island.alert.serverId, "default", island.alert.desktopEntry || "", island.alert.origin || "")
                else if (island.alert.image)
                    island.imageRequested(island.alert.image)
                else
                    island.notificationClicked(island.alert.desktopEntry || "", island.alert.origin || "")
                island.alert = null
                return
            }
            if (island.mode === "alert" && (island.alert.kind === "event" || island.alert.kind === "quake" || island.alert.kind === "hour") && island.alert.link) {
                island.linkRequested(island.alert.link)
                island.alert = null
                return
            }
            if (island.mode === "alert" && island.alert.kind === "disk") {
                island.diskUsageRequested()
                island.alert = null
                return
            }
            if (island.mode === "alert" && ["cpu", "memory", "heat"].includes(island.alert.kind)) {
                island.alert = null
                island.openTabFromKeyboard("system")
                return
            }
            if (island.mode === "alert" && island.alert.kind === "job") {
                if (island.alert.ok && island.alert.image)
                    island.imageRequested(island.alert.image)
                else if (island.alert.ok && island.alert.folder)
                    island.linkRequested(island.alert.folder)
                island.alert = null
                return
            }
            island.open = true
        }
        onWheel: wheel => {
            if (island.open || island.searching) {
                wheel.accepted = false
                return
            }
            // Up and down: volume, or minutes on the timer's turn. Sideways: switch turns.
            if (Math.abs(wheel.angleDelta.y) > Math.abs(wheel.angleDelta.x)) {
                const v = L.wheelSteps(island.verticalAccum, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
                island.verticalAccum = v.accum
                if (v.steps === 0)
                    return
                if (island.activity === "timer" && island.timerActive && (island.mode === "compact" || island.mode === "peek")) {
                    const t = island.timer
                    const add = L.timerStepMinutes(t.paused ? t.pausedRemainingMs : t.remainingMs, v.steps)
                    if (add !== 0)
                        t.addMinutes(add)
                } else {
                    island.volumeStep(v.steps)
                }
                return
            }
            swipeEnd.restart()
            if (island.swipeUsed)
                return
            const r = L.wheelSteps(island.wheelAccum, -wheel.angleDelta.x)
            island.wheelAccum = r.accum
            if (r.steps !== 0) {
                island.swipeUsed = true
                island.step(r.steps > 0 ? 1 : -1)
                swipePause.restart()
            }
        }
    }

    Slide {
        inset: island.timeInset
        shown: island.mode === "idle" && island.idleMode !== "nothing"

        Row {
            id: glanceRow
            objectName: "glanceRow"
            visible: island.idleMode === "glances" && island.glance.kind !== "none"
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -(island.indicatorWidth + island.historyChipWidth) / 2 - (batteryRing.visible ? 10 : 0)
            spacing: 7
            readonly property string kind: island.glance.kind
            readonly property color tint: kind === "event" ? palette.accent : kind === "batteryLow" || kind === "deviceLow" ? "#ff6b6b" : palette.windowText

            // The next task: tick the circle to mark it done.
            Rectangle {
                objectName: "glanceTodoCheck"
                visible: parent.kind === "todo"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                radius: 7
                readonly property color tint: ["", palette.accent, "#4180ff", "#ff9f0a", "#ff5d55"][island.glance.priority || 1]
                color: todoCheckArea.containsMouse ? tint : Qt.alpha(tint, 0.15)
                border.color: tint
                border.width: 1.5
                Text {
                    anchors.centerIn: parent
                    visible: todoCheckArea.containsMouse
                    text: "✓"
                    color: "#ffffff"
                    font.pixelSize: 9
                }
                MouseArea {
                    id: todoCheckArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: island.todoDone(island.glance.id)
                }
            }
            Kirigami.Icon {
                visible: parent.kind !== "clock" && parent.kind !== "todo"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: parent.kind === "event" ? "view-calendar"
                      : parent.kind === "deviceLow" ? island.glance.icon
                      : "battery-010"
                color: parent.tint
                isMask: true
            }
            Text {
                objectName: "glanceTitle"
                visible: parent.kind !== "clock"
                width: Math.min(implicitWidth, island.width - 110 - island.historyChipWidth - island.timeInset)
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.title || ""
                color: parent.kind === "batteryLow" || parent.kind === "deviceLow" ? "#ff8a8a" : palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                elide: Text.ElideRight
            }
            Text {
                objectName: "glanceDetail"
                visible: parent.kind !== "clock"
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.detail || ""
                color: island.glance.late ? "#ff6b6b" : palette.placeholderText
                font.pixelSize: 12
            }

            Rectangle {
                objectName: "glanceJoin"
                visible: parent.kind === "event" && !!island.glance.link && island.glances.meetings !== false
                anchors.verticalCenter: parent.verticalCenter
                width: joinText.implicitWidth + 20
                height: 20
                radius: 10
                color: joinArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
                Text {
                    id: joinText
                    anchors.centerIn: parent
                    text: "Join"
                    color: palette.highlightedText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: joinArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    onClicked: island.linkRequested(island.glance.link)
                }
            }

            Text {
                objectName: "glanceTime"
                visible: parent.kind === "clock" && island.glance.showTime
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.time || ""
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Rectangle {
                visible: parent.kind === "clock" && island.glance.showTime && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: palette.dark
            }
            Kirigami.Icon {
                visible: parent.kind === "clock" && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: W.describe(island.weather ? island.weather.code : -1).icon
                color: palette.windowText
                isMask: true
            }
            Text {
                objectName: "glanceWeather"
                visible: parent.kind === "clock" && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                text: island.weather ? island.weather.temperature + "°" : ""
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Rectangle {
                visible: parent.kind === "clock" && island.glance.updates > 0 && (island.glance.showTime || island.glance.showWeather)
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: palette.dark
            }
            Kirigami.Icon {
                visible: parent.kind === "clock" && island.glance.updates > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: "update-none"
                fallback: "view-refresh"
                color: palette.windowText
                isMask: true
            }
            Item {
                visible: parent.kind === "clock" && island.glance.updates > 0
                anchors.verticalCenter: parent.verticalCenter
                width: updatesCount.implicitWidth
                height: updatesCount.implicitHeight
                Text {
                    id: updatesCount
                    objectName: "glanceUpdates"
                    text: island.glance.updates || ""
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                // Opens the list of updates; covers the icon before the count too.
                MouseArea {
                    objectName: "glanceUpdatesArea"
                    anchors.fill: parent
                    anchors.margins: -8
                    anchors.leftMargin: -26
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        island.requestedTab = "updates"
                        island.open = true
                    }
                }
            }
        }

        // Battery level as a ring at the right end; green while plugged in.
        Shape {
            id: batteryRing
            objectName: "batteryRing"
            visible: island.idleMode === "glances" && island.glance.kind === "clock" && !!island.glance.showBattery
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            readonly property string tip: L.batteryTooltip(island.battery, island.batteryState, island.batteryMinutes)
                + (island.micInRing ? "\n" + L.privacyText(island.micApps, []) : "")
            // Point at the ring for the battery's details.
            HoverHandler {
                id: batteryHover
                margin: 6
            }
            readonly property bool tipShown: batteryHover.hovered
            QQC.ToolTip.visible: tipShown
            QQC.ToolTip.text: tip
            QQC.ToolTip.delay: 300
            ShapePath {
                fillColor: "transparent"
                strokeColor: palette.dark
                strokeWidth: 2.2
                PathAngleArc { centerX: 7; centerY: 7; radiusX: 5.5; radiusY: 5.5; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: island.charging ? "#30d158" : palette.windowText
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 7; centerY: 7; radiusX: 5.5; radiusY: 5.5
                    startAngle: -90
                    sweepAngle: 360 * Math.max(0, Math.min(100, island.battery)) / 100
                    Behavior on sweepAngle { NumberAnimation { duration: Motion.ms(400); easing.type: Easing.OutCubic } }
                }
            }
            // The mic dot, drawn by the ring itself so both share the exact centre.
            ShapePath {
                fillColor: island.micInRing ? "#ff9f0a" : "transparent"
                strokeColor: "transparent"
                PathAngleArc { centerX: 7; centerY: 7; radiusX: 2.6; radiusY: 2.6; startAngle: 0; sweepAngle: 360 }
            }
        }

        // Same shape as the jobs chip, in amber, so new notifications never read as a download or the battery.
        Rectangle {
            id: historyChip
            objectName: "historyChip"
            visible: island.showHistoryChip
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: batteryRing.visible ? batteryRing.left : parent.right
            anchors.rightMargin: batteryRing.visible ? 8 : 12 + island.indicatorWidth
            width: historyRow.implicitWidth + 12
            height: 18
            radius: 9
            color: historyArea.containsMouse ? "#4a3815" : "#33270f"
            // Opens the Notifications tab.
            MouseArea {
                id: historyArea
                objectName: "historyChipArea"
                anchors.fill: parent
                anchors.margins: -5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    island.requestedTab = "notifications"
                    island.open = true
                }
            }
            Row {
                id: historyRow
                anchors.centerIn: parent
                spacing: 4
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11
                    height: 11
                    source: "notifications"
                    color: "#ffb340"
                    isMask: true
                }
                Text {
                    objectName: "historyChipText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: island.newNotifications
                    color: "#ffb340"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        IdleArt {
            objectName: "idleArt"
            visible: island.idleMode === "animation" && island.idleAnimation.startsWith("builtin:")
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            name: visible ? island.idleAnimation.slice(8) : ""
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered) && !Motion.reduced
        }

        AnimatedImage {
            objectName: "idleAnimation"
            visible: island.idleMode === "animation" && !island.idleAnimation.startsWith("builtin:")
            anchors.centerIn: parent
            width: parent.width - 24
            height: island.height - 8
            fillMode: Image.PreserveAspectFit
            source: visible ? island.idleAnimation : ""
            // Playing all day keeps the GPU awake, so by default it only plays under the pointer.
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered) && !Motion.reduced
            asynchronous: true
        }
    }

    readonly property bool showMusic: activity === "music" && (mode === "compact" || mode === "peek")
    readonly property bool showTimer: activity === "timer" && (mode === "compact" || mode === "peek")
    readonly property bool showJobs: activity === "jobs" && (mode === "compact" || mode === "peek")
    readonly property bool showGame: game !== null && activity === "game" && (mode === "compact" || mode === "peek")
    readonly property color jobInk: Qt.lighter(palette.accent, 1.45)
    readonly property color jobTile: Qt.rgba(palette.accent.r, palette.accent.g, palette.accent.b, 0.22)
    // Pomodoro phases colour the countdown: tomato while focusing, green on a break.
    readonly property color timerTint: timer && timer.pomodoro ? (timer.phase === "work" ? "#ff6b5a" : "#30d158") : palette.brightText
    readonly property string timerText: timerActive ? L.countdownText(timer.paused ? timer.pausedRemainingMs : timer.remainingMs) : ""

    // Shown on the music and timer turns while jobs run.
    component JobChip: Rectangle {
        objectName: "jobChip"
        visible: island.jobs.count > 0 && island.mode === "compact"
        anchors.verticalCenter: parent.verticalCenter
        width: chipRow.implicitWidth + 12
        height: 18
        radius: 9
        color: island.jobTile
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                source: "download-symbolic"
                color: island.jobInk
                isMask: true
            }
            Text {
                objectName: "jobChipText"
                anchors.verticalCenter: parent.verticalCenter
                text: (island.jobs.count > 1 ? island.jobs.count + " · " : "") + island.jobs.percent + "%"
                color: island.jobInk
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }


    Slide {
        inset: island.timeInset
        shown: island.showMusic

        CoverArt {
            id: art
            property real side: island.mode === "peek" ? 38 : 18
            Behavior on side { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutCubic } }
            // Fades in what only the peek shows.
            property real peekFade: island.mode === "peek" ? 1 : 0
            Behavior on peekFade { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutQuad } }
            width: side
            height: side
            radius: Math.round(side * 0.36)
            x: island.mode === "peek" ? 16 : 8
            Behavior on x { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutCubic } }
            y: (island.height - side - (island.mode === "peek" && island.peekHasBar ? 18 : 0) * peekFade) / 2
            source: island.player ? island.artUrl : ""
            fallbackIcon: island.player ? island.player.iconName || island.player.desktopEntry || "" : ""
        }

        Bars {
            id: musicBars
            objectName: "bars"
            visible: island.mode === "compact"
            running: island.playing
            level: island.audioLevel
            color: island.coverTinted ? island.coverTint : palette.brightText
            anchors.right: parent.right
            anchors.rightMargin: 10 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
        }

        // The song's title and artist between the cover and the bars, or the lyric line being sung
        // when there is one, in the middle of that gap. A line too long for the gap scrolls slowly right to left, pausing at the start
        // of each pass.
        Item {
            id: compactTitle
            objectName: "compactTitle"
            visible: island.mode === "compact"
            anchors.left: art.right
            anchors.leftMargin: 8
            anchors.right: musicBars.left
            anchors.rightMargin: 8
            anchors.verticalCenter: art.verticalCenter
            height: compactTitleText.implicitHeight
            clip: true

            readonly property bool lyric: island.showsLyricLine && island.pillLyric !== ""
            readonly property string title: lyric ? island.pillLyric : L.songLabel(island.player)
            readonly property int gap: 40
            // The room the words will have once the pill has settled: while it grows or shrinks this
            // is already the end width, so words that fit never start scrolling.
            readonly property real room: Math.max(0, island.sizes.compact.w - island.indicatorWidth - island.timeInset - 70)
            readonly property bool scrolls: compactTitleText.implicitWidth > room
            readonly property bool moves: scrolls && !Motion.reduced
            readonly property real distance: compactTitleText.implicitWidth + gap
            // 0 at the start of a pass; the marquee moves it left while a line scrolls.
            property real scrollX: 0
            onTitleChanged: {
                restartScroll()
                lineFade.restart()
            }
            onMovesChanged: restartScroll()
            onVisibleChanged: restartScroll()

            function restartScroll() {
                marqueeScroll.stop()
                scrollX = 0
                if (moves && visible)
                    marqueeScroll.start()
            }

            Row {
                id: marquee
                x: compactTitle.scrolls ? compactTitle.scrollX : (compactTitle.width - compactTitleText.implicitWidth) / 2
                spacing: compactTitle.gap
                Text {
                    id: compactTitleText
                    objectName: "compactTitleText"
                    text: compactTitle.title
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                // A second copy follows the first, so the loop has no jump.
                Text {
                    visible: compactTitle.scrolls
                    text: compactTitle.title
                    color: palette.windowText
                    font: compactTitleText.font
                }
            }

            // Each new lyric line comes in softly instead of snapping over the old one.
            NumberAnimation {
                id: lineFade
                target: marquee
                property: "opacity"
                from: 0
                to: 1
                duration: Motion.ms(180)
                easing.type: Easing.OutQuad
            }

            SequentialAnimation {
                id: marqueeScroll
                loops: Animation.Infinite
                PauseAnimation { duration: 1500 }
                NumberAnimation {
                    target: compactTitle
                    property: "scrollX"
                    from: 0
                    to: -compactTitle.distance
                    // About 30 pixels a second, or 80 for a lyric line, which won't stay long.
                    duration: compactTitle.distance / (compactTitle.lyric ? 80 : 30) * 1000
                }
            }
        }

        Column {
            visible: island.mode === "peek"
            opacity: art.peekFade
            anchors.left: art.right
            anchors.leftMargin: 12
            anchors.right: peekPrevious.left
            anchors.rightMargin: 6
            anchors.verticalCenter: art.verticalCenter

            Text {
                objectName: "title"
                width: parent.width
                text: island.player ? island.player.track : ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "artist"
                width: parent.width
                text: island.player ? island.player.artist : ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        PeekSeekBar {
            island: island
            visible: island.mode === "peek" && island.peekHasBar
            opacity: art.peekFade
            // Clear of the round corners, the same distance from both sides.
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 7
            height: 14
        }

        ControlButton {
            id: peekPrevious
            objectName: "peekPrevious"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoPrevious !== false
            opacity: (enabled ? 1 : 0.4) * art.peekFade
            anchors.right: peekPlayPause.left
            anchors.verticalCenter: art.verticalCenter
            iconName: "media-skip-backward"
            onClicked: island.player.Previous()
        }

        ControlButton {
            id: peekPlayPause
            objectName: "peekPlayPause"
            visible: island.mode === "peek"
            anchors.right: peekNext.left
            anchors.verticalCenter: art.verticalCenter
            opacity: art.peekFade
            iconName: island.playing ? "media-playback-pause" : "media-playback-start"
            onClicked: island.player.PlayPause()
        }

        ControlButton {
            id: peekNext
            objectName: "peekNext"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoNext !== false
            opacity: (enabled ? 1 : 0.4) * art.peekFade
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: art.verticalCenter
            iconName: "media-skip-forward"
            onClicked: island.player.Next()
        }

        JobChip {
            anchors.right: musicBars.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        inset: island.timeInset
        shown: island.showTimer

        Kirigami.Icon {
            id: timerIcon
            readonly property int side: island.mode === "peek" ? 24 : 16
            x: island.mode === "peek" ? 16 : 10
            anchors.verticalCenter: parent.verticalCenter
            width: side
            height: side
            source: "chronometer"
            color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
            isMask: true
        }

        Text {
            id: timerCountdown
            objectName: "timerText"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.timerText
            color: island.timerTint
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Column {
            visible: island.mode === "peek"
            anchors.left: timerIcon.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: (island.timer && island.timer.label || "Timer") + (island.timerActive && island.timer.paused ? " paused" : "")
                width: 170
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Text {
                objectName: "peekTimerText"
                text: island.timerText
                color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        ControlButton {
            objectName: "peekTimerToggle"
            visible: island.mode === "peek"
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.timerActive && island.timer.running ? "media-playback-pause" : "media-playback-start"
            onClicked: island.timer.running ? island.timer.pause() : island.timer.resume()
        }

        JobChip {
            anchors.right: timerCountdown.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        inset: island.timeInset
        shown: island.showGame

        Kirigami.Icon {
            id: gameIcon
            readonly property int side: island.mode === "peek" ? 24 : 16
            x: island.mode === "peek" ? 16 : 10
            anchors.verticalCenter: parent.verticalCenter
            width: side
            height: side
            source: "input-gamepad-symbolic"
            color: palette.windowText
            isMask: true
        }
        Text {
            objectName: "gameTitle"
            visible: island.mode === "compact"
            anchors.left: gameIcon.right
            anchors.leftMargin: 8
            anchors.right: gameChip.visible ? gameChip.left : gameTime.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: L.gameName(island.game)
            textFormat: Text.PlainText
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: gameTime
            objectName: "gameTime"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.gameText
            color: palette.placeholderText
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
        JobChip {
            id: gameChip
            anchors.right: gameTime.left
            anchors.rightMargin: 8
        }
        Column {
            visible: island.mode === "peek"
            anchors.left: gameIcon.right
            anchors.leftMargin: 12
            anchors.right: gameHold.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            Text {
                objectName: "peekGame"
                width: parent.width
                text: L.gameName(island.game)
                textFormat: Text.PlainText
                color: palette.windowText
                font.pixelSize: 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "peekGameTime"
                width: parent.width
                text: island.gameText + (island.games && island.games.state.holding ? " · notices held" : "")
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
        // Hold notices while games run, or let them through.
        ControlButton {
            id: gameHold
            objectName: "peekGameHold"
            visible: island.mode === "peek"
            anchors.right: gameOpen.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.games && island.games.state.hold ? "notifications-disabled-symbolic" : "notifications-symbolic"
            onClicked: island.games.hold(!island.games.state.hold)
        }
        ControlButton {
            id: gameOpen
            objectName: "peekGameOpen"
            visible: island.mode === "peek"
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: "window-new-symbolic"
            onClicked: island.games.open(island.game.key)
        }
    }

    Slide {
        inset: island.timeInset
        shown: island.showJobs

        JobTile {
            id: jobsTile
            visible: island.mode === "compact"
            x: 8
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            objectName: "jobsTitle"
            visible: island.mode === "compact"
            anchors.left: jobsTile.right
            anchors.leftMargin: 8
            anchors.right: jobsPercent.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.count === 1 ? L.jobName(island.jobs.shown[0]) : island.jobs.count + " jobs"
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: jobsPercent
            objectName: "jobsPercent"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.percent + "%"
            color: palette.placeholderText
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
        // Combined progress along the bottom edge.
        Rectangle {
            visible: island.mode === "compact"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 1
            height: 2
            radius: 1
            color: palette.button
            Rectangle {
                objectName: "jobsLine"
                width: parent.width * island.jobs.percent / 100
                height: parent.height
                radius: 1
                color: palette.accent
                Behavior on width { NumberAnimation { duration: Motion.ms(400); easing.type: Easing.OutCubic } }
            }
        }

        Column {
            objectName: "jobsList"
            visible: island.mode === "peek"
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            Repeater {
                // By count: a row stays under the pointer while its numbers change.
                model: island.mode === "peek" ? (island.jobs.count > 4 ? 3 : island.jobs.count) : 0
                delegate: JobRow {
                    required property int index
                    width: parent.width
                    job: island.jobs.shown[index] || ({})
                    alone: island.jobs.count === 1
                    onCancelled: island.jobCancelRequested(job)
                }
            }
            Text {
                objectName: "jobsMore"
                visible: island.jobs.count > 4
                height: 30
                verticalAlignment: Text.AlignVCenter
                leftPadding: 28
                text: "+" + (island.jobs.count - 3) + " more"
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
    }

    Row {
        objectName: "dots"
        visible: island.activities.length > 1 && island.mode === "compact"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        spacing: 4
        Repeater {
            model: island.activities.length
            delegate: Rectangle {
                id: dot
                required property int index
                width: 4
                height: 4
                radius: 2
                color: dot.index === island.current % island.activities.length ? palette.windowText : palette.mid
            }
        }
    }

    TourCard { island: island }


    PillMenu { island: island }

    AlertView {
        id: alertView
        anchors.leftMargin: island.timeInset
        fit: island.fitAlerts
        widest: island.alertLimit
        // Still growing: the words wait for it at their full size.
        clip: fits
        alert: island.alert
        shown: island.mode === "alert"
        onButtonClicked: key => {
            if (island.alert && island.alert.ring)
                island.ringAnswered(key)
            else if (island.alert && island.alert.serverId > 0)
                island.notificationAction(island.alert.serverId, key, island.alert.desktopEntry || "", island.alert.origin || "")
            island.alert = null
        }
    }

    TileChoices {
        objectName: "tileChoices"
        anchors.fill: parent
        tiling: island.tiling
        shown: island.mode === "tiles"
    }

    Text {
        id: pinnedTime
        objectName: "pinnedTime"
        opacity: island.showPinnedTime && !island.tucked ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
        x: island.chatInset + (island.pinnedTimeAlone ? (island.width - island.chatInset - island.indicatorWidth - width) / 2 : 12)
        anchors.verticalCenter: parent.verticalCenter
        text: {
            island.glanceTick
            return L.clockTime(island.now(), island.hour12)
        }
        color: palette.windowText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    // The answers' window, while it's in here: a click brings it back out.
    Item {
        id: chatStar
        objectName: "chatStar"
        readonly property bool shown: island.chatMark !== "" && !island.tucked && ["idle", "compact", "peek", "alert"].includes(island.mode)
        x: 11
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
        opacity: shown ? 1 : 0
        visible: opacity > 0
        scale: !shown ? 0.2 : chatArea.pressed ? 0.85 : chatArea.containsMouse ? 1.18 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.ms(180) } }
        Behavior on scale { NumberAnimation { duration: Motion.ms(320); easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
        Sparkle {
            anchors.fill: parent
            busy: island.chatMark === "busy"
            icon: island.claudeIcon
        }
        // An answer that hasn't been read.
        Rectangle {
            objectName: "chatNew"
            x: 13
            y: 11
            width: 8
            height: 8
            radius: 4
            // Or one that waits for a command to be allowed.
            color: island.chatMark === "asks" ? "#ff9f0a" : "#30d158"
            border.width: 1.5
            border.color: palette.window
            scale: island.chatMark === "new" || island.chatMark === "asks" ? 1 : 0
            Behavior on scale { NumberAnimation { duration: Motion.ms(320); easing.type: Easing.OutBack; easing.overshoot: 3 } }
        }
        MouseArea {
            id: chatArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: island.chatRequested()
        }
    }

    // Mic and camera dots, plus the shelf count; they sit at the right end of the closed pill.
    Row {
        id: indicators
        objectName: "indicators"
        visible: island.showIndicators && (island.mode === "idle" || island.mode === "compact")
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        HoverHandler { id: indicatorHover }
        QQC.ToolTip.visible: indicatorHover.hovered && L.privacyText(island.micApps, island.cameraApps) !== ""
        QQC.ToolTip.text: L.privacyText(island.micApps, island.cameraApps)
        QQC.ToolTip.delay: 300

        Row {
            visible: island.showShelfCount
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                source: "folder-download-symbolic"
                color: palette.placeholderText
                isMask: true
            }
            Text {
                objectName: "shelfCount"
                anchors.verticalCenter: parent.verticalCenter
                text: island.shelf.length
                color: palette.placeholderText
                font.pixelSize: 11
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            objectName: "micDot"
            visible: island.micApps.length > 0 && !island.micInRing
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#ff9f0a"
        }
        Rectangle {
            objectName: "cameraDot"
            visible: island.cameraApps.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#30d158"
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: drag => drag.accepted = drag.hasUrls && !island.open && island.takesFiles
        onDropped: drop => island.addToShelf(drop.urls.map(u => String(u)))
    }

    // Opening from the music turn: the pill's cover flies to its place in the panel while the
    // island grows.
    property bool animateOpen: true
    CoverFlyer {
        id: flyer
        island: island
    }
    function landCover() { flyer.land() }
    property bool musicWasShown: false
    onMusicShownChanged: if (musicShown) musicWasShown = true
    function flyCoverIn() {
        if (!animateOpen || !musicWasShown || !panelLoader.item || !island.parent)
            return
        const target = panelLoader.item.coverTarget()
        if (target)
            flyer.fly(art, target, panelLoader.item)
    }

    Loader {
        id: searchLoader
        objectName: "searchLoader"
        active: island.searching
        anchors.fill: parent
        clip: true
        sourceComponent: SearchBox {
            search: island.search
            voice: island.voice
            mostHeight: 430
            onCloseRequested: island.searching = false
            onRunRequested: (key, action) => island.choose({ key: key, action: action, app: false })
            asks: island.asksClaude
            claudeIcon: island.claudeIcon
            onAskRequested: (question, spoken) => {
                // First, while the island still is the search box the answer comes out of.
                island.askRequested(question, spoken)
                island.searching = false
            }
            onLaunchRequested: key => island.choose({ key: key, action: -1, app: true })
        }
    }

    Loader {
        id: panelLoader
        readonly property var owner: island
        active: island.open
        NumberAnimation { id: panelFade; target: panelLoader; property: "opacity"; from: 0; to: 1; duration: Motion.ms(260); easing.type: Easing.OutQuad }
        onLoaded: {
            island.panelReady()
            island.flyCoverIn()
            if (island.animateOpen)
                panelFade.start()
        }
        focus: true
        anchors.fill: parent
        anchors.margins: 18
        anchors.topMargin: 14
        sourceComponent: IslandPanel {
            island: panelLoader.owner
            tab: island.tabFor(island.requestedTab || "home")
            onCloseRequested: island.open = false
        }
    }
}
