import QtQuick
import "addons.js" as A
import "logic.js" as L

// The addons on both sides of the island. Fills the window; the island tells it where it is, so the
// blocks make room as it grows, and fold away when there is none left.
Item {
    id: bar
    // A.parse()'s list, and how it's laid out: see Prefs.addons.
    property var addons: []
    property string place: "island"
    property bool joined: false
    property int gap: 10
    property rect islandRect: Qt.rect(0, 0, 0, 0)
    // The island's width while it's closed, and how wide an alert may make it: what's between the
    // blocks that show then, and beside an open popup.
    property real closedWidth: 200
    readonly property real alertRoom: {
        let side = Math.max(leftSide.taken, rightSide.taken)
        // In the corners the blocks only keep 4 from a grown island; a tall alert looks better further off.
        if (side > 0 && shownPlace === "edges")
            side += Math.max(0, gap - 4)
        if (popupOpen && popup.cardX + popup.cardW < width / 2)
            side = Math.max(side, popup.cardX + popup.cardW + gap)
        else if (popupOpen && popup.cardX > width / 2)
            side = Math.max(side, width - popup.cardX + gap)
        return width - 2 * side
    }

    property bool pill: false
    // Straight corners, on the edge.
    property bool square: false
    property int barHeight: 32

    // The top bar: windows fill the top of the screen, so the blocks and the island join into one bar
    // along it. The blocks go to its ends, and what opens from them comes out of its lower edge.
    property bool topBar: false
    property int stripHeight: barHeight
    // Concave corners below the bar, as if the screen's own corners were round.
    property bool roundScreen: true
    // 0 apart, 1 joined.
    property real merge: topBar ? 1 : 0
    Behavior on merge { NumberAnimation { duration: Motion.ms(bar.topBar ? 460 : 380); easing.type: bar.topBar ? Easing.OutCubic : Easing.InOutCubic } }
    readonly property bool joinedUp: merge === 1
    // Folded away with the rest behind a full-screen app.
    property real shown: folded ? 0 : 1
    Behavior on shown { NumberAnimation { duration: Motion.ms(260); easing.type: bar.folded ? Easing.InCubic : Easing.OutCubic } }
    readonly property real stripBottom: stripHeight * merge * shown
    readonly property int blockHeight: topBar ? stripHeight : barHeight
    readonly property string shownPlace: topBar ? "edges" : place
    // How far below the edge of the screen the blocks are.
    readonly property real blocksTop: pill ? L.FLOAT_GAP * (1 - merge) : 0
    signal doubleClicked()
    property int cornerRadius: 12
    property int earSize: 8
    property real fillOpacity: 1
    property bool lightLook: false
    // The island's colours (L.themeColors).
    property var theme: L.themeColors(false, "")
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.dark: theme.dark
    palette.mid: theme.mid
    palette.base: theme.base
    palette.alternateBase: theme.alternateBase
    palette.button: theme.button
    palette.accent: accent
    palette.highlightedText: accentInk
    property color accent: "#0a84ff"
    property color accentInk: "#ffffff"
    property bool hour12: false

    // Where a notification on the island goes, at its full size; empty without one.
    property rect alertRect: Qt.rect(0, 0, 0, 0)

    // Behind a full-screen app, or hidden from the island's menu.
    property bool folded: false
    property bool userIdle: false
    readonly property bool asleep: folded || userIdle

    // What the addons read: TrayHost, the AI usage sources (A.allAccounts), WeatherSource, SystemStats and SystemStatus.
    property var tray: null
    property var assistants: []
    property var weather: null
    property var stats: null
    property var status: null
    // The island itself, for the song and the panel's tabs; NvidiaStats and UserSession.
    property var island: null
    property var gpu: null
    property var session: null
    // ActiveApp, while the Global menu is on.
    property var app: null
    // HoursSource, VirtualDesktops and KdeConnect.
    property var hours: null
    property var desktops: null
    property var phones: null
    // PriceSource and NewsSource.
    property var prices: null
    property var news: null
    // BluetoothWatcher.
    property var bluetooth: null
    // NetworkControl.
    property var network: null
    // LogsLink.
    property var logs: null
    // StoreLink.
    property var store: null
    // BackupLink.
    property var backup: null
    // GamesLink.
    property var games: null
    // FirewallLink.
    property var firewall: null
    // DisksLink.
    property var disks: null
    // ScreenBrightness and NightLight.
    property var screens: null
    property var night: null
    // For the date's popup: CalendarSource for events and for holidays.
    property var calendar: null
    property var holidays: null
    property bool observances: true
    // The island's panel is open: it has all this too.
    property bool panelOpen: false
    signal linkRequested(string url)
    // A click on the Search addon.
    signal searchRequested()
    // Sidebars while there's one, and a click on the addon of the "left" or "right" one.
    property var sidebars: null
    signal sidebarRequested(string side)
    // 1 is the popups' usual height.
    property real popupStretch: 1
    // The popup is about to show.
    signal popupOpened(string addon)

    property date now: new Date()
    Timer {
        // Just after each minute starts.
        interval: 60050 - Date.now() % 60000
        running: bar.addons.some(a => a.on)
        onTriggered: {
            bar.now = new Date()
            interval = 60050 - Date.now() % 60000
            restart()
        }
    }

    function addonFor(id) { return addons.find(a => a.id === id) || addons[0] }
    // The blocks' outlines, for the window's input and blur regions.
    readonly property var shapes: (stripBottom > 0.5 ? [{ rect: Qt.rect(0, 0, width, stripBottom), radius: 0, topRadius: 0, ear: 0 }] : []).concat(leftSide.shapes, rightSide.shapes, popup.visible ? [popup.shape] : [])

    // The popup under a block: a second click on its addon or moving away closes it.
    property var popupChip: null
    // Popups open once the pointer has rested on an addon, too.
    property bool openOnHover: false
    readonly property int hoverMs: 200
    // The popup opened that way and hasn't been used yet: a click on its addon keeps it instead of
    // closing it, and it leaves the keyboard to whoever is typing.
    property bool peeking: false
    function peek(open) {
        open()
        peeking = popupOpen
    }
    readonly property bool popupOpen: popupChip !== null
    readonly property string popupAddon: popupOpen ? popupChip.addon.id : ""
    // Which of the Global menu's titles is open.
    property string popupPart: ""
    readonly property bool wantsKeyboard: popup.wantsKeyboard
    function closePopup() {
        // A menu goes back under its own title.
        if (popupChip && popupChip.block && popupChip.addon.id !== "menu")
            popup.from = popupChip.block.place(bar)
        popupChip = null
        peeking = false
    }
    function togglePopup(chip) {
        if (popupChip === chip) {
            if (peeking)
                peeking = false
            else
                closePopup()
            return
        }
        // Set once, or it would follow the block as the island changes size.
        peeking = false
        popup.centre = chip.mapToItem(bar, chip.width / 2, 0).x
        popup.from = chip.block.place(bar)
        popupPart = ""
        popup.addonId = chip.addon.id
        now = new Date()
        popupOpened(chip.addon.id)
        popupChip = chip
    }
    // One of the Global menu's titles, or closes it if it's the one open.
    function openMenu(chip, title, part, titles) {
        if (popupChip === chip && popupPart === part) {
            if (peeking)
                peeking = false
            else
                closePopup()
            return
        }
        peeking = false
        const at = title.mapToItem(bar, 0, 0)
        const block = chip.block.place(bar)
        popup.leftEdge = at.x
        popup.from = { x: at.x, y: block.y, w: title.width, h: block.h }
        popup.titles = titles
        popup.part = popupPart = part
        popup.addonId = chip.addon.id
        popupOpened(chip.addon.id)
        popupChip = chip
    }
    Connections {
        target: bar.app
        // Its menus are gone with it.
        function onKeyChanged() { if (bar.popupAddon === "menu") bar.closePopup() }
    }
    onFoldedChanged: closePopup()
    onPanelOpenChanged: closePopup()
    onAddonsChanged: closePopup()
    Timer {
        // Long enough to cross the space between the block and the popup.
        interval: 450
        // Moved down for a notification, it isn't the pointer that left.
        running: bar.popupOpen && popup.dodge === 0 && !popup.hovered && !popup.typing && !bar.popupChip.hovered
        onTriggered: bar.closePopup()
    }

    // For the music block: whether it follows the song's words, or its sound for the level bars.
    readonly property var music: addons.find(a => a.id === "music" && a.on) || null
    readonly property bool musicOn: music !== null
    readonly property bool songPlaying: musicOn && !!island && island.playing && !asleep
    readonly property bool wantsLyrics: songPlaying && music.options.lyrics
    readonly property bool wantsLevel: songPlaying && music.options.bars
    readonly property bool wantsSong: wantsLyrics || (popupAddon === "music" && !!island && island.playing)

    // Not a Row: it moves its items a frame after they change size, and an opening block would shake.
    component Side: Item {
        id: side
        property string name
        readonly property var blocks: A.blocks(bar.addons, name, bar.joined)
        readonly property real ear: bar.pill || bar.square ? 0 : bar.earSize * (1 - bar.merge)
        readonly property real spacing: bar.gap + 2 * ear
        readonly property var layout: A.starts(pods.map(p => p.visible ? p.width : 0), spacing)
        readonly property var pods: {
            const out = []
            for (let i = 0; i < repeater.count; ++i)
                if (repeater.itemAt(i))
                    out.push(repeater.itemAt(i))
            return out
        }
        readonly property var filled: pods.filter(p => !p.empty)
        readonly property var where: whereAt(bar.shownPlace)
        function whereAt(place) { return {
            side: name, place: place, gap: bar.gap, ear: ear, screen: bar.width, width: width,
            islandX: bar.islandRect.x, islandWidth: bar.islandRect.width
        } }
        // They stay at this end, next to the island or in the corner.
        readonly property bool fromRight: (name === "left") === (bar.shownPlace !== "edges")
        readonly property var fit: A.fitting(pods.map(p => p.restingWidth), spacing, A.room(where), fromRight)
        readonly property real taken: bar.folded ? 0 : A.taken(pods.map(p => p.restingWidth), spacing, where, bar.closedWidth, fromRight)
        readonly property var shapes: filled.filter(p => p.visible).map(p => Object.assign({}, p.shape, {
            rect: Qt.rect(x + p.shape.rect.x, y + p.shape.rect.y, p.shape.rect.width, p.shape.rect.height)
        }))
        // On its way between the two places while the bar comes together or apart.
        x: {
            const apart = A.rowX(whereAt(bar.place))
            return bar.merge === 0 ? apart : apart + (A.rowX(whereAt("edges")) - apart) * bar.merge
        }
        y: bar.blocksTop
        width: layout.width
        height: bar.height
        Repeater {
            id: repeater
            // By count, so a changed option doesn't rebuild every block.
            model: side.blocks.length
            delegate: AddonPod {
                required property int index
                objectName: "addonPod-" + side.name + index
                bar: side.barItem
                x: side.layout.xs[index] || 0
                ids: side.blocks[index] || []
                alignRight: side.fromRight
                spare: side.fit.spare
                folded: bar.folded || side.fit.fits[index] === false
            }
        }
        readonly property var barItem: bar
    }
    TopBar {
        id: strip
        objectName: "topBar"
        // Over the popups, which come out from under it, and below the blocks.
        z: -0.5
        bar: bar
    }
    Side { id: leftSide; objectName: "addonsLeft"; name: "left" }
    Side { id: rightSide; objectName: "addonsRight"; name: "right" }
    AddonPopup {
        id: popup
        objectName: "addonPopup"
        bar: bar
        open: bar.popupOpen
    }
}
