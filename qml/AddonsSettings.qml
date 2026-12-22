import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "addons.js" as A

// The Addons page: how the blocks beside the island look, then each side's addons in order.
ColumnLayout {
    id: page
    required property var prefs
    property var tray: null
    property var claude: null
    readonly property var list: A.parse(prefs.addons.list)
    spacing: Kirigami.Units.largeSpacing

    function save(list) { prefs.addons.list = JSON.stringify(list) }
    function setOption(id, key, value) { save(A.setOption(list, id, key, value)) }
    function toggled(all, item, on) { return on ? all.concat([item]) : all.filter(x => x !== item) }

    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        opacity: 0.7
        text: "Small blocks beside the island. They make room when it opens, and fold away when there is none."
    }
    GridLayout {
        columns: 2
        columnSpacing: Kirigami.Units.largeSpacing
        QQC.Label { text: "Place:" }
        QQC.ComboBox {
            objectName: "addonsPlace"
            Layout.preferredWidth: 260
            textRole: "label"
            valueRole: "key"
            model: [{ key: "island", label: "Next to the island" }, { key: "edges", label: "In the screen's corners" }]
            currentIndex: Math.max(0, model.findIndex(m => m.key === page.prefs.addons.place))
            onActivated: page.prefs.addons.place = currentValue
        }
        QQC.Label { text: "Style:" }
        QQC.ComboBox {
            objectName: "addonsLook"
            Layout.preferredWidth: 260
            textRole: "label"
            valueRole: "key"
            model: [{ key: "same", label: "Same as the island" }, { key: "notch", label: "Notch" }, { key: "pill", label: "Pill" }]
            currentIndex: Math.max(0, model.findIndex(m => m.key === page.prefs.addons.look))
            onActivated: page.prefs.addons.look = currentValue
        }
        QQC.Label { text: "Distance:" }
        RowLayout {
            QQC.Slider {
                objectName: "addonsGap"
                Layout.preferredWidth: 200
                from: 0
                to: 60
                stepSize: 1
                value: page.prefs.addons.gap
                onMoved: page.prefs.addons.gap = Math.round(value)
            }
            QQC.Label { text: page.prefs.addons.gap + " px" }
        }
        Item { implicitWidth: 1; implicitHeight: 1 }
        QQC.CheckBox {
            objectName: "addonsJoined"
            text: "Join the ones on the same side in one block"
            checked: page.prefs.addons.joined
            onToggled: page.prefs.addons.joined = checked
        }
    }

    component Option: QQC.CheckBox {
        property string addon
        property string key
        checked: page.list.find(a => a.id === addon).options[key] === true
        onToggled: page.setOption(addon, key, checked)
    }
    component Choice: RowLayout {
        id: choice
        property string addon
        property string key
        property string label
        property var model: []
        QQC.Label { text: choice.label }
        QQC.ComboBox {
            objectName: "addonOption-" + choice.addon + "-" + choice.key
            textRole: "label"
            valueRole: "key"
            model: choice.model
            currentIndex: Math.max(0, choice.model.findIndex(m => m.key === page.list.find(a => a.id === choice.addon).options[choice.key]))
            onActivated: page.setOption(choice.addon, choice.key, currentValue)
        }
    }
    // A check box per tray icon or account; unticked ones go in the addon's hidden list.
    component Picks: ColumnLayout {
        id: picks
        property string addon
        property var entries: []
        readonly property var hidden: page.list.find(a => a.id === addon).options.hidden
        Repeater {
            model: picks.entries
            delegate: QQC.CheckBox {
                required property var modelData
                objectName: "addonPick-" + modelData.key
                text: modelData.label
                checked: !picks.hidden.includes(modelData.key)
                onToggled: page.setOption(picks.addon, "hidden", page.toggled(picks.hidden, modelData.key, !checked))
            }
        }
    }

    Component {
        id: noOptions
        Item {}
    }
    Component {
        id: claudeOptions
        ColumnLayout {
            QQC.Label {
                objectName: "claudeMissing"
                visible: page.claude !== null && page.claude.enabled && !page.claude.available
                Layout.maximumWidth: 380
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.neutralTextColor
                textFormat: Text.StyledText
                text: "It reads from the <a href='https://github.com/jvwaldrich0/plasmoid-usage-for-claude'>Usage for Claude</a> widget, which isn't installed."
                onLinkActivated: link => Qt.openUrlExternally(link)
            }
            Choice {
                addon: "claude"; key: "limit"; label: "Show:"
                model: [{ key: "session", label: "The session" }, { key: "weekly", label: "The week" }, { key: "both", label: "Both" }]
            }
            Option { addon: "claude"; key: "remaining"; text: "What is left instead of what is used" }
            Picks {
                addon: "claude"
                entries: page.claude ? page.claude.accounts.map(a => ({ key: a.id, label: a.name + (a.plan ? "  ·  " + a.plan : "") })) : []
            }
        }
    }
    Component {
        id: dateOptions
        ColumnLayout {
            Choice {
                addon: "date"; key: "format"; label: "Format:"
                model: ["short", "long", "numeric"].map(k => ({ key: k, label: Qt.formatDate(new Date(), k === "long" ? "dddd, d MMMM" : k === "numeric" ? Qt.locale().dateFormat(Locale.ShortFormat) : "ddd d MMM") }))
            }
            Option { addon: "date"; key: "time"; text: "With the time" }
        }
    }
    Component {
        id: weatherOptions
        Option { addon: "weather"; key: "city"; text: "With the city" }
    }
    Component {
        id: systemOptions
        ColumnLayout {
            Option { addon: "system"; key: "cpu"; text: "Processor use" }
            Option { addon: "system"; key: "memory"; text: "Memory use" }
            Option { addon: "system"; key: "heat"; text: "Processor temperature" }
        }
    }
    Component {
        id: batteryOptions
        Option { addon: "battery"; key: "percent"; text: "With the percentage" }
    }
    Component {
        id: trayOptions
        ColumnLayout {
            RowLayout {
                QQC.Label { text: "Icon size:" }
                QQC.Slider {
                    Layout.preferredWidth: 160
                    from: 14
                    to: 28
                    stepSize: 1
                    value: page.list.find(a => a.id === "tray").options.size
                    onMoved: page.setOption("tray", "size", Math.round(value))
                }
                QQC.Label { text: page.list.find(a => a.id === "tray").options.size + " px" }
            }
            Option { addon: "tray"; key: "passive"; text: "Also the ones that say they're idle" }
            Picks {
                addon: "tray"
                entries: {
                    const out = []
                    for (const i of page.tray ? page.tray.items : [])
                        if (!out.some(o => o.key === A.trayId(i)))
                            out.push({ key: A.trayId(i), label: A.trayName(i) })
                    return out
                }
            }
        }
    }

    Repeater {
        model: ["left", "right"]
        delegate: ColumnLayout {
            id: side
            required property string modelData
            readonly property var ids: A.onSide(page.list, modelData).map(a => a.id)
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Heading {
                Layout.topMargin: Kirigami.Units.largeSpacing
                level: 4
                text: side.modelData === "left" ? "Left of the island" : "Right of the island"
            }
            QQC.Label {
                visible: side.ids.length === 0
                text: "None"
                opacity: 0.7
            }
            Repeater {
                // By count: replacing a row while its own switch is being clicked would drop the click.
                model: side.ids.length
                delegate: ColumnLayout {
                    id: row
                    required property int index
                    readonly property string addonId: side.ids[index] || "date"
                    readonly property var addon: page.list.find(a => a.id === addonId)
                    Layout.fillWidth: true
                    spacing: 0
                    RowLayout {
                        QQC.Switch {
                            objectName: "addonOn-" + row.addonId
                            Layout.preferredWidth: 240
                            text: A.name(row.addonId)
                            checked: row.addon.on
                            onToggled: page.save(A.change(page.list, row.addonId, { on: checked }))
                        }
                        Tool {
                            objectName: "addonUp-" + row.addonId
                            icon.name: "go-up"
                            text: "Further left"
                            enabled: row.index > 0
                            onClicked: page.save(A.move(page.list, row.addonId, -1))
                        }
                        Tool {
                            objectName: "addonDown-" + row.addonId
                            icon.name: "go-down"
                            text: "Further right"
                            enabled: row.index < side.ids.length - 1
                            onClicked: page.save(A.move(page.list, row.addonId, 1))
                        }
                        Tool {
                            objectName: "addonSide-" + row.addonId
                            icon.name: side.modelData === "left" ? "go-next" : "go-previous"
                            text: side.modelData === "left" ? "Move to the right side" : "Move to the left side"
                            onClicked: page.save(A.change(page.list, row.addonId, { side: side.modelData === "left" ? "right" : "left" }))
                        }
                    }
                    Loader {
                        Layout.leftMargin: Kirigami.Units.gridUnit * 2
                        active: row.addon.on
                        visible: active
                        sourceComponent: ({ claude: claudeOptions, date: dateOptions, weather: weatherOptions, system: systemOptions, battery: batteryOptions, tray: trayOptions })[row.addonId] || noOptions
                    }
                }
            }
        }
    }

    component Tool: QQC.ToolButton {
        display: QQC.AbstractButton.IconOnly
        QQC.ToolTip.text: text
        QQC.ToolTip.visible: hovered
    }
}
