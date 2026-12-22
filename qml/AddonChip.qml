import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A
import "logic.js" as L
import "weather.js" as W

// One addon's content on its block. empty means it has nothing to show: no battery, no tray icons.
Item {
    id: chip
    required property var addon
    // AddonBar, which holds what the addons read from.
    required property var bar
    readonly property var options: addon.options
    readonly property bool empty: !loader.item || loader.item.empty === true || loader.item.implicitWidth <= 0
    // More to show while pointed at, below the block.
    readonly property bool hasDetail: addon.id === "claude" && !empty && accounts.length > 0
    readonly property var accounts: addon.id === "claude" && bar.claude ? A.claudeAccounts(bar.claude.accounts, options) : []

    objectName: "addon-" + addon.id
    visible: !empty
    implicitWidth: empty ? 0 : loader.item.implicitWidth

    // A click opens the panel, except on the tray, whose icons take their own.
    MouseArea {
        anchors.fill: parent
        anchors.margins: -5
        enabled: chip.addon.id !== "tray"
        onClicked: {
            if (chip.addon.id === "claude")
                chip.bar.claude.refresh(true)
            else
                chip.bar.tabRequested(chip.addon.id === "system" || chip.addon.id === "battery" ? "system" : "home")
        }
    }
    Loader {
        id: loader
        height: parent.height
        sourceComponent: ({ claude: claude, date: date, weather: weather, system: system, battery: battery, tray: tray })[chip.addon.id]
    }

    component Label: Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: palette.windowText
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }

    Component {
        id: date
        Label {
            anchors.verticalCenter: undefined
            verticalAlignment: Text.AlignVCenter
            readonly property date now: chip.bar.now
            text: Qt.formatDate(now, chip.options.format === "long" ? "dddd, d MMMM" : chip.options.format === "numeric" ? Qt.locale().dateFormat(Locale.ShortFormat) : "ddd d MMM")
                + (chip.options.time ? "  " + L.clockTime(now, chip.bar.hour12) : "")
        }
    }
    Component {
        id: weather
        Row {
            spacing: 6
            readonly property var source: chip.bar.weather
            readonly property bool empty: !source || isNaN(source.temperature)
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: W.describe(parent.source ? parent.source.code : -1).icon
                color: palette.windowText
                isMask: true
            }
            Label { text: parent.empty ? "" : parent.source.temperature + "°" }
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
            readonly property bool empty: !chip.options.cpu && !chip.options.memory && !chip.options.heat
            function read() {
                if (chip.options.cpu && chip.bar.stats)
                    cpu = chip.bar.stats.cpuSinceLast()
                if (chip.options.memory && chip.bar.status)
                    memory = chip.bar.status.memoryUsedPercent()
                if (chip.options.heat && chip.bar.status)
                    heat = chip.bar.status.cpuTemperature()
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
                    { on: chip.options.cpu, name: "CPU", value: numbers.cpu, unit: "%", warn: 90 },
                    { on: chip.options.memory, name: "RAM", value: numbers.memory, unit: "%", warn: 90 },
                    { on: chip.options.heat, name: "", value: numbers.heat, unit: "°", warn: 90 }
                ]
                delegate: Row {
                    id: number
                    required property var modelData
                    visible: modelData.on
                    height: numbers.height
                    spacing: 4
                    Label {
                        visible: text !== ""
                        text: number.modelData.name
                        color: palette.placeholderText
                        font.pixelSize: 10
                    }
                    Label {
                        // Room for two digits, so the block doesn't twitch with every reading.
                        width: Math.max(implicitWidth, 24)
                        text: number.modelData.value < 0 ? "–" : number.modelData.value + number.modelData.unit
                        color: number.modelData.value >= number.modelData.warn ? "#ff6b6b" : palette.windowText
                    }
                }
            }
        }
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
                text: chip.bar.claude && chip.bar.claude.available ? "Claude" : "No Claude widget"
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
                        model: A.claudeLimits(account.modelData, chip.options.limit)
                        delegate: Row {
                            id: limit
                            required property var modelData
                            height: account.height
                            spacing: 5
                            UsageRing {
                                anchors.verticalCenter: parent.verticalCenter
                                mark: usage.marks[account.index] || ""
                                percent: A.hasPercent(limit.modelData) ? (chip.options.remaining ? 100 - limit.modelData.percent : limit.modelData.percent) : -1
                                tint: A.usageColor(limit.modelData.percent, "#d97757")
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
