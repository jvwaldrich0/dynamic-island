import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "addons.js" as A
import "logic.js" as L
import "sidebar.js" as S

// The Sidebars page: each side with its switch and, when it's on, its parts and how it opens.
ColumnLayout {
    id: page
    required property var prefs
    // PanelShortcut.
    property var shortcuts: null
    // SidebarHubs, while a side is on.
    property var hubs: null
    readonly property var addons: A.parse(prefs.addons.list)
    spacing: Kirigami.Units.largeSpacing

    function turn(side, on) {
        prefs.sidebars[side] = on
        // With its block beside the island, which is how it opens until something else is chosen.
        showBlock(side, on)
    }
    function showBlock(side, on) { prefs.addons.list = JSON.stringify(S.withBlock(addons, side, on)) }

    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        opacity: 0.7
        text: "A panel that comes out at the side of the screen, with the parts you choose, in the order you want. It closes by itself when the pointer leaves it, unless you pin it."
    }
    SideCard { side: "right"; title: "Right sidebar" }
    SideCard { side: "left"; title: "Left sidebar" }
    RowLayout {
        visible: page.prefs.sidebars.left || page.prefs.sidebars.right
        QQC.Label { text: "Width:" }
        QQC.Slider {
            objectName: "sidebarWidth"
            Layout.preferredWidth: 200
            from: 340
            to: 560
            stepSize: 10
            value: page.prefs.sidebars.width
            onMoved: page.prefs.sidebars.width = Math.round(value)
        }
        QQC.Label { text: page.prefs.sidebars.width + " px" }
    }

    component Tallest: RowLayout {
        id: tallest
        property var of
        property string part
        readonly property int value: of.options(part).height
        QQC.Label { text: "Tallest:" }
        QQC.Slider {
            objectName: "partHeight-" + tallest.part
            Layout.preferredWidth: 180
            from: 200
            to: 700
            stepSize: 20
            value: tallest.value
            onMoved: tallest.of.setOption(tallest.part, "height", Math.round(value))
        }
        QQC.Label { text: tallest.value + " px, then it scrolls" }
    }
    component SideCard: Rectangle {
        id: card
        required property string side
        required property string title
        readonly property bool on: page.prefs.sidebars[side]
        readonly property var list: S.parse(page.prefs.sidebars[side + "Parts"], side)
        function save(list) { page.prefs.sidebars[side + "Parts"] = JSON.stringify(list) }
        function options(id) { return list.find(p => p.id === id).options }
        function setOption(id, key, value) { save(A.setOption(list, id, key, value)) }
        Layout.fillWidth: true
        implicitHeight: inside.implicitHeight + 2 * inside.x
        radius: 8
        color: Qt.alpha(Kirigami.Theme.textColor, 0.04)
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
        ColumnLayout {
            id: inside
            x: Kirigami.Units.largeSpacing
            y: x
            width: parent.width - 2 * x
            spacing: Kirigami.Units.largeSpacing
            QQC.Switch {
                objectName: "sidebarOn-" + card.side
                text: card.title
                font.weight: Font.DemiBold
                checked: card.on
                onToggled: page.turn(card.side, checked)
            }
            // Not there for a side that's off.
            Loader {
                active: card.on
                visible: active
                Layout.fillWidth: true
                sourceComponent: chosen
            }
        }
        Component {
            id: chosen
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                QQC.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    opacity: 0.7
                    text: "Drag the parts into the order you want, and switch off the ones you don't."
                }
                PartsArranger {
                    objectName: "parts-" + card.side
                    Layout.fillWidth: true
                    list: card.list
                    optionsFor: id => ({ quick: quickOptions, notifications: notificationsOptions, calendar: calendarOptions, todo: todoOptions, assistant: assistantOptions, translate: providerOptions, image: imageOptions })[id] || null
                    onChanged: list => card.save(list)
                }
                QQC.Label {
                    text: "Open it with"
                    font.weight: Font.DemiBold
                }
                QQC.CheckBox {
                    objectName: "sidebarBlock-" + card.side
                    text: "A block beside the island"
                    checked: A.isOn(page.addons, S.ADDONS[card.side])
                    onToggled: page.showBlock(card.side, checked)
                }
                QQC.CheckBox {
                    objectName: "sidebarEdge-" + card.side
                    text: "Pushing the pointer against the " + card.side + " edge of the screen"
                    checked: page.prefs.sidebars[card.side + "Edge"]
                    onToggled: page.prefs.sidebars[card.side + "Edge"] = checked
                }
                QQC.Label {
                    visible: page.prefs.sidebars[card.side + "Edge"]
                    Layout.fillWidth: true
                    Layout.leftMargin: 28
                    wrapMode: Text.WordWrap
                    opacity: 0.7
                    text: "Not where a dock, a panel or another screen is on that side."
                }
                RowLayout {
                    QQC.Label {
                        objectName: "sidebarKeys-" + card.side
                        text: "Shortcut: " + (page.shortcuts && page.shortcuts.sideKeys && page.shortcuts.sideKeys[card.side] || "none")
                    }
                    QQC.Button {
                        text: "Choose…"
                        icon.name: "preferences-desktop-keyboard-shortcut"
                        enabled: page.shortcuts !== null
                        onClicked: page.shortcuts.openSettings()
                        QQC.ToolTip.text: "Opens System Settings → Shortcuts; it's listed under Island"
                        QQC.ToolTip.visible: hovered
                    }
                }
            }
        }
        Component {
            id: quickOptions
            Flow {
                spacing: Kirigami.Units.largeSpacing
                Repeater {
                    model: L.QUICK_BUTTONS
                    delegate: QQC.CheckBox {
                        required property var modelData
                        readonly property var hidden: card.options("quick").hidden
                        objectName: "partButton-" + modelData.key
                        text: modelData.label
                        checked: !hidden.includes(modelData.key)
                        onToggled: card.setOption("quick", "hidden", hidden.filter(k => k !== modelData.key).concat(checked ? [] : [modelData.key]))
                    }
                }
            }
        }
        Component {
            id: notificationsOptions
            ColumnLayout {
                QQC.Label {
                    visible: !page.prefs.history.save
                    text: "It needs Save notifications, on the Alerts page."
                    opacity: 0.7
                }
                Tallest { of: card; part: "notifications" }
            }
        }
        Component {
            id: assistantOptions
            ColumnLayout {
                AssistantSettings {
                    Layout.fillWidth: true
                    hub: page.hubs ? page.hubs.setup : null
                }
                Tallest { of: card; part: "assistant" }
            }
        }
        // The same choice as the assistant's.
        Component {
            id: providerOptions
            AssistantSettings { hub: page.hubs ? page.hubs.setup : null }
        }
        Component {
            id: imageOptions
            ImageTextSettings {
                hub: page.hubs ? page.hubs.all.image || null : null
                chosen: card.options("image").languages
                onPicked: codes => card.setOption("image", "languages", codes)
            }
        }
        Component { id: todoOptions; Tallest { of: card; part: "todo" } }
        Component {
            id: calendarOptions
            QQC.CheckBox {
                objectName: "partNext"
                text: "With what's next"
                checked: card.options("calendar").next
                onToggled: card.setOption("calendar", "next", checked)
            }
        }
    }
}
