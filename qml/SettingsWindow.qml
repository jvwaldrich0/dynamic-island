import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "catholic.js" as C
import "addons.js" as A

QQC.ApplicationWindow {
    id: win

    required property var prefs
    property var calendar: null
    // The Google account (GoogleAccount) whose calendar shows too.
    property var google: null
    // ISO code of the weather's country, "" until known: it picks the holidays and the prayers' language.
    property string country: ""
    // The AppConfig singleton; passed in so the window also loads without the C++ module (tests).
    property var appConfig: null
    // SidebarHubs, for the options of its parts on the Sidebars page.
    property var hubs: null
    // PanelShortcut and AppSearch, for the search's key and what it looks through.
    property var shortcuts: null
    // Read again each time the window opens: the keys can change in System Settings too.
    readonly property var listKeys: (visible, shortcuts && shortcuts.listKeys || [])
    signal shortcutsRequested()
    readonly property var searchKeys: (visible, shortcuts ? shortcuts.searchKeys : [])
    property var search: null
    // ClaudeChat, to know whether there's a Claude Code to ask.
    property var chat: null
    // BlurSettings: KWin's blur strength. Passed in, like appConfig, so tests load without it.
    property var blur: null
    // TrayHost, the AI usage sources and KdeConnect, for the lists on the Addons page.
    property var tray: null
    property var assistants: []
    property var phones: null
    property var prices: null
    property var bluetooth: null
    property var network: null
    property var screens: null
    property var night: null
    property var gpu: null
    property var session: null
    // SongFinder, while it's on.
    property var finder: null
    // KZones' saved layouts, to bring over.
    property string kzonesLayouts: ""
    // The size of the island on its screen now, and that screen as "3072x1728".
    property real islandScale: prefs.shape.scale / 100
    property string screenSize: ""
    function chooseScale(percent) {
        prefs.shape.scaleScreen = screenSize
        prefs.shape.scale = percent
    }
    // Play the notification sound, to hear it.
    signal chimeRequested()
    // A made-up notification, to see how they look.
    signal notificationRequested()
    signal tourRequested()
    // The size of the open panel is being changed, to show it.
    signal openSizePicked()
    property bool hasDock: false
    signal dockSettingsRequested()

    title: "Island settings"
    width: 760
    height: 600
    minimumWidth: 620
    minimumHeight: 400
    // The island is a layer-shell surface, which can't parent a normal window.
    transientParent: null

    readonly property var calendarUrls: L.toList(prefs.calendar.icsUrls)
    readonly property var disabledUrls: L.toList(prefs.calendar.disabled)
    readonly property var tabsOff: L.tabsOff(prefs.panel.tabsOff)
    readonly property var hiddenButtons: L.toList(prefs.quickButtons.hidden)
    readonly property var lyricSourcesOff: L.toList(prefs.behaviour.lyricSourcesOff)
    readonly property var links: L.parseLinks(prefs.tools.links)
    readonly property var knownApps: L.parseKnownApps(prefs.history.known)
    readonly property var offApps: L.toList(prefs.history.off)
    readonly property var urgentApps: L.toList(prefs.fullScreen.urgent)

    function saveLinks(list) { prefs.tools.links = JSON.stringify(list) }
    function moved(list, from, to) {
        const out = list.slice()
        out.splice(to, 0, out.splice(from, 1)[0])
        return out
    }

    function toggled(list, item, on) {
        const rest = list.filter(x => x !== item)
        return on ? rest.concat([item]) : rest
    }

    property int page: 0

    // Search: matches the text of every label, switch, check box and button on the pages.
    property string query: ""
    // Filled when the query changes, not as a binding: the labels' text isn't bindable from here.
    property var results: []
    onQueryChanged: results = query.trim().length >= 2 ? searchFor(query) : []
    function searchFor(q) {
        const words = q.toLowerCase().trim().split(/\s+/)
        const out = []
        const seen = {}
        for (let i = 0; i < stack.children.length; ++i) {
            const pg = stack.children[i]
            collectText(pg, i, pg.title, words, out, seen)
        }
        return out.slice(0, 40)
    }
    function collectText(item, pageIndex, pageTitle, words, out, seen) {
        // Text fields hold what the user typed, not a setting's name.
        const editable = item.cursorPosition !== undefined
        if (!editable && typeof item.text === "string" && item.text.length > 1 && item.objectName !== "searchSkip") {
            const label = item.text.replace(/:$/, "").replace(/&/g, "")
            const hay = (label + " " + pageTitle).toLowerCase()
            const key = pageIndex + "|" + label
            if (!seen[key] && label !== pageTitle && words.every(w => hay.includes(w))) {
                seen[key] = true
                out.push({ label: label, page: pageIndex, pageTitle: pageTitle, item: item })
            }
        }
        for (let c = 0; c < item.children.length; ++c)
            collectText(item.children[c], pageIndex, pageTitle, words, out, seen)
    }
    // Opens a result's page, scrolls it into view and flashes it.
    function reveal(r) {
        query = ""
        page = r.page
        const pg = stack.children[r.page]
        Qt.callLater(() => {
            const flick = pg.contentItem
            const p = r.item.mapToItem(flick.contentItem, 0, 0)
            flick.contentY = Math.max(0, Math.min(p.y - 40, flick.contentHeight - flick.height))
            const q = r.item.mapToItem(win.contentItem, 0, 0)
            flash.x = q.x - 6
            flash.y = q.y - 4
            flash.width = r.item.width + 12
            flash.height = r.item.height + 8
            flash.target = r.item
            flashAnim.restart()
        })
    }
    readonly property var pages: [
            { label: "Look", icon: "preferences-desktop-theme-global" },
            { label: "Behaviour", icon: "preferences-system-windows-behavior" },
            { label: "Alerts", icon: "preferences-desktop-notification" },
            { label: "When idle", icon: "preferences-desktop-screensaver" },
            { label: "Calendar", icon: "view-calendar" },
            { label: "Weather", icon: "weather-few-clouds" },
            { label: "Catholic prayer", source: "qrc:/data/cross.svg" },
            { label: "Panel icons", icon: "view-grid" },
            { label: "Quick links", icon: "link" },
            { label: "Addons", icon: "preferences-plugin" },
            { label: "Sidebars", icon: "sidebar-expand-right" },
            { label: "Window layouts", icon: "view-split-left-right" },
            { label: "Shortcuts", icon: "preferences-desktop-keyboard-shortcut" },
            { label: "General", icon: "preferences-system" }
    ]

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // One page per topic, so no single page turns into a long scroll.
        ColumnLayout {
            Layout.fillHeight: true
            Layout.preferredWidth: 190
            Layout.maximumWidth: 190
            spacing: 0
        Kirigami.SearchField {
            id: search
            objectName: "settingsSearch"
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            placeholderText: "Search settings"
            text: win.query
            onTextChanged: win.query = text
            Keys.onReturnPressed: if (win.results.length) win.reveal(win.results[0])
            Keys.onEscapePressed: win.query = ""
        }
        QQC.Label {
            objectName: "searchEmpty"
            visible: win.query.trim().length >= 2 && win.results.length === 0
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            text: "Nothing matches."
            opacity: 0.7
            wrapMode: Text.WordWrap
        }
        QQC.ScrollView {
            visible: win.results.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                objectName: "searchResults"
                model: win.results
                delegate: QQC.ItemDelegate {
                    required property var modelData
                    required property int index
                    objectName: "searchResult" + index
                    width: ListView.view.width
                    contentItem: Column {
                        QQC.Label {
                            width: parent.width
                            text: modelData.label
                            elide: Text.ElideRight
                        }
                        QQC.Label {
                            width: parent.width
                            text: modelData.pageTitle
                            font: Kirigami.Theme.smallFont
                            opacity: 0.7
                        }
                    }
                    onClicked: win.reveal(modelData)
                }
            }
        }
        QQC.ScrollView {
            visible: win.query.trim().length < 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                topMargin: Kirigami.Units.smallSpacing
                model: win.pages
                delegate: QQC.ItemDelegate {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    text: modelData.label
                    icon.name: modelData.icon || ""
                    icon.source: modelData.source || ""
                    highlighted: win.page === index
                    onClicked: win.page = index
                }
            }
        }
        }
        Kirigami.Separator { Layout.fillHeight: true }
        StackLayout {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: win.page
            Page {
                title: "Look"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: lookGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Style:"
                        text: "Notch, grown out of the top edge"
                        QQC.ButtonGroup.group: lookGroup
                        checked: win.prefs.style.look === "notch"
                        onToggled: win.prefs.style.look = "notch"
                    }
                    QQC.RadioButton {
                        text: "Float, a pill below the edge"
                        QQC.ButtonGroup.group: lookGroup
                        checked: win.prefs.style.look === "pill"
                        onToggled: win.prefs.style.look = "pill"
                    }
                    QQC.RadioButton {
                        objectName: "lookRect"
                        text: "Rect, on the edge with straight corners"
                        QQC.ButtonGroup.group: lookGroup
                        checked: win.prefs.style.look === "rect"
                        onToggled: win.prefs.style.look = "rect"
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Accent colour:"
                        spacing: 8
                        Repeater {
                            model: ["#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff", "#8e8e93"]
                            delegate: Rectangle {
                                required property string modelData
                                readonly property bool current: !win.prefs.followsAccent && win.prefs.accent.toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                color: modelData
                                border.width: current ? 3 : 0
                                border.color: Kirigami.Theme.textColor
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.chooseAccent(parent.modelData)
                                }
                            }
                        }
                        QQC.Button {
                            text: "Custom…"
                            icon.name: "color-picker"
                            onClicked: accentDialog.open()
                        }
                    }
                    QQC.CheckBox {
                        objectName: "followAccent"
                        visible: win.prefs.hasLook
                        text: "Follow Waldrich"
                        checked: win.prefs.followsAccent
                        onToggled: win.prefs.chooseAccent(checked ? "" : win.prefs.accent)
                    }
                    QQC.CheckBox {
                        objectName: "coverTint"
                        text: "Tint music controls with the cover's colour"
                        checked: win.prefs.style.coverTint
                        onToggled: win.prefs.style.coverTint = checked
                    }
                    QQC.ComboBox {
                        objectName: "themePicker"
                        Kirigami.FormData.label: "Colours:"
                        textRole: "label"
                        valueRole: "key"
                        model: (win.prefs.hasLook ? [{ key: "", label: "Follow Waldrich" }] : [])
                            .concat([{ key: "dark", label: "Dark" }, { key: "light", label: "Light" }, { key: "system", label: "Follow Plasma" }])
                        currentIndex: Math.max(0, model.findIndex(m => m.key === (win.prefs.followsTheme ? "" : win.prefs.style.theme)))
                        onActivated: win.prefs.chooseTheme(currentValue)
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Island colour:"
                        spacing: 8
                        Repeater {
                            model: ["", "#000000", "#1c1c1e", "#0b1f33", "#1e1033", "#0f2a1d", "#2a1512", "#f2f2f7", "#fff4dc"]
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                objectName: "islandColor" + index
                                readonly property bool current: (win.prefs.style.color || "").toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                // The first one is the theme's own colour, shown half dark, half light.
                                color: modelData || "#000000"
                                border.width: current ? 3 : 1
                                border.color: current ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
                                Rectangle {
                                    visible: parent.modelData === ""
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.rightMargin: parent.border.width
                                    width: parent.width / 2 - parent.border.width
                                    height: parent.height - 2 * parent.border.width
                                    radius: height / 2
                                    color: "#f2f2f7"
                                }
                                QQC.ToolTip.visible: swatchArea.containsMouse
                                QQC.ToolTip.text: modelData === "" ? "The theme's colour" : modelData
                                MouseArea {
                                    id: swatchArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.style.color = parent.modelData
                                }
                            }
                        }
                        QQC.Button {
                            objectName: "islandColorCustom"
                            text: "Custom…"
                            icon.name: "color-picker"
                            onClicked: islandColorDialog.open()
                        }
                    }
                    ColorDialog {
                        id: islandColorDialog
                        title: "Choose the island's colour"
                        selectedColor: win.prefs.style.color || "#000000"
                        onAccepted: win.prefs.style.color = selectedColor.toString().slice(0, 7)
                    }
                    SliderRow {
                        objectName: "islandOpacity"
                        Kirigami.FormData.label: "Opacity:"
                        from: 20; to: 100; suffix: "%"
                        value: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent)
                        onMoved: v => win.prefs.style.opacity = v
                    }
                    QQC.CheckBox {
                        objectName: "translucent"
                        text: "Blur what shows through"
                        enabled: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent) < 100
                        checked: win.prefs.style.translucent
                        onToggled: {
                            // Old configs have no opacity yet; keep the one they see instead of letting it follow this box.
                            if (win.prefs.style.opacity < 0)
                                win.prefs.style.opacity = L.islandOpacity(-1, win.prefs.style.translucent)
                            win.prefs.style.translucent = checked
                        }
                    }
                    SliderRow {
                        objectName: "blurStrength"
                        Kirigami.FormData.label: "Blur strength:"
                        visible: win.blur !== null
                        enabled: win.blur !== null && win.blur.effect !== "" && win.prefs.style.translucent
                        from: 1; to: 15; suffix: ""
                        value: win.blur ? win.blur.strength : 12
                        onMoved: v => win.blur.strength = v
                    }
                    QQC.Label {
                        visible: win.blur !== null
                        Layout.maximumWidth: 380
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: win.blur && win.blur.effect === "" ? "No blur effect is running in KWin."
                            : "KWin has one blur strength for every window, so this changes the blur everywhere"
                              + (win.blur && win.blur.effect === "better_blur_dx" ? " (Better Blur DX's setting)." : ".")
                    }
                    QQC.CheckBox {
                        objectName: "liveBars"
                        text: "Level bars follow the sound"
                        checked: win.prefs.style.liveBars
                        onToggled: win.prefs.style.liveBars = checked
                    }
                    ColorDialog {
                        id: accentDialog
                        title: "Choose an accent colour"
                        selectedColor: win.prefs.accent
                        onAccepted: win.prefs.chooseAccent(selectedColor.toString())
                    }
                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        objectName: "topBarOn"
                        Kirigami.FormData.label: "With maximized windows:"
                        text: "Join the island and the addons into a top bar"
                        checked: win.prefs.topBar.enabled
                        onToggled: win.prefs.topBar.enabled = checked
                    }
                    QQC.CheckBox {
                        objectName: "topBarCorners"
                        text: "Round the screen's corners below it"
                        enabled: win.prefs.topBar.enabled && win.prefs.style.look !== "rect"
                        checked: win.prefs.topBar.corners
                        onToggled: win.prefs.topBar.corners = checked
                    }
                    QQC.Label {
                        Layout.maximumWidth: 380
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        text: "Maximized windows then start below the bar instead of going under the island."
                    }
                    Item { Kirigami.FormData.isSection: true }
                    SliderRow {
                        objectName: "islandScale"
                        Kirigami.FormData.label: "Size:"
                        from: 60; to: 200; suffix: "%"
                        // As it is on this screen, whichever it was chosen on.
                        value: Math.round(win.islandScale * 100)
                        onMoved: v => win.chooseScale(v)
                    }
                    QQC.CheckBox {
                        objectName: "followScreen"
                        text: "Keep the same proportion when the resolution changes"
                        checked: win.prefs.shape.followScreen
                        onToggled: {
                            win.chooseScale(Math.round(win.islandScale * 100))
                            win.prefs.shape.followScreen = checked
                        }
                    }
                    SliderRow {
                        objectName: "islandHeight"
                        Kirigami.FormData.label: "Height when closed:"
                        from: 20; to: 80; suffix: " px"
                        value: win.prefs.shape.height
                        onMoved: v => win.prefs.setIslandHeight(v)
                    }
                    QQC.CheckBox {
                        objectName: "alwaysTime"
                        Kirigami.FormData.label: "Time:"
                        text: "Always show it, also with music, timers and alerts"
                        checked: win.prefs.shape.alwaysTime
                        onToggled: win.prefs.shape.alwaysTime = checked
                    }
                    SliderRow {
                        objectName: "idleWidth"
                        Kirigami.FormData.label: "Width when idle:"
                        from: 100; to: 760; suffix: " px"
                        value: win.prefs.shape.idleWidth
                        onMoved: v => win.prefs.shape.idleWidth = v
                    }
                    SliderRow {
                        objectName: "compactWidth"
                        Kirigami.FormData.label: "Width with music or timer:"
                        from: 160; to: 760; suffix: " px"
                        value: win.prefs.shape.compactWidth
                        onMoved: v => win.prefs.shape.compactWidth = v
                    }
                    SliderRow {
                        objectName: "openWidth"
                        Kirigami.FormData.label: "Width when open:"
                        from: 800; to: 1200; suffix: " px"
                        value: win.prefs.shape.openWidth
                        onMoved: v => { win.prefs.shape.openWidth = v; win.openSizePicked() }
                    }
                    SliderRow {
                        objectName: "openHeight"
                        Kirigami.FormData.label: "Height when open:"
                        from: 380; to: 640; suffix: " px"
                        value: win.prefs.shape.openHeight
                        onMoved: v => { win.prefs.shape.openHeight = v; win.openSizePicked() }
                    }
                    QQC.Label {
                        Layout.maximumWidth: 380
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: "Home and Screens are only as tall as what's in them. The panel is never wider than the screen, or narrower than the closed island."
                    }
                    QQC.Button {
                        objectName: "resetSizes"
                        text: "Reset these sizes"
                        icon.name: "edit-undo"
                        enabled: win.prefs.ownSizes
                        onClicked: win.prefs.resetSizes()
                    }
                    SliderRow {
                        enabled: win.prefs.style.look !== "rect"
                        Kirigami.FormData.label: "Corner roundness:"
                        from: 0; to: 20; suffix: " px"
                        value: win.prefs.shape.radius
                        onMoved: v => win.prefs.shape.radius = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Curves at the top:"
                        enabled: win.prefs.style.look === "notch"
                        from: 0; to: 16; suffix: " px"
                        value: win.prefs.shape.ears
                        onMoved: v => win.prefs.shape.ears = v
                    }
                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        Kirigami.FormData.label: "Top of the open panel:"
                        text: "Time"
                        checked: win.prefs.panel.time
                        onToggled: win.prefs.panel.time = checked
                    }
                    QQC.CheckBox {
                        text: "Date"
                        checked: win.prefs.panel.date
                        onToggled: win.prefs.panel.date = checked
                    }
                    QQC.CheckBox {
                        objectName: "hour12"
                        Kirigami.FormData.label: "Clock:"
                        text: "12-hour (3:45 PM)"
                        checked: win.prefs.panel.hour12
                        onToggled: win.prefs.panel.hour12 = checked
                    }
                }
            }
            Page {
                title: "Behaviour"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    SliderRow {
                        Kirigami.FormData.label: "Switch music and timer every:"
                        from: 3; to: 30; suffix: " s"
                        value: win.prefs.behaviour.cycleSeconds
                        onMoved: v => win.prefs.behaviour.cycleSeconds = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "After a swipe, hold for:"
                        from: 5; to: 60; suffix: " s"
                        value: win.prefs.behaviour.swipeHoldSeconds
                        onMoved: v => win.prefs.behaviour.swipeHoldSeconds = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Keep paused music for:"
                        from: 1; to: 60; suffix: " min"
                        value: win.prefs.behaviour.pausedMinutes
                        onMoved: v => win.prefs.behaviour.pausedMinutes = v
                    }
                    QQC.CheckBox {
                        Kirigami.FormData.label: "Headphones:"
                        text: "Pause music when headphones or Bluetooth audio disconnect"
                        checked: win.prefs.behaviour.pauseOnUnplug
                        onToggled: win.prefs.behaviour.pauseOnUnplug = checked
                    }
                    QQC.CheckBox {
                        Kirigami.FormData.label: "Missing song covers:"
                        text: "Look up on iTunes (sends the artist and title to Apple)"
                        checked: win.prefs.behaviour.coverLookup
                        onToggled: win.prefs.behaviour.coverLookup = checked
                    }
                    QQC.CheckBox {
                        objectName: "lyricsSwitch"
                        Kirigami.FormData.label: "Lyrics:"
                        text: "Show lyrics in the Music tab (sends the song to the sources below when shown)"
                        checked: win.prefs.behaviour.lyrics
                        onToggled: win.prefs.behaviour.lyrics = checked
                    }
                    QQC.CheckBox {
                        objectName: "pillLyricsSwitch"
                        text: "Show the line being sung in place of the title on the pill"
                        enabled: win.prefs.behaviour.lyrics
                        checked: win.prefs.behaviour.pillLyrics
                        onToggled: win.prefs.behaviour.pillLyrics = checked
                    }
                    Repeater {
                        model: L.lyricSources
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "lyricSource_" + modelData.key
                            Kirigami.FormData.label: index === 0 ? "Lyrics sources:" : ""
                            text: modelData.label + " (" + modelData.note + ")"
                            enabled: win.prefs.behaviour.lyrics
                            checked: !win.lyricSourcesOff.includes(modelData.key)
                            onToggled: win.prefs.behaviour.lyricSourcesOff = win.toggled(win.lyricSourcesOff, modelData.key, !checked)
                        }
                    }
                    QQC.CheckBox {
                        objectName: "recognitionSwitch"
                        Kirigami.FormData.label: "What's playing?"
                        text: "A button in the Music tab that recognises the song"
                        checked: win.prefs.recognition.enabled
                        onToggled: win.prefs.recognition.enabled = checked
                    }
                    QQC.ComboBox {
                        objectName: "recognitionSource"
                        visible: win.prefs.recognition.enabled
                        model: ["Listens to what this computer plays", "Listens to the microphone"]
                        currentIndex: win.prefs.recognition.microphone ? 1 : 0
                        onActivated: index => win.prefs.recognition.microphone = index === 1
                    }
                    QQC.Label {
                        objectName: "recognitionNote"
                        Layout.fillWidth: true
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: (win.finder && win.finder.missing ? win.finder.missing + " " : "")
                              + (win.tabsOff.includes("music") ? "The Music tab is off, so the button only shows in the Music addon. " : "") + "It listens for ten seconds, only when you press the button. SongRec then sends a fingerprint of the sound to Shazam, which is Apple's: a list of its strongest notes, not the sound. The sound isn't kept."
                    }
                    QQC.ButtonGroup { id: openGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Open the panel:"
                        text: "On click"
                        QQC.ButtonGroup.group: openGroup
                        checked: !win.prefs.behaviour.openOnHover
                        onToggled: win.prefs.behaviour.openOnHover = false
                    }
                    QQC.RadioButton {
                        text: "When the pointer rests on it"
                        QQC.ButtonGroup.group: openGroup
                        checked: win.prefs.behaviour.openOnHover
                        onToggled: win.prefs.behaviour.openOnHover = true
                    }
                    QQC.Label {
                        objectName: "searchKeys"
                        Kirigami.FormData.label: "Search:"
                        text: win.searchKeys.length ? "Opens with " + win.searchKeys.join(" or ") : "No key opens it"
                    }
                    Repeater {
                        model: ["Alt+Space", "Meta"]
                        QQC.Button {
                            required property string modelData
                            objectName: "takeSearchKey-" + modelData
                            visible: win.shortcuts !== null && !win.searchKeys.includes(modelData)
                            text: modelData === "Meta" ? "Open it with the Meta key alone" : "Open it with " + modelData
                            icon.name: "input-keyboard"
                            onClicked: win.shortcuts.takeSearchKey(modelData)
                        }
                    }
                    QQC.Button {
                        objectName: "searchSources"
                        text: "Choose what it searches…"
                        icon.name: "plasma-search"
                        onClicked: win.search.openSettings()
                    }
                    QQC.CheckBox {
                        objectName: "searchRecents"
                        text: "Show what you used last in your apps"
                        checked: win.prefs.search.recents
                        onToggled: win.prefs.search.recents = checked
                    }
                    QQC.CheckBox {
                        objectName: "searchFiles"
                        text: "Look for files by name while Plasma's file index is off"
                        checked: win.prefs.search.files
                        onToggled: win.prefs.search.files = checked
                    }
                    QQC.CheckBox {
                        objectName: "searchAsk"
                        text: "Ask Claude from the search"
                        enabled: win.chat !== null && win.chat.available
                        checked: win.prefs.search.ask
                        onToggled: win.prefs.search.ask = checked
                    }
                    QQC.CheckBox {
                        objectName: "searchTerminal"
                        text: "Let it use the terminal"
                        enabled: win.chat !== null && win.chat.available && win.prefs.search.ask
                        checked: win.prefs.search.terminal
                        onToggled: win.prefs.search.terminal = checked
                    }
                    QQC.Label {
                        objectName: "searchAskNote"
                        Layout.fillWidth: true
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
                        text: win.chat !== null && win.chat.available
                              ? "Enter sends the question to Claude's newest Sonnet, through your own Claude Code. It counts towards your plan's limits. In the terminal, commands that only look things up or open an app run by themselves; the others wait for you to allow them. Meta+Space asks by voice, which needs Whisper in ~/.local/share/whisper."
                              : "Needs Claude Code, installed and signed in."
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            Page {
                title: "Alerts"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Repeater {
                        model: [
                            { key: "levels", label: "Volume and brightness (hides Plasma's box)" },
                            { key: "notifications", label: "Notifications (hides Plasma's popups)" },
                            { key: "privacy", label: "Microphone and camera in use" },
                            { key: "devices", label: "Bluetooth devices connecting" },
                            { key: "meetings", label: "Join button for meetings" },
                            { key: "power", label: "Charger plugged in or out" },
                            { key: "jobs", label: "Downloads and file copies" },
                            { key: "internet", label: "Internet down or back" },
                            { key: "disk", label: "Drive almost full" },
                            { key: "events", label: "Calendar events 5 minutes before" },
                            { key: "quakes", label: "Earthquakes felt near you (Indonesia, from BMKG)" },
                            { key: "vpn", label: "VPN connecting or dropping" },
                            { key: "memory", label: "Memory almost full" },
                            { key: "heat", label: "Processor too hot for a minute" },
                            { key: "cpu", label: "Processor too busy for a minute" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Show:" : ""
                            text: modelData.label
                            checked: win.prefs.show[modelData.key]
                            onToggled: win.prefs.show[modelData.key] = checked
                        }
                    }
                    Repeater {
                        model: [
                            { key: "memory", label: "Memory warns at:", from: 50, to: 98, suffix: "%" },
                            { key: "heat", label: "Heat warns at:", from: 60, to: 105, suffix: "°C" },
                            { key: "cpu", label: "Use warns at:", from: 50, to: 100, suffix: "%" }
                        ]
                        delegate: SliderRow {
                            required property var modelData
                            objectName: "limit-" + modelData.key
                            Kirigami.FormData.label: modelData.label
                            enabled: win.prefs.show[modelData.key]
                            from: modelData.from; to: modelData.to; suffix: modelData.suffix
                            value: win.prefs.limits[modelData.key]
                            onMoved: v => win.prefs.limits[modelData.key] = v
                        }
                    }

                    Item { Kirigami.FormData.isSection: true }
                    GridLayout {
                        Kirigami.FormData.label: "Notification sound:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        // Three fit beside the label in the smallest window.
                        columns: Math.max(3, Math.min(6, Math.floor((win.width - 400) / 120)))
                        rowSpacing: Kirigami.Units.smallSpacing
                        columnSpacing: Kirigami.Units.smallSpacing
                        Repeater {
                            model: [{ key: "", label: "None" }].concat(L.SOUNDS, [{ key: "own", label: "Your own…" }])
                            // Picking one plays it; the picked one plays again.
                            delegate: QQC.Button {
                                id: soundButton
                                required property var modelData
                                readonly property bool own: modelData.key === "own"
                                readonly property bool picked: win.prefs.chime.sound === modelData.key
                                objectName: "chimeSound-" + modelData.key
                                Layout.fillWidth: true
                                Layout.preferredWidth: 114
                                text: own && picked && win.prefs.chime.file ? L.lastSegment(win.prefs.chime.file) : modelData.label
                                checkable: true
                                checked: picked
                                icon.name: picked ? "checkmark" : ""
                                Accessible.role: Accessible.RadioButton
                                QQC.ToolTip.text: text
                                QQC.ToolTip.visible: hovered && own && picked && win.prefs.chime.file !== ""
                                onClicked: {
                                    // A click flips it by itself; it follows the choice again.
                                    checked = Qt.binding(() => picked)
                                    if (own) {
                                        chimeDialog.open()
                                        return
                                    }
                                    win.prefs.chime.sound = modelData.key
                                    if (modelData.key)
                                        win.chimeRequested()
                                }
                            }
                        }
                        FileDialog {
                            id: chimeDialog
                            title: "Choose a notification sound"
                            nameFilters: ["Audio (*.mp3 *.ogg *.oga *.opus *.flac *.wav)"]
                            onAccepted: {
                                win.prefs.chime.file = selectedFile.toString()
                                win.prefs.chime.sound = "own"
                                win.chimeRequested()
                            }
                        }
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Its volume:"
                        enabled: win.prefs.chime.sound !== ""
                        QQC.Slider {
                            objectName: "chimeVolume"
                            Layout.preferredWidth: 200
                            from: 5
                            to: 100
                            stepSize: 5
                            value: win.prefs.chime.volume
                            onMoved: win.prefs.chime.volume = Math.round(value)
                        }
                        QQC.Label { text: win.prefs.chime.volume + "%" }
                        QQC.Button {
                            objectName: "chimeTry"
                            text: "Listen"
                            onClicked: win.chimeRequested()
                        }
                    }

                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        objectName: "notificationFit"
                        Kirigami.FormData.label: "Notifications:"
                        text: "Widen the island to fit the whole message"
                        checked: win.prefs.notification.fit
                        onToggled: win.prefs.notification.fit = checked
                    }
                    SliderRow {
                        objectName: "notificationWidth"
                        Kirigami.FormData.label: "Up to:"
                        enabled: win.prefs.notification.fit
                        from: 300; to: 880; suffix: " px"
                        value: win.prefs.notification.width
                        onMoved: v => win.prefs.notification.width = v
                    }
                    QQC.Label {
                        Layout.maximumWidth: 380
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: "It stops before your addons. A longer message gets more lines."
                    }
                    QQC.CheckBox {
                        objectName: "notificationDetach"
                        enabled: win.prefs.style.look !== "pill"
                        text: "Come off the notch as a floating island"
                        checked: win.prefs.notification.detach
                        onToggled: win.prefs.notification.detach = checked
                    }
                    QQC.Button {
                        objectName: "notificationTry"
                        text: "Show me one"
                        onClicked: win.notificationRequested()
                    }

                    // What still comes in front of a full-screen game or film.
                    Item { Kirigami.FormData.isSection: true }
                    Repeater {
                        model: [
                            { key: "levels", label: "Volume and brightness" },
                            { key: "jobs", label: "Downloads and file copies" },
                            { key: "privacy", label: "Microphone and camera in use" },
                            { key: "devices", label: "Bluetooth devices connecting" },
                            { key: "power", label: "Charger plugged in or out" },
                            { key: "prayer", label: "The Liturgy of the Hours" },
                            { key: "allNotifications", label: "Show all notifications" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "fullScreen-" + modelData.key
                            Kirigami.FormData.label: index === 0 ? "Over full-screen apps:" : ""
                            text: modelData.label
                            checked: win.prefs.fullScreen[modelData.key]
                            onToggled: win.prefs.fullScreen[modelData.key] = checked
                        }
                    }
                    ColumnLayout {
                        Kirigami.FormData.label: "Urgent apps:"
                        spacing: 0
                        QQC.Label {
                            visible: win.knownApps.length === 0
                            text: "Apps show up here once they send a notification."
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.knownApps
                            delegate: RowLayout {
                                id: urgent
                                required property var modelData
                                QQC.CheckBox {
                                    id: urgentBox
                                    objectName: "urgentApp-" + urgent.modelData.key
                                    enabled: !win.prefs.fullScreen.allNotifications
                                    checked: win.urgentApps.includes(urgent.modelData.key)
                                    onToggled: win.prefs.fullScreen.urgent = win.toggled(win.urgentApps, urgent.modelData.key, checked)
                                }
                                Kirigami.Icon {
                                    enabled: urgentBox.enabled
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: Kirigami.Units.iconSizes.small
                                    source: urgent.modelData.icon || "preferences-desktop-notification"
                                    fallback: "preferences-desktop-notification"
                                }
                                QQC.Label {
                                    enabled: urgentBox.enabled
                                    text: urgent.modelData.name
                                }
                            }
                        }
                    }

                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        objectName: "historySave"
                        Kirigami.FormData.label: "History:"
                        text: "Save notifications"
                        checked: win.prefs.history.save
                        onToggled: win.prefs.history.save = checked
                    }
                    QQC.ComboBox {
                        objectName: "historyDays"
                        Kirigami.FormData.label: "Keep them for:"
                        enabled: win.prefs.history.save
                        textRole: "label"
                        valueRole: "days"
                        readonly property var choices: [
                            { days: 1, label: "1 day" },
                            { days: 7, label: "7 days" },
                            { days: 30, label: "30 days" }
                        ]
                        model: choices
                        // indexOfValue() gives -1 before the model loads, so the index is found by hand.
                        currentIndex: Math.max(0, choices.findIndex(c => c.days === win.prefs.history.days))
                        onActivated: win.prefs.history.days = currentValue
                    }
                    // Switching a kind or an app off only stops new ones; what is saved stays.
                    Repeater {
                        model: [
                            { key: "system", label: "System" },
                            { key: "apps", label: "Apps" },
                            { key: "others", label: "Others" }
                        ]
                        delegate: ColumnLayout {
                            id: kind
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Save from:" : ""
                            spacing: 0
                            QQC.CheckBox {
                                objectName: "historyKind-" + kind.modelData.key
                                text: kind.modelData.label
                                enabled: win.prefs.history.save
                                checked: win.prefs.history[kind.modelData.key]
                                onToggled: win.prefs.history[kind.modelData.key] = checked
                            }
                            Repeater {
                                model: win.knownApps.filter(a => a.kind === kind.modelData.key)
                                delegate: RowLayout {
                                    id: app
                                    required property var modelData
                                    Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                                    QQC.CheckBox {
                                        id: appBox
                                        objectName: "historyApp-" + app.modelData.key
                                        enabled: win.prefs.history.save && win.prefs.history[kind.modelData.key]
                                        checked: !win.offApps.includes(app.modelData.key)
                                        onToggled: win.prefs.history.off = win.toggled(win.offApps, app.modelData.key, !checked)
                                    }
                                    Kirigami.Icon {
                                        enabled: appBox.enabled
                                        implicitWidth: Kirigami.Units.iconSizes.small
                                        implicitHeight: Kirigami.Units.iconSizes.small
                                        source: app.modelData.icon || "preferences-desktop-notification"
                                        fallback: "preferences-desktop-notification"
                                    }
                                    QQC.Label {
                                        enabled: appBox.enabled
                                        text: app.modelData.name
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Page {
                title: "When idle"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: idleGroup }
                    Repeater {
                        model: [
                            { key: "glances", label: "Glances" },
                            { key: "animation", label: "My animation" },
                            { key: "nothing", label: "Nothing" }
                        ]
                        delegate: QQC.RadioButton {
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Show:" : ""
                            text: modelData.label
                            QQC.ButtonGroup.group: idleGroup
                            checked: win.prefs.idle.mode === modelData.key
                            onToggled: win.prefs.idle.mode = modelData.key
                        }
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        Kirigami.FormData.label: "Glances:"
                        text: "Events starting in 30 minutes or less"
                        checked: win.prefs.idle.events
                        onToggled: win.prefs.idle.events = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Battery (warns at 15% or less)"
                        checked: win.prefs.idle.battery
                        onToggled: win.prefs.idle.battery = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Time"
                        checked: win.prefs.idle.time
                        onToggled: win.prefs.idle.time = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Weather"
                        checked: win.prefs.idle.weather
                        onToggled: win.prefs.idle.weather = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Pending system updates"
                        checked: win.prefs.idle.updates
                        onToggled: win.prefs.idle.updates = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Next task from the To-Do list"
                        checked: win.prefs.idle.todo
                        onToggled: win.prefs.idle.todo = checked
                    }
                    QQC.ComboBox {
                        id: artPicker
                        visible: win.prefs.idle.mode === "animation"
                        Kirigami.FormData.label: "Animation:"
                        readonly property string current: win.prefs.idle.animation || "builtin:aurora"
                        textRole: "label"
                        valueRole: "key"
                        model: [
                            { key: "builtin:aurora", label: "Aurora" },
                            { key: "builtin:wave", label: "Wave" },
                            { key: "builtin:fireflies", label: "Fireflies" },
                            { key: "builtin:cat", label: "Cat" },
                            { key: "file", label: "My own GIF or WebP…" }
                        ]
                        currentIndex: current.startsWith("builtin:") ? Math.max(0, indexOfValue(current)) : 4
                        onActivated: {
                            if (currentValue === "file")
                                animationDialog.open()
                            else
                                win.prefs.idle.animation = currentValue
                        }
                    }
                    RowLayout {
                        visible: win.prefs.idle.mode === "animation" && !artPicker.current.startsWith("builtin:")
                        Kirigami.FormData.label: "File:"
                        QQC.Label {
                            Layout.maximumWidth: 200
                            elide: Text.ElideMiddle
                            text: decodeURIComponent(artPicker.current.split("/").pop())
                        }
                        QQC.Button {
                            text: "Change…"
                            icon.name: "document-open"
                            onClicked: animationDialog.open()
                        }
                    }
                    QQC.Label {
                        visible: win.prefs.idle.mode === "animation"
                        text: "Point at the island to see it play."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "animation"
                        text: "Only play when the pointer is on the island"
                        checked: win.prefs.idle.animateOnHoverOnly
                        onToggled: win.prefs.idle.animateOnHoverOnly = checked
                    }
                    FileDialog {
                        id: animationDialog
                        title: "Choose an animation"
                        nameFilters: ["Animations (*.gif *.webp)"]
                        onAccepted: win.prefs.idle.animation = selectedFile.toString()
                        onRejected: artPicker.currentIndex = artPicker.current.startsWith("builtin:") ? artPicker.indexOfValue(artPicker.current) : 4
                    }
                }
            }
            Page {
                title: "Calendar"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ComboBox {
                        objectName: "holidayCountry"
                        Kirigami.FormData.label: "Holidays and festivals:"
                        textRole: "label"
                        valueRole: "key"
                        readonly property string autoKey: L.holidayCountry("auto", Qt.locale().name, win.country)
                        model: [{ key: "auto", label: "Automatic" + (autoKey ? " (" + L.holidayLabel(autoKey) + ")" : "") }, { key: "", label: "None" }]
                               .concat(L.HOLIDAY_COUNTRIES.map(c => ({ key: c.key, label: c.label })))
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.calendar.holidays))
                        onActivated: win.prefs.calendar.holidays = currentValue
                    }
                    QQC.CheckBox {
                        objectName: "observances"
                        text: "Include festivals and religious days, not only public holidays"
                        enabled: L.holidayCountry(win.prefs.calendar.holidays, Qt.locale().name, win.country) !== ""
                        checked: win.prefs.calendar.observances
                        onToggled: win.prefs.calendar.observances = checked
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Check for changes every:"
                        from: 5; to: 120; suffix: " min"
                        value: win.prefs.calendar.refreshMinutes
                        onMoved: v => win.prefs.calendar.refreshMinutes = v
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Google account:"
                        visible: win.google !== null
                        QQC.Label {
                            objectName: "googleState"
                            visible: text !== ""
                            text: !win.google ? "" : win.google.busy ? "Waiting for your browser…" : win.google.signedIn ? win.google.email : ""
                            textFormat: Text.PlainText
                        }
                        QQC.Button {
                            objectName: "googleSignIn"
                            visible: win.google !== null && !win.google.busy && !win.google.signedIn
                            text: win.google && win.google.needsSignIn ? "Sign in again" : "Sign in with Google…"
                            onClicked: win.google.hasClient ? win.google.signIn() : clientDialog.open()
                        }
                        QQC.Button {
                            objectName: "googleSignOut"
                            visible: win.google !== null && (win.google.busy || win.google.hasClient)
                            text: win.google && win.google.busy ? "Cancel" : win.google && win.google.signedIn ? "Sign out" : "Forget"
                            onClicked: win.google.busy ? win.google.cancel() : win.google.signOut()
                        }
                    }
                    QQC.Label {
                        objectName: "googleError"
                        visible: text !== ""
                        text: win.google ? win.google.error : ""
                        // Google's own words, so never as markup.
                        textFormat: Text.PlainText
                        color: Kirigami.Theme.negativeTextColor
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 300
                    }
                    QQC.Label {
                        visible: win.google !== null && !win.google.hasClient
                        text: "For a calendar without a secret address. It asks for the JSON file of your own Google Cloud desktop app, and can only read."
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 300
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    FileDialog {
                        id: clientDialog
                        title: "Choose the Google client file"
                        nameFilters: ["Google client file (*.json)"]
                        onAccepted: win.google.signIn(selectedFile)
                    }
                    // One child for the whole list: rows added later would otherwise land at the end of the form.
                    ColumnLayout {
                        Kirigami.FormData.label: "Calendars:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        QQC.Label {
                            visible: win.calendarUrls.length === 0
                            text: "None yet"
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.calendarUrls
                            delegate: RowLayout {
                                required property string modelData
                                QQC.Switch {
                                    text: L.calendarLabel(modelData)
                                    checked: !win.disabledUrls.includes(modelData)
                                    onToggled: win.prefs.calendar.disabled = win.toggled(win.disabledUrls, modelData, !checked)
                                }
                                QQC.ToolButton {
                                    icon.name: "edit-delete-remove"
                                    text: "Remove"
                                    display: QQC.AbstractButton.IconOnly
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: {
                                        win.prefs.calendar.icsUrls = win.calendarUrls.filter(u => u !== modelData)
                                        win.prefs.calendar.disabled = win.disabledUrls.filter(u => u !== modelData)
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Add a calendar:"
                        QQC.TextField {
                            id: newUrl
                            Layout.preferredWidth: 240
                            // It's a secret link, so keep it off the screen.
                            echoMode: TextInput.Password
                            placeholderText: "Secret address in iCal format"
                            onAccepted: addButton.clicked()
                        }
                        QQC.Button {
                            id: addButton
                            text: "Add"
                            enabled: /^https?:\/\//.test(newUrl.text.trim()) && !win.calendarUrls.includes(newUrl.text.trim())
                            onClicked: {
                                win.prefs.calendar.icsUrls = win.calendarUrls.concat([newUrl.text.trim()])
                                newUrl.clear()
                            }
                        }
                    }
                    QQC.Label {
                        text: "Google Calendar → Settings → your calendar → Integrate calendar → Secret address in iCal format."
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 300
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    RowLayout {
                        visible: win.calendar !== null && win.calendar.configured
                        QQC.Button {
                            text: "Refresh now"
                            icon.name: "view-refresh"
                            onClicked: win.calendar.refresh()
                        }
                        QQC.Label {
                            opacity: 0.7
                            text: !win.calendar || !win.calendar.loaded ? ""
                                : win.calendar.ok ? "Updated " + L.clockTime(win.calendar.lastSuccess, win.prefs.panel.hour12)
                                : "Couldn't reach the calendar"
                        }
                    }
                }
            }
            Page {
                title: "Weather"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: placeGroup }
                    QQC.RadioButton {
                        id: autoPlace
                        Kirigami.FormData.label: "Location:"
                        text: "Find automatically"
                        QQC.ButtonGroup.group: placeGroup
                        checked: win.prefs.weather.city === ""
                        onToggled: win.prefs.weather.city = ""
                    }
                    QQC.RadioButton {
                        id: manualPlace
                        text: win.prefs.weather.city !== "" ? "Use " + win.prefs.weather.city : "Use a city I choose"
                        QQC.ButtonGroup.group: placeGroup
                        checked: win.prefs.weather.city !== ""
                    }
                    RowLayout {
                        visible: manualPlace.checked
                        QQC.TextField {
                            id: cityField
                            Layout.preferredWidth: 200
                            placeholderText: "City name"
                            onAccepted: findButton.clicked()
                        }
                        QQC.Button {
                            id: findButton
                            text: "Find"
                            enabled: cityField.text.trim() !== ""
                            onClicked: win.findCity(cityField.text.trim())
                        }
                    }
                    QQC.Label {
                        id: cityStatus
                        visible: manualPlace.checked && text !== ""
                        opacity: 0.7
                    }
                    QQC.ButtonGroup { id: unitGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Temperature:"
                        text: "Celsius (°C)"
                        QQC.ButtonGroup.group: unitGroup
                        checked: !win.prefs.weather.fahrenheit
                        onToggled: win.prefs.weather.fahrenheit = false
                    }
                    QQC.RadioButton {
                        text: "Fahrenheit (°F)"
                        QQC.ButtonGroup.group: unitGroup
                        checked: win.prefs.weather.fahrenheit
                        onToggled: win.prefs.weather.fahrenheit = true
                    }
                }
            }
            Page {
                title: "Catholic prayer"
                Kirigami.FormLayout {
                    id: catholicForm
                    Layout.fillWidth: true
                    // The addon shows the same Hours, with or without the ones on Home.
                    readonly property bool on: win.prefs.catholic.hours || A.isOn(A.parse(win.prefs.addons.list), "hours")
                    readonly property string language: C.language(win.prefs.catholic.language, Qt.locale().name, win.country)
                    QQC.ComboBox {
                        objectName: "catholicLanguage"
                        Kirigami.FormData.label: "Prayers in:"
                        textRole: "label"
                        valueRole: "key"
                        readonly property var choices: [
                            { key: "auto", label: "Automatic (" + (C.language("auto", Qt.locale().name, win.country) === "pt" ? "Português" : "English") + ")" },
                            { key: "en", label: "English" },
                            { key: "pt", label: "Português" }
                        ]
                        model: choices
                        currentIndex: Math.max(0, choices.findIndex(c => c.key === win.prefs.catholic.language))
                        onActivated: win.prefs.catholic.language = currentValue
                    }
                    QQC.CheckBox {
                        objectName: "rosaryEnabled"
                        Kirigami.FormData.label: "Rosary:"
                        text: "Show the Rosary tab"
                        checked: win.prefs.catholic.rosary
                        onToggled: win.prefs.catholic.rosary = checked
                    }
                    QQC.Label {
                        text: "Five decades with the day's mysteries, one prayer at a time. Space or → goes on, ← goes back."
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 380
                        opacity: 0.7
                    }
                    QQC.CheckBox {
                        objectName: "hoursEnabled"
                        Kirigami.FormData.label: "Liturgy of the Hours:"
                        text: "Show the Hours on Home, with an alert at each"
                        checked: win.prefs.catholic.hours
                        onToggled: win.prefs.catholic.hours = checked
                    }
                    QQC.Label {
                        text: "Click an hour or its alert to open the day's text in the browser: " + (catholicForm.language === "pt" ? "liturgiadashoras.online" : "universalis.com") + "."
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 380
                        opacity: 0.7
                    }
                    Repeater {
                        model: C.HOUR_KEYS.length
                        delegate: RowLayout {
                            id: hourRow
                            required property int index
                            readonly property string key: C.HOUR_KEYS[index]
                            Kirigami.FormData.label: C.HOUR_NAMES[catholicForm.language][index] + ":"
                            enabled: catholicForm.on
                            QQC.CheckBox {
                                id: hourOn
                                objectName: "hourOn-" + hourRow.key
                                checked: !L.toList(win.prefs.catholic.hoursOff).includes(hourRow.key)
                                onToggled: win.setHourOn(hourRow.key, checked)
                            }
                            QQC.TextField {
                                objectName: "hourTime-" + hourRow.key
                                enabled: hourOn.checked
                                Layout.preferredWidth: 80
                                horizontalAlignment: Text.AlignHCenter
                                text: L.toList(win.prefs.catholic.hourTimes)[hourRow.index] || C.HOUR_DEFAULTS[hourRow.index]
                                validator: RegularExpressionValidator { regularExpression: /([01]?\d|2[0-3]):[0-5]\d/ }
                                onEditingFinished: win.setHourTime(hourRow.index, text)
                            }
                        }
                    }
                }
            }
            Page {
                title: "Panel icons"
                ColumnLayout {
                    id: iconsForm
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                    Layout.rightMargin: Kirigami.Units.largeSpacing * 3
                    spacing: Kirigami.Units.largeSpacing * 2
                    readonly property var tabs: L.PANEL_TABS.filter(t => !t.button && !win.tabsOff.includes(t.key) && (t.key !== "rosary" || win.prefs.catholic.rosary))
                    readonly property var pinned: L.pinnedTabs(win.prefs.panel.pinned, win.prefs.panel.extraTool)
                    readonly property var buttons: L.QUICK_BUTTONS.map(b => b.key)
                    QQC.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        text: "The pinned ones have an icon at the top of the open panel; the others are in its ⋯ menu. Click one to change that, or drag it. Tabs go in the order you want."
                    }
                    IconPicker {
                        objectName: "settingsTabPicker"
                        Layout.fillWidth: true
                        title: "Tabs"
                        items: iconsForm.tabs
                        pinned: iconsForm.pinned
                        onPicked: keys => win.prefs.panel.pinned = JSON.stringify(L.keepPinned(iconsForm.pinned, iconsForm.tabs, keys))
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        QQC.Label {
                            text: "Switched on"
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                        GridLayout {
                            id: tabGrid
                            Layout.fillWidth: true
                            columns: Math.max(1, Math.floor(iconsForm.width / (Kirigami.Units.gridUnit * 9)))
                            columnSpacing: Kirigami.Units.largeSpacing
                            Repeater {
                                // The Rosary has its own switch.
                                model: L.PANEL_TABS.filter(t => t.key !== "rosary")
                                QQC.CheckBox {
                                    required property var modelData
                                    objectName: "tabOn-" + modelData.key
                                    // Without saving there's nothing to list, whatever is chosen here.
                                    readonly property bool unsaved: modelData.key === "notifications" && !win.prefs.history.save
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    text: modelData.label
                                    enabled: modelData.key !== "home" && !unsaved
                                    checked: !win.tabsOff.includes(modelData.key) && !unsaved
                                    onToggled: win.prefs.panel.tabsOff = win.toggled(win.tabsOff, modelData.key, !checked)
                                }
                            }
                        }
                        QQC.Label {
                            objectName: "tabsNote"
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            opacity: 0.7
                            text: "A tab that's off isn't in the panel or its ⋯ menu, and what would open it opens Home, which always stays. Only the tab goes: your notes, tasks, clipboard history and notifications are kept, and addons and sidebars that show the same go on."
                                  + (win.prefs.history.save ? "" : " Notifications has no tab while saving them is off, on the Alerts page.")
                                  + " The Rosary's switch is on the Catholic prayer page."
                        }
                    }
                    IconPicker {
                        objectName: "settingsButtonPicker"
                        Layout.fillWidth: true
                        title: "Quick buttons"
                        ordered: false
                        items: L.QUICK_BUTTONS
                        pinned: iconsForm.buttons.filter(k => !win.hiddenButtons.includes(k))
                        onPicked: keys => win.prefs.quickButtons.hidden = iconsForm.buttons.filter(k => !keys.includes(k))
                    }
                }
            }
            Page {
                title: "Quick links"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    // One child for the whole list: rows added later would otherwise land at the end of the form.
                    ColumnLayout {
                        Kirigami.FormData.label: "Links:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        QQC.Label {
                            visible: win.links.length === 0
                            text: "None yet"
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.links
                            delegate: RowLayout {
                                required property var modelData
                                required property int index
                                QQC.Label {
                                    Layout.preferredWidth: 220
                                    elide: Text.ElideRight
                                    text: (modelData.name || L.linkName(modelData.url)) + "  ·  " + L.linkName(modelData.url)
                                }
                                QQC.ToolButton {
                                    icon.name: "go-up"
                                    text: "Move up"
                                    display: QQC.AbstractButton.IconOnly
                                    enabled: index > 0
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: win.saveLinks(win.moved(win.links, index, index - 1))
                                }
                                QQC.ToolButton {
                                    icon.name: "edit-delete-remove"
                                    text: "Remove"
                                    display: QQC.AbstractButton.IconOnly
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: win.saveLinks(win.links.filter((_, i) => i !== index))
                                }
                            }
                        }
                    }
                    QQC.TextField {
                        id: linkAddress
                        Kirigami.FormData.label: "Add a link:"
                        Layout.preferredWidth: 280
                        placeholderText: "Site or folder, e.g. ~/Documents"
                        onAccepted: addLink.clicked()
                    }
                    RowLayout {
                        QQC.TextField {
                            id: linkName
                            Layout.preferredWidth: 200
                            placeholderText: "Name (optional)"
                            onAccepted: addLink.clicked()
                        }
                        QQC.Button {
                            id: addLink
                            text: "Add"
                            icon.name: "list-add"
                            enabled: linkAddress.text.trim() !== ""
                            onClicked: {
                                const url = L.linkUrl(linkAddress.text, StandardPaths.writableLocation(StandardPaths.HomeLocation).toString())
                                win.saveLinks(win.links.concat([{ name: linkName.text.trim(), url: url }]))
                                linkAddress.clear()
                                linkName.clear()
                            }
                        }
                    }
                    QQC.Label {
                        text: "They open from the island: ⋯ → Quick links."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            Page {
                title: "Addons"
                AddonsSettings {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                    Layout.rightMargin: Kirigami.Units.largeSpacing * 2
                    prefs: win.prefs
                    tray: win.tray
                    assistants: win.assistants
                    phones: win.phones
                    prices: win.prices
                    bluetooth: win.bluetooth
                    network: win.network
                    screens: win.screens
                    night: win.night
                    gpu: win.gpu
                    session: win.session
                }
            }
            Page {
                title: "Sidebars"
                SidebarsSettings {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                    Layout.rightMargin: Kirigami.Units.largeSpacing * 2
                    prefs: win.prefs
                    shortcuts: win.shortcuts
                    hubs: win.hubs
                }
            }
            Page {
                title: "Window layouts"
                TilingSettings {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                    Layout.rightMargin: Kirigami.Units.largeSpacing * 2
                    prefs: win.prefs
                    screenSize: win.screenSize
                    kzones: win.kzonesLayouts
                }
            }
            Page {
                title: "Shortcuts"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.CheckBox {
                        objectName: "shortcutsSwitch"
                        text: "A list of every shortcut, to look up and change"
                        checked: win.prefs.shortcuts.enabled
                        onToggled: win.prefs.shortcuts.enabled = checked
                    }
                    QQC.Button {
                        objectName: "shortcutsOpen"
                        enabled: win.prefs.shortcuts.enabled
                        text: "Open the list"
                        icon.name: "preferences-desktop-keyboard-shortcut"
                        onClicked: win.shortcutsRequested()
                    }
                    QQC.Label {
                        objectName: "listKeys"
                        Kirigami.FormData.label: "Its keys:"
                        enabled: win.prefs.shortcuts.enabled
                        text: win.listKeys.length ? win.listKeys.join(" or ") : "None. The search finds it too, as “shortcuts”."
                    }
                    QQC.Button {
                        objectName: "takeListKey"
                        visible: win.shortcuts !== null && win.prefs.shortcuts.enabled && !win.listKeys.includes("Meta+Tab")
                        text: "Open it with Meta+Tab"
                        icon.name: "input-keyboard"
                        onClicked: win.shortcuts.takeListKey("Meta+Tab")
                    }
                    QQC.Label {
                        objectName: "listKeyHolder"
                        // Asked again each time the page is shown.
                        readonly property string holder: win.visible && win.shortcuts && !win.listKeys.includes("Meta+Tab") ? win.shortcuts.holder("Meta+Tab") : ""
                        visible: holder !== "" && win.prefs.shortcuts.enabled
                        Layout.fillWidth: true
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: "Meta+Tab is " + holder + ". It would no longer do that; other keys for it stay."
                    }
                }
            }
            Page {
                title: "General"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.Switch {
                        Kirigami.FormData.label: "Start at login:"
                        enabled: win.appConfig !== null
                        checked: win.appConfig ? win.appConfig.autostart : false
                        onToggled: if (win.appConfig) win.appConfig.autostart = checked
                    }
                    QQC.Button {
                        objectName: "dockSettings"
                        Kirigami.FormData.label: "Dock:"
                        text: "Open the dock's settings"
                        icon.name: "waldrichdock"
                        visible: win.hasDock
                        onClicked: win.dockSettingsRequested()
                    }
                    QQC.Button {
                        objectName: "tourAgain"
                        Kirigami.FormData.label: "Getting started:"
                        text: "Show the tour again"
                        icon.name: "help-hint"
                        onClicked: win.tourRequested()
                    }
                    QQC.Button {
                        text: "Reset to defaults"
                        icon.name: "edit-reset"
                        onClicked: win.prefs.reset()
                    }
                    QQC.Label {
                        text: "Your calendars and animation file are kept."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
        }
    }

    function setHourOn(key, on) {
        const off = L.toList(win.prefs.catholic.hoursOff).filter(k => k !== key)
        win.prefs.catholic.hoursOff = on ? off : off.concat([key])
    }
    function setHourTime(index, text) {
        const list = C.HOUR_DEFAULTS.map((d, i) => L.toList(win.prefs.catholic.hourTimes)[i] || d)
        list[index] = text.padStart(5, "0")
        win.prefs.catholic.hourTimes = list
    }

    function findCity(name) {
        cityStatus.text = "Looking…"
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            let hit = null
            try {
                const results = JSON.parse(xhr.responseText).results
                hit = results && results.length ? results[0] : null
            } catch (e) {}
            if (xhr.status !== 200 || !hit) {
                cityStatus.text = xhr.status === 200 ? "No city found with that name" : "Couldn't search right now"
                return
            }
            win.prefs.weather.latitude = hit.latitude
            win.prefs.weather.longitude = hit.longitude
            win.prefs.weather.country = hit.country_code || ""
            win.prefs.weather.city = hit.name
            cityStatus.text = "Using " + hit.name + (hit.country ? ", " + hit.country : "")
            cityField.clear()
        }
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name))
        xhr.send()
    }

    // The setting a search result led to, flashed for a moment.
    Rectangle {
        id: flash
        property var target: null
        parent: win.contentItem
        z: 100
        radius: 6
        color: "transparent"
        border.color: Kirigami.Theme.highlightColor
        border.width: 2
        opacity: 0
        SequentialAnimation {
            id: flashAnim
            NumberAnimation { target: flash; property: "opacity"; to: 1; duration: Motion.ms(120) }
            PauseAnimation { duration: 900 }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: Motion.ms(400) }
        }
    }

    component Page: QQC.ScrollView {
        id: pageView
        property string title
        default property alias content: column.data
        contentWidth: availableWidth
        ColumnLayout {
            id: column
            width: pageView.availableWidth
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Heading {
                Layout.topMargin: Kirigami.Units.largeSpacing * 2
                Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                text: pageView.title
                level: 2
            }
        }
    }

    component SliderRow: RowLayout {
        id: row
        property int from
        property int to
        property int value
        property string suffix
        signal moved(int v)
        QQC.Slider {
            Layout.preferredWidth: 200
            from: row.from
            to: row.to
            stepSize: 1
            value: row.value
            onMoved: row.moved(Math.round(value))
        }
        QQC.Label {
            text: row.value + row.suffix
            Layout.minimumWidth: 60
        }
    }
}
