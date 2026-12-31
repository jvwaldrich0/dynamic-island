import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A
import "logic.js" as L
import "sidebar.js" as S
import "weather.js" as W

// One addon's content on its block. empty means it has nothing to show: no battery, no tray icons.
Item {
    id: chip
    required property var addon
    // The block it's in.
    property Item block: null
    // How far beyond its own edges it takes clicks.
    property real reachLeft: 5
    property real reachRight: 5
    // AddonBar, which holds what the addons read from.
    required property var bar
    readonly property var options: addon.options
    readonly property bool empty: !loader.item || loader.item.empty === true || loader.item.implicitWidth <= 0
    // More to show while pointed at, below the block.
    readonly property bool hasDetail: addon.id === "claude" && !empty && accounts.length > 0
    readonly property var accounts: addon.id === "claude" ? A.usageAccounts(bar.assistants, options) : []

    readonly property bool hovered: chipHover.hovered
    HoverHandler { id: chipHover; margin: Math.max(chip.reachLeft, chip.reachRight) }
    // Only within its own reach: on a joined block the margins of two addons overlap.
    readonly property bool pointed: hovered && chipHover.point.position.x >= -reachLeft && chipHover.point.position.x < width + reachRight
    // The sidebar it opens, or "".
    readonly property string side: S.SIDES.find(s => S.ADDONS[s] === addon.id) || ""
    readonly property bool opens: !["tray", "menu"].includes(addon.id) && A.popup(addon.id) !== null
    onPointedChanged: pointed && opens && bar.openOnHover ? resting.restart() : resting.stop()
    Timer {
        id: resting
        interval: chip.bar.hoverMs
        onTriggered: if (chip.bar.popupChip !== chip && !chip.empty) chip.bar.peek(() => chip.bar.togglePopup(chip))
    }

    objectName: "addon-" + addon.id
    visible: !empty
    implicitWidth: empty ? 0 : loader.item.implicitWidth

    // A click opens the popup, except on the tray and the Global menu, whose icons and titles take their own.
    MouseArea {
        anchors.fill: parent
        anchors.leftMargin: -chip.reachLeft
        anchors.rightMargin: -chip.reachRight
        enabled: !["tray", "menu"].includes(chip.addon.id)
        acceptedButtons: chip.addon.id === "music" ? Qt.LeftButton | Qt.MiddleButton : Qt.LeftButton
        onClicked: mouse => {
            resting.stop()
            if (chip.addon.id === "claude")
                chip.bar.assistants.forEach(s => s.refresh(true))
            else if (mouse.button === Qt.MiddleButton)
                chip.bar.island.player.PlayPause()
            else if (chip.addon.id === "search")
                chip.bar.searchRequested()
            else if (chip.side !== "")
                chip.bar.sidebarRequested(chip.side)
            else if (A.popup(chip.addon.id))
                chip.bar.togglePopup(chip)
        }
        property int turned: 0
        onWheel: wheel => {
            const desktops = chip.addon.id === "desktops"
            // Those that take the steps themselves.
            const light = chip.addon.id === "brightness" ? chip.bar.screens : chip.addon.id === "nightlight" ? chip.bar.night : null
            if (!desktops && !light && (!["music", "mixer"].includes(chip.addon.id) || !chip.bar.island)) {
                wheel.accepted = false
                return
            }
            const v = L.wheelSteps(turned, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
            turned = v.accum
            // Down goes on to the next desktop.
            if (v.steps !== 0 && desktops)
                chip.bar.desktops.step(-v.steps)
            else if (v.steps !== 0 && light)
                light.step(v.steps)
            else if (v.steps !== 0)
                chip.bar.island.volumeStep(v.steps)
        }
    }
    Loader {
        id: loader
        height: parent.height
        sourceComponent: ({ claude: claude, date: date, weather: weather, system: system, battery: battery, tray: tray,
                             gpu: gpu, music: music, profile: profile, session: session, menu: menu, hours: hours, desktops: desktops, phone: phone, prices: prices, bluetooth: bluetooth, network: network,
                             brightness: brightness, nightlight: nightlight, jobs: jobs, failures: failures, disks: disks, store: store, backup: backup, games: games, firewall: firewall,
                             sidebarLeft: sidebar, sidebarRight: sidebar })[chip.addon.id] || tab
    }

    component Label: Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: palette.windowText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    component Temperature: Row {
        id: sky
        height: chip.height
        spacing: 6
        readonly property var source: chip.bar.weather
        readonly property bool empty: !source || isNaN(source.temperature)
        Kirigami.Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            source: W.describe(sky.source ? sky.source.code : -1).icon
            color: palette.windowText
            isMask: true
        }
        Label { text: sky.empty ? "" : sky.source.temperature + "°" }
    }

    Component {
        id: date
        Row {
            id: day
            spacing: 10
            readonly property date now: chip.bar.now
            Label {
                objectName: "addonTime"
                visible: chip.options.clock
                text: L.clockTime(day.now, chip.bar.hour12)
            }
            Label {
                text: Qt.formatDate(day.now, chip.options.format === "long" ? "dddd, d MMMM" : chip.options.format === "numeric" ? Qt.locale().dateFormat(Locale.ShortFormat) : "ddd d MMM")
            }
            Temperature {
                objectName: "addonTemperature"
                visible: chip.options.weather && !empty
            }
        }
    }
    Component {
        id: weather
        Temperature {
            Label {
                visible: chip.options.city && text !== ""
                text: parent.source ? parent.source.city || "" : ""
                color: palette.placeholderText
                font.weight: Font.Normal
            }
        }
    }
    Component {
        id: system
        Row {
            id: numbers
            spacing: 10
            property int cpu: -1
            property int memory: -1
            property int heat: -1
            property var more: ({ clock: 0, disk: -1, rx: -1, tx: -1, uptime: 0 })
            readonly property bool wantsMore: chip.options.clock || chip.options.disk || chip.options.network || chip.options.uptime
            readonly property bool empty: !chip.options.cpu && !chip.options.memory && !chip.options.heat && !wantsMore
            function read() {
                if (chip.options.cpu && chip.bar.stats)
                    cpu = chip.bar.stats.cpuSinceLast()
                if (chip.options.memory && chip.bar.status)
                    memory = chip.bar.status.memoryUsedPercent()
                if (chip.options.heat && chip.bar.status)
                    heat = chip.bar.status.cpuTemperature()
                if (wantsMore && chip.bar.stats)
                    more = chip.bar.stats.extras()
            }
            Connections {
                target: chip
                function onOptionsChanged() { numbers.read() }
            }
            Timer {
                interval: 3000
                repeat: true
                triggeredOnStart: true
                // Nobody is at the computer, or the blocks are folded away: read nothing.
                running: !chip.bar.asleep
                onTriggered: numbers.read()
            }
            Repeater {
                model: [
                    { on: chip.options.cpu, name: "CPU", text: chip.unit(numbers.cpu, "%"), hot: numbers.cpu >= 90 },
                    { on: chip.options.clock, name: "", text: numbers.more.clock > 0 ? numbers.more.clock.toFixed(1) + " GHz" : "–", widest: "8.8 GHz" },
                    { on: chip.options.heat, name: "", text: chip.unit(numbers.heat, "°"), hot: numbers.heat >= 90, widest: "88°" },
                    { on: chip.options.memory, name: "RAM", text: chip.unit(numbers.memory, "%"), hot: numbers.memory >= 90 },
                    { on: chip.options.disk, name: "DISK", text: chip.unit(numbers.more.disk, "%"), hot: numbers.more.disk >= 90 },
                    { on: chip.options.network, name: "↓", text: L.rateText(numbers.more.rx), widest: "88.8 MB/s" },
                    { on: chip.options.network, name: "↑", text: L.rateText(numbers.more.tx), widest: "88.8 MB/s" },
                    { on: chip.options.uptime, name: "UP", text: L.uptimeText(numbers.more.uptime) }
                ]
                delegate: Number { height: numbers.height }
            }
        }
    }
    function unit(value, sign) { return value < 0 ? "–" : value + sign }
    component Number: Row {
        id: number
        // { on, name, text, hot, widest }
        required property var modelData
        visible: modelData.on
        spacing: 4
        Label {
            visible: text !== ""
            text: number.modelData.name
            color: palette.placeholderText
            font.pixelSize: 10
        }
        Label {
            id: value
            // Room for the widest reading in this font, so the block doesn't twitch with every one:
            // an alert is as wide as what's between the blocks, and a block that grows folds the next.
            width: Math.max(implicitWidth, Math.ceil(widest.advanceWidth))
            text: number.modelData.text
            color: number.modelData.hot === true ? "#ff6b6b" : palette.windowText
            TextMetrics {
                id: widest
                font: value.font
                text: number.modelData.widest || "88%"
            }
        }
    }
    Component {
        id: gpu
        Row {
            id: card
            spacing: 10
            readonly property var source: chip.bar.gpu
            readonly property var read: source ? source.card : ({})
            readonly property bool told: read.name !== undefined
            Label {
                visible: !card.told || card.source.asleep
                text: !card.source || !card.source.available ? "No NVIDIA driver" : card.source.asleep ? "GPU asleep" : "GPU"
                color: palette.placeholderText
            }
            Repeater {
                model: !card.told || card.source.asleep ? [] : [
                    { on: chip.options.use, name: "GPU", text: chip.unit(card.read.use, "%"), hot: card.read.use >= 95 },
                    { on: chip.options.heat, name: "", text: chip.unit(card.read.heat, "°"), hot: card.read.heat >= 85, widest: "88°" },
                    { on: chip.options.memory, name: "VRAM", text: chip.unit(A.share(card.read.memoryUsed, card.read.memoryTotal), "%") },
                    { on: chip.options.power, name: "", text: chip.unit(card.read.power, " W"), widest: "888 W" },
                    { on: chip.options.clock, name: "", text: chip.unit(card.read.clock, " MHz"), widest: "8888 MHz" }
                ]
                delegate: Number { height: card.height }
            }
        }
    }
    Component {
        id: music
        Row {
            id: song
            spacing: 8
            readonly property var island: chip.bar.island
            readonly property var player: island ? island.player : null
            readonly property bool empty: !player
            readonly property string line: {
                const l = chip.bar.wantsLyrics && island.lyrics && island.lyrics.state === "synced" ? island.lyrics : null
                return l ? L.lyricTextAt(l.lines, island.songClock.value / 1000) : ""
            }
            CoverArt {
                visible: chip.options.cover
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                radius: 5
                source: song.player ? song.island.artUrl : ""
                fallbackIcon: song.player ? song.player.iconName || song.player.desktopEntry || "" : ""
            }
            Label {
                objectName: "addonSong"
                readonly property string title: !song.player ? "" : chip.options.artist ? L.songLabel(song.player) : song.player.track || ""
                text: song.line || title
                // The words change every few seconds: with them on, the block keeps one width.
                width: chip.bar.wantsLyrics && song.island.lyrics && song.island.lyrics.state === "synced" ? chip.options.width : Math.min(implicitWidth, chip.options.width)
                elide: Text.ElideRight
            }
            Bars {
                visible: chip.options.bars
                anchors.verticalCenter: parent.verticalCenter
                running: chip.bar.songPlaying
                level: song.island ? song.island.audioLevel : -1
                color: song.island ? song.island.musicTint : palette.windowText
            }
            Row {
                visible: chip.options.buttons
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                ControlButton { iconName: "media-skip-backward"; iconSize: 14; enabled: song.player && song.player.canGoPrevious; onClicked: song.player.Previous() }
                ControlButton {
                    objectName: "addonPlayPause"
                    iconName: song.player && song.player.playbackStatus === L.Status.Playing ? "media-playback-pause" : "media-playback-start"
                    iconSize: 16
                    onClicked: song.player.PlayPause()
                }
                ControlButton { iconName: "media-skip-forward"; iconSize: 14; enabled: song.player && song.player.canGoNext; onClicked: song.player.Next() }
            }
        }
    }
    Component {
        id: profile
        Row {
            id: me
            spacing: 8
            readonly property var person: A.profile(chip.options, chip.bar.session)
            CoverArt {
                visible: chip.options.photo || (!chip.options.name && !chip.options.nick)
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                radius: 10
                source: me.person.picture
                fallbackIcon: "user-identity"
            }
            Label {
                objectName: "addonName"
                visible: chip.options.name && text !== ""
                text: me.person.name
            }
            Label {
                visible: chip.options.nick && text !== ""
                text: me.person.nick
                color: palette.placeholderText
                font.weight: Font.Normal
            }
        }
    }
    Component {
        id: session
        Glyph { source: "system-shutdown" }
    }
    Component {
        id: menu
        MenuTitles { owner: chip }
    }
    Component {
        id: hours
        Row {
            id: office
            spacing: 6
            readonly property var next: chip.bar.hours ? chip.bar.hours.next(chip.bar.now.getTime()) : null
            readonly property bool empty: !next
            Glyph { source: "qrc:/data/cross.svg" }
            Label {
                objectName: "addonHour"
                text: office.next ? office.next.name + " " + L.clockTime(new Date(office.next.ms), chip.bar.hour12) : ""
            }
        }
    }
    Component {
        id: desktops
        DesktopMarks {
            height: chip.height
            source: chip.bar.desktops
            options: chip.options
        }
    }
    Component {
        id: phone
        Row {
            id: handset
            spacing: 6
            readonly property var device: chip.bar.phones ? A.phoneShown(chip.bar.phones.devices, chip.options) : null
            readonly property int charge: device ? device.battery : -1
            readonly property bool empty: !device
            Glyph { source: A.phoneIcon(handset.device ? handset.device.type : "") }
            UsageRing {
                objectName: "addonPhoneRing"
                visible: handset.charge >= 0
                anchors.verticalCenter: parent.verticalCenter
                percent: handset.charge
                tint: handset.device && handset.device.charging ? "#30d158" : handset.charge <= 20 ? "#ff6b6b" : palette.windowText
            }
            Label {
                objectName: "addonPhone"
                visible: chip.options.percent && handset.charge >= 0
                text: handset.charge + "%"
            }
        }
    }
    Component {
        id: prices
        PriceTicker {
            height: chip.height
            rows: chip.bar.prices ? chip.bar.prices.rows : []
            options: chip.options
            held: chip.bar.asleep || chip.hovered
        }
    }
    Component {
        id: bluetooth
        Row {
            id: radio
            spacing: 6
            readonly property var shown: A.bluetoothShown(chip.bar.bluetooth, chip.options)
            readonly property var of: shown || { icon: "", name: "", battery: -1, more: 0, dim: false }
            readonly property bool empty: !shown
            Glyph {
                objectName: "addonBluetoothIcon"
                source: radio.of.icon
                fallback: "network-bluetooth"
                opacity: radio.of.dim ? 0.55 : 1
            }
            Label {
                objectName: "addonBluetoothName"
                visible: chip.options.name && radio.of.name !== ""
                width: Math.min(implicitWidth, 140)
                elide: Text.ElideRight
                text: radio.of.name
            }
            UsageRing {
                visible: radio.of.battery >= 0
                anchors.verticalCenter: parent.verticalCenter
                percent: Math.max(0, radio.of.battery)
                tint: radio.of.battery <= 15 ? "#ff6b6b" : palette.windowText
            }
            Label {
                objectName: "addonBluetoothBattery"
                visible: chip.options.percent && radio.of.battery >= 0
                text: radio.of.battery + "%"
            }
            Label {
                objectName: "addonBluetoothMore"
                visible: radio.of.more > 0
                text: "+" + radio.of.more
                color: palette.placeholderText
            }
        }
    }
    Component {
        id: network
        Row {
            id: link
            spacing: 6
            readonly property var shown: A.networkShown(chip.bar.network)
            readonly property var of: shown || { icon: "", name: "", vpn: false, dim: false }
            readonly property bool empty: !shown
            Glyph {
                objectName: "addonNetworkIcon"
                source: link.of.icon
                fallback: "network-wireless"
                opacity: link.of.dim ? 0.55 : 1
                // Somebody new is in the network.
                Rectangle {
                    objectName: "addonNetworkNew"
                    visible: A.newDevices(chip.bar.network) > 0
                    anchors.right: parent.right
                    anchors.rightMargin: -3
                    anchors.top: parent.top
                    anchors.topMargin: -2
                    width: 7
                    height: 7
                    radius: 3.5
                    color: chip.bar.accent
                }
            }
            Label {
                objectName: "addonNetworkName"
                visible: chip.options.name && link.of.name !== ""
                width: Math.min(implicitWidth, 140)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: link.of.name
            }
            Glyph {
                objectName: "addonNetworkVpn"
                visible: chip.options.vpn && link.of.vpn
                source: A.networkIcon("vpn")
            }
        }
    }
    Component {
        id: jobs
        Row {
            id: work
            spacing: 6
            readonly property var of: chip.bar.island ? chip.bar.island.jobs : null
            readonly property bool empty: !of || of.count === 0
            Glyph { source: "download-symbolic" }
            Label {
                objectName: "addonJobs"
                text: work.empty ? "" : (work.of.count > 1 ? work.of.count + " · " : "") + work.of.percent + "%"
            }
        }
    }
    Component {
        id: failures
        Row {
            id: broken
            spacing: 6
            readonly property int fresh: chip.bar.logs ? chip.bar.logs.fresh : 0
            readonly property bool empty: fresh === 0
            Glyph { source: "script-error-symbolic"; color: "#ff453a" }
            Label {
                objectName: "addonFailures"
                text: broken.fresh
            }
        }
    }
    Component {
        id: store
        Row {
            id: updates
            spacing: 6
            readonly property var now: chip.bar.store ? chip.bar.store.state : ({})
            // Nothing to say most of the time, so it isn't there.
            readonly property bool empty: !(now.count > 0 || now.active || now.restart)
            Glyph {
                source: updates.now.restart && !updates.now.active ? "system-reboot-symbolic" : "system-software-update-symbolic"
                color: updates.now.restart && !updates.now.active ? "#ff9f0a" : palette.windowText
            }
            Label {
                objectName: "addonStore"
                visible: text !== ""
                text: updates.now.active ? (updates.now.percent >= 0 ? updates.now.percent + "%" : "…") : updates.now.count > 0 ? updates.now.count : ""
            }
        }
    }
    Component {
        id: backup
        Row {
            id: safe
            spacing: 6
            readonly property var now: chip.bar.backup ? chip.bar.backup.state : ({})
            readonly property bool empty: !now.made && !now.kind
            readonly property bool wrong: !!(now.late || now.say) && !now.kind
            Glyph {
                source: "backup-symbolic"
                color: safe.wrong ? "#ff9f0a" : palette.windowText
            }
            Label {
                objectName: "addonBackup"
                text: safe.now.kind ? (safe.now.percent >= 0 ? safe.now.percent + "%" : "…") : safe.now.good > 0 ? L.ago(safe.now.good, chip.bar.now.getTime()) : "Never"
            }
        }
    }
    Component {
        id: firewall
        Row {
            id: wall
            spacing: 6
            readonly property var now: chip.bar.firewall ? chip.bar.firewall.state : ({})
            readonly property bool empty: now.installed === undefined
            readonly property string kind: L.firewallKind(now)
            Timer {
                running: !!wall.now.until
                interval: 250
                repeat: true
                triggeredOnStart: true
                onTriggered: left.seconds = L.secondsTo(wall.now.until, Date.now())
            }
            Glyph {
                objectName: "addonFirewallIcon"
                source: wall.kind === "on" || wall.kind === "trial" ? "security-high-symbolic" : "security-low-symbolic"
                color: wall.kind === "trouble" ? "#ff9f0a" : palette.windowText
            }
            Label {
                id: left
                objectName: "addonFirewall"
                property int seconds: 0
                visible: text !== ""
                text: wall.now.until ? seconds + " s" : wall.kind === "off" ? "Off" : ""
            }
        }
    }
    Component {
        id: games
        Row {
            id: play
            spacing: 6
            readonly property var now: chip.bar.games ? chip.bar.games.state : ({})
            readonly property var game: now.running && now.running[0] || null
            readonly property bool empty: !game && !(now.recent && now.recent.length)
            Glyph { source: "input-gamepad-symbolic" }
            Label {
                objectName: "addonGames"
                visible: text !== ""
                // Again each minute, with the clock of the bar.
                text: play.game && chip.bar.now ? L.playTime(chip.bar.games.clock() - play.game.from) : ""
            }
        }
    }
    Component {
        id: disks
        Row {
            id: space
            spacing: 6
            readonly property var disk: chip.bar.disks ? A.fullestDisk(chip.bar.disks.disks) : null
            readonly property bool empty: !disk
            Glyph { source: "drive-harddisk-symbolic"; color: space.disk && space.disk.level ? A.diskColor(space.disk.level) : palette.windowText }
            Label {
                objectName: "addonDisks"
                text: space.disk ? L.diskSize(space.disk.free) : ""
            }
        }
    }
    Component {
        id: brightness
        Row {
            id: lamp
            spacing: 6
            readonly property var displays: chip.bar.screens ? chip.bar.screens.displays : []
            readonly property bool empty: displays.length === 0
            Glyph { source: "brightness-high-symbolic" }
            Label {
                objectName: "addonBrightness"
                visible: chip.options.percent && text !== ""
                text: A.brightnessText(lamp.displays)
            }
        }
    }
    Component {
        id: nightlight
        Row {
            id: dusk
            spacing: 6
            readonly property var source: chip.bar.night
            readonly property bool empty: !source || !source.available
            Glyph {
                source: "redshift-status-on"
                opacity: dusk.source && dusk.source.tinting ? 1 : 0.55
            }
            Label {
                objectName: "addonNight"
                visible: chip.options.percent
                text: !dusk.source ? "" : dusk.source.on ? dusk.source.warmth + "%" : "Off"
            }
        }
    }
    // One of the panel's tabs: its icon, and a number when there's one to tell.
    Component {
        id: tab
        Row {
            id: sign
            spacing: 6
            readonly property var island: chip.bar.island
            readonly property string info: chip.options.info ? A.tabInfo(chip.addon.id, island) : ""
            readonly property bool empty: !A.tabThere(chip.addon.id, island)
            Glyph { source: A.entry(chip.addon.id).icon || "" }
            Label {
                objectName: "addonInfo"
                visible: text !== ""
                text: sign.info
                color: chip.addon.id === "notifications" ? "#ffb340" : palette.windowText
            }
        }
    }
    Component {
        id: sidebar
        Item {
            id: opener
            readonly property var of: chip.bar.sidebars ? chip.bar.sidebars.sides[chip.side] : null
            readonly property bool empty: !of || !of.on
            implicitWidth: 16
            // A picture dragged over it is for the part that reads them.
            DropArea {
                anchors.fill: parent
                anchors.margins: -8
                enabled: !opener.empty && !opener.of.open && chip.bar.sidebars.takesFiles(chip.side)
                keys: ["text/uri-list"]
                onEntered: opener.of.show(false)
                onDropped: drop => drop.accepted = false
            }
            // The pointer on it is on its way to the sidebar, or back.
            Binding { target: opener.of; property: "pointed"; value: chip.hovered; when: opener.of !== null }
            Glyph {
                source: A.entry(chip.addon.id).icon
                color: opener.of && opener.of.open ? palette.accent : palette.windowText
            }
        }
    }
    component Glyph: Kirigami.Icon {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        implicitWidth: 16
        implicitHeight: 16
        color: palette.windowText
        isMask: true
    }
    Component {
        id: battery
        Row {
            spacing: 6
            readonly property int charge: chip.bar.status ? chip.bar.status.battery : -1
            readonly property bool empty: charge < 0
            UsageRing {
                anchors.verticalCenter: parent.verticalCenter
                percent: parent.charge
                tint: chip.bar.status && chip.bar.status.charging ? "#30d158" : parent.charge <= 20 ? "#ff6b6b" : palette.windowText
            }
            Label {
                visible: chip.options.percent
                text: parent.charge + "%"
            }
        }
    }
    Component {
        id: claude
        Row {
            id: usage
            spacing: 12
            readonly property var marks: A.marks(chip.accounts)
            // Before the first reading, and without the widget, one empty ring holds the place.
            UsageRing {
                visible: chip.accounts.length === 0
                anchors.verticalCenter: parent.verticalCenter
                opacity: 0.6
            }
            Label {
                visible: chip.accounts.length === 0
                text: A.usageMissing(chip.bar.assistants)
                color: palette.placeholderText
            }
            Repeater {
                model: chip.accounts
                delegate: Row {
                    id: account
                    required property var modelData
                    required property int index
                    height: usage.height
                    spacing: 8
                    Repeater {
                        model: A.shownLimits(account.modelData, chip.options.limit)
                        delegate: Row {
                            id: limit
                            required property var modelData
                            height: account.height
                            spacing: 5
                            UsageRing {
                                anchors.verticalCenter: parent.verticalCenter
                                mark: usage.marks[account.index] || ""
                                percent: A.hasPercent(limit.modelData) ? (chip.options.remaining ? 100 - limit.modelData.percent : limit.modelData.percent) : -1
                                tint: A.usageColor(limit.modelData.percent, account.modelData.tint)
                            }
                            Label {
                                text: A.percentText(limit.modelData, chip.options.remaining)
                                opacity: account.modelData.status === "ok" ? 1 : 0.55
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: tray
        TrayIcons {
            host: chip.bar.tray
            options: chip.options
        }
    }
}
