import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "addons.js" as A
import "logic.js" as L
import "market.js" as K
import "sidebar.js" as S

// The Addons page: which ones and where (AddonArranger.qml), the options of the one picked, then how
// the blocks look.
ColumnLayout {
    id: page
    required property var prefs
    property var tray: null
    // The AI usage sources (A.allAccounts) and KdeConnect.
    property var assistants: []
    property var phones: null
    // PriceSource.
    property var prices: null
    // BluetoothWatcher.
    property var bluetooth: null
    // NetworkControl.
    property var network: null
    // ScreenBrightness and NightLight.
    property var screens: null
    property var night: null
    // NvidiaStats and UserSession.
    property var gpu: null
    property var session: null
    readonly property var list: A.parse(prefs.addons.list)
    spacing: Kirigami.Units.largeSpacing

    function save(list) {
        // The block of a sidebar turns it on too, or it would have nothing to open.
        for (const side of S.newBlocks(page.list, list))
            prefs.sidebars[side] = true
        prefs.addons.list = JSON.stringify(list)
    }
    function setOption(id, key, value) { save(A.setOption(list, id, key, value)) }
    function toggled(all, item, on) { return on ? all.concat([item]) : all.filter(x => x !== item) }

    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        opacity: 0.7
        text: "Small blocks beside the island. They make room when it opens, and fold away when there is none. Drag them where you want them; click one for its options."
    }
    AddonArranger {
        id: arranger
        objectName: "arranger"
        Layout.fillWidth: true
        list: page.list
        allJoined: page.prefs.addons.joined
        room: chosen.addon ? panel.implicitHeight : 0
        onChanged: list => page.save(list)
        // The options of the one picked.
        Rectangle {
            id: panel
            anchors.fill: parent
            visible: chosen.addon !== null
            implicitHeight: chosen.implicitHeight + 2 * Kirigami.Units.largeSpacing
            radius: 8
            color: Qt.alpha(Kirigami.Theme.textColor, 0.04)
            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            ColumnLayout {
                id: chosen
                readonly property var addon: page.list.find(a => a.id === arranger.current && a.on) || null
                readonly property string addonId: addon ? addon.id : ""
                x: Kirigami.Units.largeSpacing
                y: x
                width: parent.width - 2 * x
                Kirigami.Heading {
                    objectName: "addonChosen"
                    level: 4
                    text: chosen.addon ? A.name(chosen.addonId) : ""
                }
                QQC.Label {
                    visible: chosen.addon !== null && !A.hasOptions(chosen.addonId) && !joinedBox.visible
                    text: "Nothing to choose here."
                    opacity: 0.7
                }
                Loader {
                    active: chosen.addon !== null
                    sourceComponent: (({ claude: claudeOptions, date: dateOptions, weather: weatherOptions, system: systemOptions, battery: batteryOptions, tray: trayOptions,
                                   gpu: gpuOptions, music: musicOptions, profile: profileOptions, menu: menuOptions, session: sessionOptions, notifications: notificationsOptions,
                                   rosary: rosaryOptions, timer: timerOptions, mixer: mixerOptions, todo: todoOptions, shelf: shelfOptions, updates: updatesOptions,
                                   hours: hoursOptions, desktops: desktopsOptions, phone: phoneOptions, prices: pricesOptions, bluetooth: bluetoothOptions, network: networkOptions,
                                   brightness: brightnessOptions, nightlight: nightOptions, sidebarLeft: sidebarOptions, sidebarRight: sidebarOptions }))[chosen.addonId] || noOptions
                }
                QQC.CheckBox {
                    id: joinedBox
                    objectName: "addonJoined"
                    // Only with one before it, and when not all are in one already.
                    visible: chosen.addon !== null && !page.prefs.addons.joined && A.used(page.list, chosen.addon.side)[0] !== chosen.addon
                    text: "In one block with the one before"
                    checked: chosen.addon !== null && chosen.addon.joined
                    onToggled: page.save(A.change(page.list, chosen.addonId, { joined: checked }))
                }
            }
        }
    }
    Kirigami.Heading {
        Layout.topMargin: Kirigami.Units.largeSpacing
        level: 4
        text: "How they look"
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
            model: [{ key: "same", label: "Same as the island" }, { key: "notch", label: "Notch" }, { key: "pill", label: "Float" }, { key: "rect", label: "Rect" }]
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
        QQC.Label { text: "Height:" }
        RowLayout {
            QQC.Slider {
                objectName: "addonsHeight"
                Layout.preferredWidth: 200
                from: 20
                to: 80
                stepSize: 1
                value: page.prefs.addonHeight
                onMoved: page.prefs.shape.addonHeight = Math.round(value)
            }
            QQC.Label { text: page.prefs.addonHeight + " px" }
        }
        QQC.Label { text: "Open the popups:" }
        QQC.ComboBox {
            objectName: "addonsOpen"
            Layout.preferredWidth: 260
            textRole: "label"
            model: [{ label: "When the pointer rests on an addon" }, { label: "On click" }]
            currentIndex: page.prefs.addons.openOnHover ? 0 : 1
            onActivated: index => page.prefs.addons.openOnHover = index === 0
        }
        QQC.Label { text: "Popup height:" }
        RowLayout {
            QQC.Slider {
                objectName: "addonsPopupHeight"
                Layout.preferredWidth: 200
                from: 100
                to: 200
                stepSize: 10
                value: page.prefs.addons.popupHeight
                onMoved: page.prefs.addons.popupHeight = Math.round(value)
            }
            QQC.Label { text: page.prefs.addons.popupHeight + "%" }
        }
        Item { implicitWidth: 1; implicitHeight: 1 }
        QQC.Label {
            Layout.fillWidth: true
            Layout.maximumWidth: 420
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: "For the popups with lists, text or graphs. The others are as tall as what they show."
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
                readonly property var claude: page.assistants.find(s => s.assistant === "claude") || null
                visible: claude !== null && claude.enabled && !claude.available
                Layout.maximumWidth: 380
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.neutralTextColor
                textFormat: Text.StyledText
                text: "Claude's numbers come from the <a href='https://github.com/jvwaldrich0/plasmoid-usage-for-claude'>Usage for Claude</a> widget, which isn't installed."
                onLinkActivated: link => Qt.openUrlExternally(link)
            }
            Choice {
                addon: "claude"; key: "limit"; label: "Show:"
                model: [{ key: "session", label: "The session" }, { key: "weekly", label: "The week" }, { key: "both", label: "Both" }]
            }
            Option { addon: "claude"; key: "remaining"; text: "What is left instead of what is used" }
            Note { text: "Codex's numbers come from its own files on this computer, and are from the last time it was used." }
            Repeater {
                id: accounts
                readonly property var options: page.list.find(a => a.id === "claude").options
                readonly property var all: A.allAccounts(page.assistants, options)
                model: all.length
                delegate: RowLayout {
                    id: account
                    required property int index
                    readonly property var of: accounts.all[index] || { key: "", name: "", plan: "" }
                    spacing: 0
                    QQC.CheckBox {
                        objectName: "addonPick-" + account.of.key
                        Layout.preferredWidth: 220
                        text: account.of.name + (account.of.plan ? "  ·  " + account.of.plan : "")
                        checked: !accounts.options.hidden.includes(account.of.key)
                        onToggled: page.setOption("claude", "hidden", page.toggled(accounts.options.hidden, account.of.key, !checked))
                    }
                    Tool {
                        objectName: "accountUp-" + account.of.key
                        visible: accounts.count > 1
                        icon.name: "go-up"
                        text: "Further left"
                        enabled: account.index > 0
                        onClicked: page.setOption("claude", "order", A.swapped(accounts.all.map(a => a.key), account.index, -1))
                    }
                    Tool {
                        objectName: "accountDown-" + account.of.key
                        visible: accounts.count > 1
                        icon.name: "go-down"
                        text: "Further right"
                        enabled: account.index < accounts.count - 1
                        onClicked: page.setOption("claude", "order", A.swapped(accounts.all.map(a => a.key), account.index, 1))
                    }
                }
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
            Option { addon: "date"; key: "clock"; text: "With the time" }
            Option { addon: "date"; key: "weather"; text: "With the weather" }
            QQC.Label {
                opacity: 0.7
                text: "The island leaves out what shows here."
            }
        }
    }
    Component {
        id: weatherOptions
        ColumnLayout {
            QQC.Label {
                objectName: "weatherWithDate"
                visible: A.withDate(page.list, "weather")
                opacity: 0.7
                text: "Shows with the date for now."
            }
            Option { addon: "weather"; key: "city"; text: "With the city" }
        }
    }
    Component {
        id: systemOptions
        ColumnLayout {
            Option { addon: "system"; key: "cpu"; text: "Processor use" }
            Option { addon: "system"; key: "clock"; text: "Processor speed" }
            Option { addon: "system"; key: "heat"; text: "Processor temperature" }
            Option { addon: "system"; key: "memory"; text: "Memory use" }
            Option { addon: "system"; key: "disk"; text: "Drive use, the fuller of system and home" }
            Option { addon: "system"; key: "network"; text: "Network speed" }
            Option { addon: "system"; key: "uptime"; text: "Time since it was turned on" }
        }
    }
    Component {
        id: gpuOptions
        ColumnLayout {
            Note {
                visible: page.gpu !== null && !page.gpu.available
                text: "It needs nvidia-smi, which comes with NVIDIA's driver."
            }
            Option { addon: "gpu"; key: "use"; text: "Use" }
            Option { addon: "gpu"; key: "heat"; text: "Temperature" }
            Option { addon: "gpu"; key: "memory"; text: "Memory use" }
            Option { addon: "gpu"; key: "power"; text: "Power" }
            Option { addon: "gpu"; key: "clock"; text: "Speed" }
        }
    }
    Component {
        id: musicOptions
        ColumnLayout {
            Note { text: "The island leaves the music to this block." }
            Option { addon: "music"; key: "cover"; text: "Cover" }
            Option { addon: "music"; key: "artist"; text: "Artist" }
            Option { addon: "music"; key: "lyrics"; text: "The line being sung in place of the title" }
            Note {
                objectName: "musicLyricsOff"
                visible: page.list.find(a => a.id === "music").options.lyrics && !page.prefs.behaviour.lyrics
                text: "Lyrics are switched off in the music settings."
            }
            Option { addon: "music"; key: "buttons"; text: "Buttons" }
            Option { addon: "music"; key: "bars"; text: "Level bars" }
            Measure { addon: "music"; key: "width"; label: "Longest text:"; from: 80; to: 480 }
        }
    }
    Component {
        id: profileOptions
        ColumnLayout {
            id: profileForm
            readonly property var options: page.list.find(a => a.id === "profile").options
            Option { addon: "profile"; key: "photo"; text: "Photo" }
            Option { addon: "profile"; key: "name"; text: "Name" }
            Option { addon: "profile"; key: "nick"; text: "Nickname" }
            Entry { key: "shownName"; label: "Name:"; placeholderText: page.session ? page.session.realName : "" }
            Entry { key: "nickname"; label: "Nickname:"; placeholderText: "None" }
            Entry { key: "note"; label: "About you:"; placeholderText: "Shown in the popup" }
            RowLayout {
                QQC.Label { text: "Photo:" }
                QQC.Label {
                    text: profileForm.options.picture ? L.lastSegment(profileForm.options.picture) : page.session && page.session.picture ? "From your account" : "None"
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 180
                }
                QQC.Button { text: "Choose…"; onClicked: pictureDialog.open() }
                QQC.Button {
                    visible: profileForm.options.picture !== ""
                    text: "Use the account's"
                    onClicked: page.setOption("profile", "picture", "")
                }
            }
            FileDialog {
                id: pictureDialog
                title: "Choose a photo"
                nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.svg)"]
                onAccepted: page.setOption("profile", "picture", selectedFile.toString())
            }
        }
    }
    Component {
        id: menuOptions
        ColumnLayout {
            Note { text: "The menus of the app in front. Apps that were already open may need to be opened again. Those that don't share their menus with Plasma, like Firefox and Spotify, show their name and what their window can do." }
            Option { addon: "menu"; key: "icon"; text: "The app's icon" }
            Option { addon: "menu"; key: "name"; text: "The app's name" }
            Measure { addon: "menu"; key: "width"; label: "Widest:"; from: 160; to: 900 }
        }
    }
    Component {
        id: sessionOptions
        ColumnLayout {
            Picks {
                addon: "session"
                entries: A.ACTIONS.filter(a => !page.session || page.session.actions.includes(a.key)).map(a => ({ key: a.key, label: a.label }))
            }
            Option { addon: "session"; key: "confirm"; text: "Ask before logging out, restarting or shutting down" }
        }
    }
    Component {
        id: notificationsOptions
        ColumnLayout {
            Note {
                visible: !page.prefs.history.save
                text: "It needs Save notifications, on the Alerts page."
            }
            Option { addon: "notifications"; key: "info"; text: "With the number of new ones" }
        }
    }
    Component {
        id: rosaryOptions
        Note {
            visible: !page.prefs.catholic.rosary
            text: "It needs the Rosary tab, on the Catholic prayer page."
        }
    }
    Component {
        id: hoursOptions
        Note { text: "Which Hours, at what time and in which language is on the Catholic prayer page." }
    }
    Component {
        id: desktopsOptions
        Choice {
            addon: "desktops"; key: "style"; label: "Show:"
            model: [{ key: "dots", label: "Dots" }, { key: "numbers", label: "Numbers" }, { key: "names", label: "Names" }]
        }
    }
    Component {
        id: phoneOptions
        ColumnLayout {
            Note {
                objectName: "phoneMissing"
                visible: text !== ""
                text: A.phoneMissing(page.phones, page.list.find(a => a.id === "phone").options)
            }
            Choice {
                visible: page.phones !== null && page.phones.devices.length > 1
                addon: "phone"; key: "device"; label: "Device:"
                model: [{ key: "", label: "Whichever is in reach" }].concat(page.phones ? page.phones.devices.map(d => ({ key: d.id, label: d.name })) : [])
            }
            Option { addon: "phone"; key: "percent"; text: "With the percentage" }
        }
    }
    Component {
        id: pricesOptions
        ColumnLayout {
            id: market
            readonly property var options: page.list.find(a => a.id === "prices").options
            readonly property var items: K.items(options.items)
            readonly property bool full: items.length >= K.MOST
            function set(items) { page.setOption("prices", "items", items) }
            function add() {
                const item = K.item(kindBox.currentValue, symbolField.text)
                wrong.visible = !item
                if (!item)
                    return
                set(K.items(items.concat([item])))
                symbolField.clear()
            }
            Repeater {
                model: market.items.length
                delegate: RowLayout {
                    id: followed
                    required property int index
                    readonly property var item: market.items[index] || { kind: "crypto", symbol: "" }
                    readonly property var read: page.prices ? page.prices.rows.find(r => r.id === K.id(item)) || null : null
                    spacing: 0
                    PriceIcon {
                        Layout.rightMargin: 8
                        implicitWidth: 22
                        implicitHeight: 22
                        kind: followed.item.kind
                        symbol: followed.item.symbol
                        logo: followed.read ? followed.read.logo || "" : ""
                    }
                    ColumnLayout {
                        Layout.preferredWidth: 220
                        Layout.maximumWidth: 220
                        spacing: 0
                        QQC.Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: K.name(followed.item) + "  ·  " + K.KINDS[followed.item.kind].label
                        }
                        QQC.Label {
                            objectName: "priceProblem-" + K.id(followed.item)
                            Layout.fillWidth: true
                            visible: text !== ""
                            wrapMode: Text.WordWrap
                            color: Kirigami.Theme.neutralTextColor
                            text: followed.read ? followed.read.problem : ""
                        }
                    }
                    Tool {
                        objectName: "priceUp-" + K.id(followed.item)
                        icon.name: "go-up"
                        text: "Earlier"
                        enabled: followed.index > 0
                        onClicked: market.set(A.swapped(market.items, followed.index, -1))
                    }
                    Tool {
                        objectName: "priceDown-" + K.id(followed.item)
                        icon.name: "go-down"
                        text: "Later"
                        enabled: followed.index < market.items.length - 1
                        onClicked: market.set(A.swapped(market.items, followed.index, 1))
                    }
                    Tool {
                        objectName: "priceRemove-" + K.id(followed.item)
                        icon.name: "edit-delete-remove"
                        text: "Remove"
                        onClicked: market.set(market.items.filter(i => K.id(i) !== K.id(followed.item)))
                    }
                }
            }
            RowLayout {
                enabled: !market.full
                QQC.ComboBox {
                    id: kindBox
                    objectName: "priceKind"
                    textRole: "label"
                    valueRole: "key"
                    model: Object.keys(K.KINDS).map(k => ({ key: k, label: K.KINDS[k].label }))
                    onActivated: wrong.visible = false
                }
                QQC.TextField {
                    id: symbolField
                    objectName: "priceSymbol"
                    Layout.preferredWidth: 110
                    placeholderText: K.KINDS[kindBox.currentValue || "crypto"].hint
                    onAccepted: market.add()
                    onTextEdited: wrong.visible = false
                }
                QQC.Button {
                    objectName: "priceAdd"
                    text: "Add"
                    enabled: symbolField.text.trim() !== ""
                    onClicked: market.add()
                }
            }
            Note {
                id: wrong
                objectName: "priceWrong"
                visible: false
                text: kindBox.currentValue === "metal" ? "The metals are XAU (gold), XAG (silver), XPT (platinum) and XPD (palladium)." : "That isn't a symbol. It looks like " + K.KINDS[kindBox.currentValue || "crypto"].hint + "."
            }
            Note { visible: market.full; text: "That's as many as it can follow." }
            Repeater {
                model: ["b3", "us"]
                delegate: ColumnLayout {
                    id: service
                    required property string modelData
                    readonly property var kind: K.KINDS[modelData]
                    visible: kindBox.currentValue === modelData || market.items.some(i => i.kind === modelData)
                    Note {
                        textFormat: Text.StyledText
                        text: "These need a free key of your own from <a href='" + service.kind.site + "'>" + service.kind.service + "</a>. It stays on this computer and is sent only there."
                        onLinkActivated: link => Qt.openUrlExternally(link)
                    }
                    RowLayout {
                        QQC.Label { text: service.kind.service + " key:" }
                        QQC.TextField {
                            objectName: "priceKey-" + service.kind.key
                            Layout.preferredWidth: 220
                            echoMode: activeFocus ? TextInput.Normal : TextInput.Password
                            text: page.prefs.prices[service.kind.key]
                            onEditingFinished: page.prefs.prices[service.kind.key] = text.trim()
                        }
                    }
                }
            }
            Choice {
                addon: "prices"; key: "currency"; label: "Currency:"
                model: K.CURRENCIES.map(c => ({ key: c, label: c }))
            }
            Choice {
                addon: "prices"; key: "news"; label: "News in the popup:"
                model: [{ key: "off", label: "Off" }].concat(Object.keys(K.NEWS).map(n => ({ key: n, label: K.NEWS[n].label })))
            }
            Option { addon: "prices"; key: "rotate"; text: "Take turns on the block; otherwise only the first" }
            Option { addon: "prices"; key: "icon"; text: "With the icon" }
            Option { addon: "prices"; key: "name"; text: "With the name" }
            Option { addon: "prices"; key: "change"; text: "With the day's change" }
            Note { text: "Prices can be late: up to 30 minutes for stocks. Kraken gives the crypto prices, gold-api.com the metals and the European Central Bank the exchange rates. The news come from Google News, asked only when you open the popup; those about B3 stocks are in Portuguese and those about US stocks in English." }
        }
    }
    Component {
        id: bluetoothOptions
        ColumnLayout {
            Note {
                objectName: "bluetoothMissing"
                visible: page.bluetooth !== null && !page.bluetooth.available
                text: "This computer has no Bluetooth, or its service isn't running."
            }
            Option { addon: "bluetooth"; key: "always"; text: "Also with nothing connected" }
            Option { addon: "bluetooth"; key: "name"; text: "With the device's name" }
            Option { addon: "bluetooth"; key: "percent"; text: "With the percentage" }
        }
    }
    Component {
        id: networkOptions
        ColumnLayout {
            Note {
                objectName: "networkMissing"
                visible: page.network !== null && !page.network.available
                text: "It needs NetworkManager, which isn't running."
            }
            Option { addon: "network"; key: "name"; text: "With the network's name" }
            Option { addon: "network"; key: "vpn"; text: "With a shield while a VPN is on" }
        }
    }
    Component {
        id: brightnessOptions
        ColumnLayout {
            Note {
                objectName: "screensMissing"
                visible: text !== ""
                text: A.screensMissing(page.screens)
            }
            Option { addon: "brightness"; key: "percent"; text: "With the percentage of each screen" }
        }
    }
    Component {
        id: nightOptions
        ColumnLayout {
            Note {
                visible: page.night !== null && !page.night.available
                text: "KWin can't change this screen's colours."
            }
            Option { addon: "nightlight"; key: "percent"; text: "With how warm it is" }
        }
    }
    Component { id: sidebarOptions; Note { text: "What it opens is chosen on the Sidebars page." } }
    Component { id: timerOptions; Option { addon: "timer"; key: "info"; text: "With the time left" } }
    Component { id: mixerOptions; Option { addon: "mixer"; key: "info"; text: "With the volume" } }
    Component { id: todoOptions; Option { addon: "todo"; key: "info"; text: "With the number left to do" } }
    Component { id: shelfOptions; Option { addon: "shelf"; key: "info"; text: "With the number of files" } }
    Component {
        id: updatesOptions
        ColumnLayout {
            Note { text: "Shows only while there are updates." }
            Option { addon: "updates"; key: "info"; text: "With the number of updates" }
        }
    }
    component Note: QQC.Label {
        Layout.maximumWidth: 380
        wrapMode: Text.WordWrap
        opacity: 0.7
    }
    component Entry: RowLayout {
        id: entry
        property string key
        property string label
        property alias placeholderText: field.placeholderText
        QQC.Label {
            Layout.preferredWidth: 80
            text: entry.label
        }
        QQC.TextField {
            id: field
            objectName: "addonOption-profile-" + entry.key
            Layout.preferredWidth: 220
            text: page.list.find(a => a.id === "profile").options[entry.key]
            onEditingFinished: page.setOption("profile", entry.key, text)
        }
    }
    component Measure: RowLayout {
        id: measure
        property string addon
        property string key
        property string label
        property int from
        property int to
        readonly property int value: page.list.find(a => a.id === addon).options[key]
        QQC.Label { text: measure.label }
        QQC.Slider {
            Layout.preferredWidth: 160
            from: measure.from
            to: measure.to
            stepSize: 1
            value: measure.value
            onMoved: page.setOption(measure.addon, measure.key, Math.round(value))
        }
        QQC.Label { text: measure.value + " px" }
    }
    Component {
        id: batteryOptions
        Option { addon: "battery"; key: "percent"; text: "With the percentage" }
    }
    Component {
        id: trayOptions
        ColumnLayout {
            Measure { addon: "tray"; key: "size"; label: "Icon size:"; from: 14; to: 28 }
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

    component Tool: QQC.ToolButton {
        display: QQC.AbstractButton.IconOnly
        QQC.ToolTip.text: text
        QQC.ToolTip.visible: hovered
    }
}
