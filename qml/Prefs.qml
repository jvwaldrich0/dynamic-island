import QtQuick
import QtCore

QtObject {
    id: prefs

    // file: URL of the config file.
    required property string location

    readonly property var defaults: ({
        style: { look: "notch", accent: "#0a84ff", coverTint: true, liveBars: true, theme: "dark", translucent: false, color: "", opacity: -1, ownAccent: false, ownTheme: false },
        shape: { alwaysTime: true, height: 32, idleWidth: 180, compactWidth: 260, radius: 12, ears: 8, scale: 100, followScreen: true, scaleScreen: "", addonHeight: -1, openWidth: 860, openHeight: 420 },
        behaviour: { cycleSeconds: 6, swipeHoldSeconds: 15, pausedMinutes: 5, openOnHover: false, coverLookup: true, lyrics: true, pillLyrics: true, lyricSourcesOff: [], pauseOnUnplug: true },
        weather: { city: "", latitude: 0, longitude: 0, fahrenheit: false, country: "" },
        catholic: { hours: false, hourTimes: ["06:00", "07:00", "09:00", "12:00", "15:00", "18:00", "21:00"], hoursOff: ["terce", "none"], rosary: false, language: "auto" },
        quickButtons: { hidden: [] },
        panel: { pinned: "", time: true, date: true, hour12: false, tabsOff: [] },
        show: { levels: true, notifications: true, privacy: true, devices: true, meetings: true, power: true, jobs: true, internet: true, disk: true, events: true, quakes: true, vpn: true, memory: true, heat: true, cpu: false },
        limits: { cpu: 95, memory: 90, heat: 95 },
        idle: { mode: "glances", events: true, battery: true, time: true, weather: true, updates: false, todo: true, animateOnHoverOnly: true },
        history: { save: true, days: 7, system: true, apps: true, others: true, off: [] },
        fullScreen: { levels: true, jobs: true, privacy: true, devices: true, power: true, allNotifications: false, urgent: [], prayer: true },
        addons: { place: "island", look: "same", joined: false, gap: 10, list: "", popupHeight: 100, openOnHover: true },
        recognition: { enabled: false, microphone: false },
        shortcuts: { enabled: true },
        search: { recents: true, ask: false, terminal: false, files: true },
        chime: { sound: "glass", file: "", volume: 60 },
        notification: { fit: true, width: 640, detach: true },
        topBar: { enabled: true, corners: true },
        sidebars: { left: false, right: false, leftParts: "", rightParts: "", leftEdge: false, rightEdge: false, width: 380 },
        tiling: { enabled: true, reach: 40, thumb: 132, innerGap: 8, outerGap: 8, overlay: "ctrl", edges: true, restoreSize: true, speed: 320 }
    })

    // look: "notch" (joined to the top edge), "pill" (floating below it) or "rect" (on the edge, with straight corners).
    property Settings style: Settings {
        location: prefs.location
        category: "style"
        property string look: prefs.defaults.style.look
        property string accent: prefs.defaults.style.accent
        // Music controls take the cover's main colour.
        property bool coverTint: prefs.defaults.style.coverTint
        // The pill's level bars follow the sound instead of a loop.
        property bool liveBars: prefs.defaults.style.liveBars
        // "dark", "light" or "system" (follows Plasma's colour scheme).
        property string theme: prefs.defaults.style.theme
        // Blur what shows through when the island isn't fully opaque.
        property bool translucent: prefs.defaults.style.translucent
        // "" for the theme's colour, else "#rrggbb".
        property string color: prefs.defaults.style.color
        // Percent, 20..100; -1 until first set (see L.islandOpacity).
        property int opacity: prefs.defaults.style.opacity
        // The default accent or theme was picked by hand over the shared look's: a stored default alone doesn't say so.
        property bool ownAccent: prefs.defaults.style.ownAccent
        property bool ownTheme: prefs.defaults.style.ownTheme
    }

    // The look shared by the Waldrich desktop (WaldrichLook), empty without one. The accent and the theme
    // follow it unless they were chosen here.
    property var look: ({})
    readonly property bool hasLook: !!look.mode
    readonly property bool followsAccent: hasLook && !style.ownAccent && style.accent.toLowerCase() === defaults.style.accent
    readonly property bool followsTheme: hasLook && !style.ownTheme && style.theme === defaults.style.theme
    // What the island uses. accentInk is for text and icons on the accent.
    readonly property string accent: followsAccent ? look.colors.accent : style.accent
    readonly property string accentInk: followsAccent ? look.colors.onAccent : "#ffffff"
    readonly property string theme: followsTheme ? look.mode : style.theme
    // "" to follow the look.
    function chooseAccent(accent) {
        style.ownAccent = hasLook && accent !== ""
        style.accent = accent || defaults.style.accent
    }
    function chooseTheme(theme) {
        style.ownTheme = hasLook && theme !== ""
        style.theme = theme || defaults.style.theme
    }

    property Settings shape: Settings {
        location: prefs.location
        category: "shape"
        property int height: prefs.defaults.shape.height
        property int idleWidth: prefs.defaults.shape.idleWidth
        property int compactWidth: prefs.defaults.shape.compactWidth
        property int radius: prefs.defaults.shape.radius
        property int ears: prefs.defaults.shape.ears
        // The time on the closed pill at all times, also beside music, timers and alerts.
        // New settings go last in a group: Settings saves a missing key as it loads, along with
        // the defaults of every property after it, over what the user had.
        property bool alwaysTime: prefs.defaults.shape.alwaysTime
        // The size of everything in percent, as chosen on a scaleScreen ("3072x1728") screen; see L.islandScale.
        property int scale: prefs.defaults.shape.scale
        property bool followScreen: prefs.defaults.shape.followScreen
        property string scaleScreen: prefs.defaults.shape.scaleScreen
        // The height of the blocks beside the island; -1 for the island's own, until one of the two is moved.
        property int addonHeight: prefs.defaults.shape.addonHeight
        // The open panel. Its tabs with little in them are lower than that.
        property int openWidth: prefs.defaults.shape.openWidth
        property int openHeight: prefs.defaults.shape.openHeight
    }
    readonly property int addonHeight: shape.addonHeight < 0 ? shape.height : shape.addonHeight
    // Moving either one leaves the other as it was.
    function setIslandHeight(height) {
        shape.addonHeight = addonHeight
        shape.height = height
    }
    readonly property bool ownSizes: ["height", "idleWidth", "compactWidth", "openWidth", "openHeight"].some(k => shape[k] !== defaults.shape[k])
    function resetSizes() {
        setIslandHeight(defaults.shape.height)
        for (const key of ["idleWidth", "compactWidth", "openWidth", "openHeight"])
            shape[key] = defaults.shape[key]
    }

    property Settings behaviour: Settings {
        location: prefs.location
        category: "behaviour"
        property int cycleSeconds: prefs.defaults.behaviour.cycleSeconds
        property int swipeHoldSeconds: prefs.defaults.behaviour.swipeHoldSeconds
        property int pausedMinutes: prefs.defaults.behaviour.pausedMinutes
        property bool openOnHover: prefs.defaults.behaviour.openOnHover
        property bool coverLookup: prefs.defaults.behaviour.coverLookup
        property bool lyrics: prefs.defaults.behaviour.lyrics
        // The pill shows the line being sung instead of the title.
        property bool pillLyrics: prefs.defaults.behaviour.pillLyrics
        // Lyrics sources turned off in Settings, by name (L.lyricSources).
        property var lyricSourcesOff: prefs.defaults.behaviour.lyricSourcesOff
        // Pause music when headphones or Bluetooth audio go away, so it doesn't move to the speakers.
        property bool pauseOnUnplug: prefs.defaults.behaviour.pauseOnUnplug
        // The first-run tour has been seen or skipped.
        property bool tourSeen: false
    }

    // ask offers Claude for what the search doesn't find, through the Claude Code installed here.
    property Settings search: Settings {
        location: prefs.location
        category: "search"
        // What was used last in the apps, under those used most.
        property bool recents: prefs.defaults.search.recents
        property bool ask: prefs.defaults.search.ask
        // It may run commands, and asks before the ones that change something.
        property bool terminal: prefs.defaults.search.terminal
        // The home folder is looked through while Plasma's file index is off or still being built.
        property bool files: prefs.defaults.search.files
    }

    // The Music tab's "What's playing?", which asks Shazam through SongRec. It listens to what the computer
    // plays unless the microphone is chosen.
    property Settings recognition: Settings {
        location: prefs.location
        category: "recognition"
        property bool enabled: prefs.defaults.recognition.enabled
        property bool microphone: prefs.defaults.recognition.microphone
    }

    // The list of shortcuts, to look them up and change them.
    property Settings shortcuts: Settings {
        location: prefs.location
        category: "shortcuts"
        property bool enabled: prefs.defaults.shortcuts.enabled
    }

    // Calendar links are not part of reset: they are the user's data, not a look.
    property Settings calendar: Settings {
        location: prefs.location
        category: "calendar"
        property var icsUrls: []
        property var disabled: []
        property int refreshMinutes: 15
        // A Google account is signed in; the sign-in itself is in the wallet.
        property bool google: false
        // A country key from L.HOLIDAY_COUNTRIES, "" for none, or "auto" (from the system language).
        property string holidays: "auto"
        // Festivals and religious days, besides public holidays.
        property bool observances: true
    }

    // An empty city means: find the location from the internet connection.
    property Settings weather: Settings {
        location: prefs.location
        category: "weather"
        property string city: prefs.defaults.weather.city
        property real latitude: prefs.defaults.weather.latitude
        property real longitude: prefs.defaults.weather.longitude
        property bool fahrenheit: prefs.defaults.weather.fahrenheit
        // ISO country code of the city picked in Settings, "" when found by IP.
        property string country: prefs.defaults.weather.country
        // The country of the last known place, for starts without internet; reset leaves it alone.
        property string lastCountry: ""
    }

    // Off by default. hourTimes and hoursOff go by C.HOUR_KEYS; language is "auto", "en" or "pt".
    property Settings catholic: Settings {
        location: prefs.location
        category: "catholic"
        property bool hours: prefs.defaults.catholic.hours
        property var hourTimes: prefs.defaults.catholic.hourTimes
        property var hoursOff: prefs.defaults.catholic.hoursOff
        property bool rosary: prefs.defaults.catholic.rosary
        property string language: prefs.defaults.catholic.language
    }

    property Settings quickButtons: Settings {
        location: prefs.location
        category: "quickButtons"
        property var hidden: []
    }

    // The animation file is kept on reset, like calendar links: it's the user's own pick.
    property Settings idle: Settings {
        location: prefs.location
        category: "idle"
        property string mode: prefs.defaults.idle.mode
        property bool events: prefs.defaults.idle.events
        property bool battery: prefs.defaults.idle.battery
        property bool time: prefs.defaults.idle.time
        property bool weather: prefs.defaults.idle.weather
        property bool updates: prefs.defaults.idle.updates
        property bool todo: prefs.defaults.idle.todo
        property bool animateOnHoverOnly: prefs.defaults.idle.animateOnHoverOnly
        property string animation: ""
    }

    property Settings show: Settings {
        location: prefs.location
        category: "show"
        property bool levels: prefs.defaults.show.levels
        property bool notifications: prefs.defaults.show.notifications
        property bool privacy: prefs.defaults.show.privacy
        property bool devices: prefs.defaults.show.devices
        property bool meetings: prefs.defaults.show.meetings
        property bool power: prefs.defaults.show.power
        property bool jobs: prefs.defaults.show.jobs
        property bool internet: prefs.defaults.show.internet
        property bool disk: prefs.defaults.show.disk
        property bool events: prefs.defaults.show.events
        property bool quakes: prefs.defaults.show.quakes
        property bool vpn: prefs.defaults.show.vpn
        property bool memory: prefs.defaults.show.memory
        property bool heat: prefs.defaults.show.heat
        // Off until asked for: a long build or a game keeps it busy with nothing wrong.
        property bool cpu: prefs.defaults.show.cpu
    }

    // Where the processor (percent), the memory (percent) and the heat (°C) start to warn.
    property Settings limits: Settings {
        location: prefs.location
        category: "limits"
        property int cpu: prefs.defaults.limits.cpu
        property int memory: prefs.defaults.limits.memory
        property int heat: prefs.defaults.limits.heat
    }

    // The sound a notification makes: one of data/chimes, "own" for file (a file: URL), or "" for none.
    property Settings chime: Settings {
        location: prefs.location
        category: "chime"
        property string sound: prefs.defaults.chime.sound
        property string file: prefs.defaults.chime.file
        property int volume: prefs.defaults.chime.volume
    }

    // Notifications on the pill. fit makes room for all their words, up to width and then in more
    // lines; detach takes them off the top edge as a pill of their own, in the notch look.
    property Settings notification: Settings {
        location: prefs.location
        category: "notification"
        property bool fit: prefs.defaults.notification.fit
        property int width: prefs.defaults.notification.width
        property bool detach: prefs.defaults.notification.detach
    }

    // Notification history. off holds the keys of apps switched off. known is JSON text of the apps
    // seen so far, [{ key, name, icon, kind }]; it and lastSeen are data, so reset leaves them alone.
    property Settings history: Settings {
        location: prefs.location
        category: "history"
        property bool save: prefs.defaults.history.save
        property int days: prefs.defaults.history.days
        property bool system: prefs.defaults.history.system
        property bool apps: prefs.defaults.history.apps
        property bool others: prefs.defaults.history.others
        property var off: prefs.defaults.history.off
        property string known: "[]"
        property real lastSeen: 0
    }

    // What comes in front of a full-screen app. urgent holds notification keys (L.notifKey).
    property Settings fullScreen: Settings {
        location: prefs.location
        category: "fullScreen"
        property bool levels: prefs.defaults.fullScreen.levels
        property bool jobs: prefs.defaults.fullScreen.jobs
        property bool privacy: prefs.defaults.fullScreen.privacy
        property bool devices: prefs.defaults.fullScreen.devices
        property bool power: prefs.defaults.fullScreen.power
        property bool allNotifications: prefs.defaults.fullScreen.allNotifications
        property var urgent: prefs.defaults.fullScreen.urgent
        // The Liturgy of the Hours.
        property bool prayer: prefs.defaults.fullScreen.prayer
    }

    // The user's own data, so reset leaves it alone. Links are JSON: [{ name, url }].
    property Settings tools: Settings {
        location: prefs.location
        category: "tools"
        property string links: "[]"
        property var colors: []
    }

    property Settings panel: Settings {
        location: prefs.location
        category: "panel"
        // From before they could be chosen: the tool that had the one place for them.
        property string extraTool: "clipboard"
        // The clock and date at the top of the open panel.
        property bool time: prefs.defaults.panel.time
        property bool date: prefs.defaults.panel.date
        // Times of day as 3:45 PM instead of 15:45, everywhere on the island.
        property bool hour12: prefs.defaults.panel.hour12
        // The tabs with an icon of their own, as a JSON list of keys in order (L.pinnedTabs); empty for the usual ones.
        property string pinned: prefs.defaults.panel.pinned
        // The keys of the ones switched off (L.tabsOff).
        property var tabsOff: prefs.defaults.panel.tabsOff
    }

    // The Market prices addon's keys, which are the user's own, and the prices last read, as JSON.
    // Data, so reset leaves them alone.
    property Settings prices: Settings {
        location: prefs.location
        category: "prices"
        property string brapi: ""
        property string twelve: ""
        property string last: ""
    }

    // The blocks beside the island. place is "island" (next to it) or "edges" (the screen's corners),
    // look "same" (as the island), "notch", "pill" or "rect"; joined makes one block per side. list is JSON
    // text: the addons in order, each with its side and options (A.parse in addons.js).
    property Settings addons: Settings {
        location: prefs.location
        category: "addons"
        property string place: prefs.defaults.addons.place
        property string look: prefs.defaults.addons.look
        property bool joined: prefs.defaults.addons.joined
        property int gap: prefs.defaults.addons.gap
        property string list: prefs.defaults.addons.list
        // Percent of the popups' usual height.
        property int popupHeight: prefs.defaults.addons.popupHeight
        // Pointing at an addon opens its popup, without a click.
        property bool openOnHover: prefs.defaults.addons.openOnHover
    }

    // With windows filling the top of the screen, the island and the addons join into one bar along it,
    // which keeps its room free. corners rounds the screen's corners below it.
    property Settings topBar: Settings {
        location: prefs.location
        category: "topBar"
        property bool enabled: prefs.defaults.topBar.enabled
        property bool corners: prefs.defaults.topBar.corners
    }

    // A sidebar at each side of the screen. The parts are JSON text (S.parse in sidebar.js), "" for the usual
    // ones; edge opens it by pushing the pointer against the screen's edge.
    property Settings sidebars: Settings {
        location: prefs.location
        category: "sidebars"
        property bool left: prefs.defaults.sidebars.left
        property bool right: prefs.defaults.sidebars.right
        property string leftParts: prefs.defaults.sidebars.leftParts
        property string rightParts: prefs.defaults.sidebars.rightParts
        property bool leftEdge: prefs.defaults.sidebars.leftEdge
        property bool rightEdge: prefs.defaults.sidebars.rightEdge
        property int width: prefs.defaults.sidebars.width
    }

    // Window layouts (tiles.js). The layouts themselves are the user's own, so reset leaves them alone.
    property Settings tiling: Settings {
        location: prefs.location
        category: "tiling"
        property bool enabled: prefs.defaults.tiling.enabled
        // JSON text: the layouts, "" for the ones it comes with, and the one in use on each screen.
        property string layouts: ""
        property string inUse: ""
        // How close to the island a dragged window opens the choices, and how wide each of them is.
        property int reach: prefs.defaults.tiling.reach
        property int thumb: prefs.defaults.tiling.thumb
        property int innerGap: prefs.defaults.tiling.innerGap
        property int outerGap: prefs.defaults.tiling.outerGap
        // The tiles on the screen itself while dragging: "ctrl" (held), "always" or "never".
        property string overlay: prefs.defaults.tiling.overlay
        property bool edges: prefs.defaults.tiling.edges
        property bool restoreSize: prefs.defaults.tiling.restoreSize
        // Milliseconds the preview takes to move to a tile; 0 for no animation.
        property int speed: prefs.defaults.tiling.speed
    }

    function reset() {
        for (const group in defaults)
            for (const key in defaults[group])
                prefs[group][key] = defaults[group][key]
    }
}
