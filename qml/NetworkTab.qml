import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "addons.js" as A

// The Network tab, in the panel and in the addon's popup: Wi-Fi, cable, VPN and proxy on the left, each
// with how it's doing, and on the right the one that's chosen.
Item {
    id: tab
    // NetworkControl and ProxySettings.
    property var source
    property var proxy: null
    property color accent: palette.accent
    property string section: "wifi"
    readonly property var prompt: source.prompt
    readonly property bool asking: section === "wifi" && prompt.name !== undefined
    // The proxy's page: off, manual or auto. It's saved once there's something to save.
    property string proxyPage: "off"
    readonly property bool proxyForm: section === "proxy" && proxyPage !== "off"
    readonly property bool wantsKeyboard: asking || proxyForm
    // The network the password was just typed for, until it's in or not: with the pointer elsewhere the
    // panel would close before the answer.
    property string joined: ""
    readonly property bool joining: joined !== "" && source.wifi.some(n => n.name === joined && n.busy)
    function join(password) {
        joined = prompt.name
        source.join(password)
    }
    // Keeps the panel open with the pointer elsewhere.
    readonly property bool typing: asking || joining || (proxyForm && (httpField.changed || socksField.changed || exceptField.changed || scriptField.changed))

    onAskingChanged: if (asking) {
        password.text = ""
        password.shown = false
        // Later: the addon's popup takes the keyboard for itself first.
        Qt.callLater(password.forceActiveFocus)
    }
    Component.onCompleted: {
        readProxy()
        wasOn = source.wifiOn
        if (source.wanted) {
            section = source.wanted
            source.wanted = ""
        } else if (source.way === "wired" && prompt.name === undefined) {
            section = "wired"
        }
        source.scan()
        if (source.neighbours)
            source.neighbours.refresh()
    }
    Component.onDestruction: {
        if (!source)
            return
        source.cancelPrompt()
        source.clearImportError()
    }

    function readProxy() {
        if (!proxy)
            return
        proxyPage = proxy.mode === "auto" ? "auto" : proxy.mode === "manual" ? "manual" : "off"
        httpField.text = proxy.http
        socksField.text = proxy.socks
        exceptField.text = proxy.except
        scriptField.text = proxy.script
    }
    Connections {
        target: tab.proxy
        function onChanged() { tab.readProxy() }
    }
    Connections {
        target: tab.source
        // Wi-Fi switched on: there's nothing in the list until it looks.
        function onChanged() {
            if (tab.source.wifiOn && !tab.wasOn)
                tab.source.scan()
            tab.wasOn = tab.source.wifiOn
        }
    }
    property bool wasOn: false

    component Hint: Text {
        width: parent.width
        wrapMode: Text.WordWrap
        color: palette.placeholderText
        font.pixelSize: 12
        lineHeight: 1.2
    }
    component Title: Text {
        height: 32
        verticalAlignment: Text.AlignVCenter
        color: palette.windowText
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }
    // This computer's address on the network, after the title.
    component Address: Text {
        property var link: null
        anchors.left: parent.right
        anchors.leftMargin: 10
        anchors.baseline: parent.baseline
        text: link ? link.address : ""
        color: palette.placeholderText
        font.pixelSize: 12
        font.features: { "tnum": 1 }
    }
    component Link: Text {
        id: link
        signal clicked()
        color: linkArea.containsMouse ? palette.windowText : palette.placeholderText
        font.pixelSize: 12
        MouseArea {
            id: linkArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            onClicked: link.clicked()
        }
    }
    // The rows go by count: one stays under the pointer while its network changes.
    component Rows: ListView {
        width: parent.width
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
    }
    component Field: Column {
        id: field
        property string label
        property string hint
        property alias text: input.text
        property alias input: input
        property string saved
        readonly property bool changed: input.text.trim() !== saved
        // Wrong enough not to be saved.
        property bool bad: false
        signal accepted()
        width: parent ? parent.width : 0
        spacing: 4
        Text {
            text: field.label
            color: palette.placeholderText
            font.pixelSize: 11
        }
        Entry {
            id: input
            objectName: field.objectName + "Input"
            width: parent.width
            hint: field.hint
            bad: field.bad
            onAccepted: field.accepted()
        }
    }
    component Entry: TextInput {
        id: entry
        property string hint
        property bool bad: false
        height: 32
        leftPadding: 10
        rightPadding: 10
        clip: true
        selectByMouse: true
        color: palette.windowText
        selectionColor: tab.accent
        font.pixelSize: 13
        verticalAlignment: TextInput.AlignVCenter
        Rectangle {
            anchors.fill: parent
            z: -1
            radius: 8
            color: palette.alternateBase
            border.color: entry.bad ? "#ff6b6b" : entry.activeFocus ? tab.accent : palette.dark
        }
        Text {
            visible: entry.text === ""
            x: 10
            height: parent.height
            width: parent.width - 20
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            text: entry.hint
            color: palette.placeholderText
            opacity: 0.7
            font.pixelSize: 13
        }
    }

    Column {
        id: sections
        width: Math.min(230, tab.width * 0.33)
        spacing: 6
        Repeater {
            model: [
                { key: "wifi", name: "Wi-Fi", icon: A.networkIcon("wifi-4") },
                { key: "wired", name: "Ethernet", icon: A.networkIcon("cable") },
                { key: "vpn", name: "VPN", icon: A.networkIcon("vpn") },
                { key: "proxy", name: "Proxy", icon: A.networkIcon("proxy") }
            ].filter(s => s.key !== "proxy" || tab.proxy !== null)
            delegate: Rectangle {
                id: tile
                required property var modelData
                readonly property bool chosen: tab.section === modelData.key
                readonly property bool lit: modelData.key === "wifi" ? A.connected(tab.source.wifi) !== null
                    : modelData.key === "wired" ? A.connected(tab.source.wired) !== null
                    : modelData.key === "vpn" ? A.connected(tab.source.vpns) !== null : tab.proxy.mode !== "off"
                objectName: "networkSection-" + modelData.key
                width: sections.width
                height: 54
                radius: 14
                color: chosen ? palette.button : tileArea.containsMouse ? palette.alternateBase : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.ms(150) } }
                Rectangle {
                    id: tileBadge
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32
                    radius: 16
                    color: tile.lit ? tab.accent : Qt.alpha(palette.windowText, 0.14)
                    Behavior on color { ColorAnimation { duration: Motion.ms(160) } }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: tile.modelData.icon
                        color: tile.lit ? A.textOn(tab.accent) : palette.windowText
                        isMask: true
                    }
                }
                Column {
                    anchors.left: tileBadge.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Text {
                        text: tile.modelData.name
                        color: palette.windowText
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Text {
                        objectName: "networkSummary-" + tile.modelData.key
                        width: parent.width
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: A.networkSummary(tile.modelData.key, tab.source, tab.proxy)
                        color: palette.placeholderText
                        font.pixelSize: 11
                    }
                }
                MouseArea {
                    id: tileArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: tab.section = tile.modelData.key
                }
            }
        }
        // The way to Waldrich Network, that shows who uses the network and who else is in it.
        Rectangle {
            id: more
            objectName: "networkMore"
            readonly property int fresh: A.newDevices(tab.source)
            visible: tab.source.neighbours !== undefined && tab.source.neighbours.installed
            width: sections.width
            height: 40
            radius: 14
            color: moreArea.containsMouse ? palette.alternateBase : "transparent"
            Rectangle {
                id: dot
                visible: more.fresh > 0
                x: 22
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: tab.accent
            }
            Text {
                objectName: "networkMoreText"
                anchors.left: parent.left
                anchors.leftMargin: 52
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: more.fresh > 0 ? more.fresh + (more.fresh === 1 ? " new device…" : " new devices…") : "Traffic and devices…"
                color: more.fresh > 0 || moreArea.containsMouse ? palette.windowText : palette.placeholderText
                font.pixelSize: 12
            }
            MouseArea {
                id: moreArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    tab.source.neighbours.open(more.fresh > 0 ? "devices" : "traffic")
                    if (tab.source.makeWay)
                        tab.source.makeWay()
                }
            }
        }
    }

    Item {
        id: page
        anchors.left: sections.right
        anchors.leftMargin: 24
        anchors.right: parent.right
        height: parent.height

        // Wi-Fi.
        Item {
            anchors.fill: parent
            visible: tab.section === "wifi"
            Title {
                id: wifiTitle
                objectName: "wifiTitle"
                Address { objectName: "wifiAddress"; link: A.connected(tab.source.wifi) }
                text: !tab.source.hasWifi ? "No Wi-Fi adapter" : tab.source.wifiBlocked ? "Wi-Fi is blocked" : !tab.source.wifiOn ? "Wi-Fi is off" : "Wi-Fi networks"
            }
            Pill {
                id: searchPill
                objectName: "wifiScan"
                visible: tab.source.wifiOn && tab.source.hasWifi && !tab.asking
                enabled: !tab.source.scanning
                anchors.right: wifiSwitch.left
                anchors.rightMargin: 12
                height: 32
                iconName: "search"
                text: tab.source.scanning ? "Searching…" : "Search"
                onClicked: tab.source.scan()
            }
            SlideSwitch {
                id: wifiSwitch
                objectName: "wifiPower"
                visible: tab.source.hasWifi && !tab.source.wifiBlocked
                anchors.right: parent.right
                y: 5
                on: tab.source.wifiOn
                accent: tab.accent
                onToggled: tab.source.setWifiOn(!tab.source.wifiOn)
            }
            Hint {
                objectName: "wifiNone"
                y: 44
                visible: tab.source.wifi.length === 0
                text: !tab.source.hasWifi ? "This computer has no Wi-Fi, or its driver isn't loaded." : tab.source.wifiBlocked ? "A switch or a key on the computer keeps it off."
                    : !tab.source.wifiOn ? "Switch it on to see the networks around." : tab.source.scanning ? "Searching…" : "No networks around."
            }
            Rows {
                objectName: "wifiList"
                visible: !tab.asking
                y: 40
                height: parent.height - y
                model: tab.source.wifi.length
                delegate: DeviceRow {
                    required property int index
                    readonly property var net: tab.source.wifi[index] || { name: "", strength: -1, security: "open", known: false, connected: false, busy: false, failed: false }
                    objectName: "wifi-" + net.name
                    device: ({ path: net.name, name: net.name, icon: A.signalIcon(net.strength), connected: net.connected, busy: net.busy, failed: net.failed, battery: -1 })
                    fallbackIcon: "network-wireless"
                    mark: net.security === "open" ? "" : "object-locked-symbolic"
                    width: ListView.view.width
                    accent: tab.accent
                    canForget: net.known
                    detail: A.wifiState(net, hovered)
                    onClicked: tab.source.toggleWifi(net.name)
                    onForgotten: tab.source.forgetWifi(net.name)
                }
            }
            // The password of a new network.
            Rectangle {
                objectName: "wifiPrompt"
                visible: tab.asking
                y: 44
                width: parent.width
                height: asks.height + 32
                radius: 14
                color: palette.base
                Column {
                    id: asks
                    x: 16
                    y: 16
                    width: parent.width - 32
                    spacing: 12
                    Text {
                        objectName: "wifiPromptText"
                        width: parent.width
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: tab.prompt.wrong ? "That password didn't work for " + tab.prompt.name + ". Try again." : "Type the password of " + (tab.prompt.name || "") + "."
                        color: tab.prompt.wrong ? "#ff6b6b" : palette.windowText
                        font.pixelSize: 13
                    }
                    Item {
                        width: parent.width
                        height: 34
                        Entry {
                            id: password
                            objectName: "wifiPassword"
                            property bool shown: false
                            readonly property bool enough: text.length >= (tab.prompt.minimum || 1)
                            width: parent.width
                            height: 34
                            rightPadding: 40
                            hint: "Password"
                            echoMode: shown ? TextInput.Normal : TextInput.Password
                            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase
                            onAccepted: if (enough) tab.join(text)
                            Keys.onEscapePressed: tab.source.cancelPrompt()
                        }
                        Kirigami.Icon {
                            objectName: "wifiPasswordShow"
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            source: password.shown ? "password-show-off" : "password-show-on"
                            color: palette.placeholderText
                            isMask: true
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -8
                                onClicked: password.shown = !password.shown
                            }
                        }
                    }
                    Row {
                        spacing: 8
                        Pill {
                            objectName: "wifiJoin"
                            height: 32
                            primary: true
                            opacity: password.enough ? 1 : 0.45
                            text: "Connect"
                            onClicked: if (password.enough) tab.join(password.text)
                        }
                        Pill {
                            objectName: "wifiCancel"
                            height: 32
                            text: "Cancel"
                            onClicked: tab.source.cancelPrompt()
                        }
                    }
                }
            }
        }

        // Cable.
        Item {
            anchors.fill: parent
            visible: tab.section === "wired"
            Title {
                text: "Network ports"
                Address { link: A.connected(tab.source.wired) }
            }
            Hint {
                objectName: "wiredNone"
                y: 44
                visible: tab.source.wired.length === 0
                text: "This computer has no network port. One on a USB adapter shows up here once it's plugged in."
            }
            Rows {
                y: 40
                height: parent.height - y
                model: tab.source.wired.length
                delegate: DeviceRow {
                    required property int index
                    readonly property var port: tab.source.wired[index] || { path: "", name: "", plugged: false, connected: false, busy: false, failed: false, speed: 0 }
                    objectName: "wired-" + port.name
                    device: ({ path: port.path, name: port.name + (port.connected && port.speed > 0 ? " · " + A.speedText(port.speed) : ""), icon: A.networkIcon(port.plugged ? "cable" : "cable-off"),
                               connected: port.connected, busy: port.busy, failed: port.failed, battery: -1 })
                    fallbackIcon: "network-wired"
                    width: ListView.view.width
                    accent: tab.accent
                    detail: A.portState(port, hovered)
                    onClicked: tab.source.toggleWired(port.path)
                }
            }
        }

        // VPN.
        Item {
            anchors.fill: parent
            visible: tab.section === "vpn"
            Title { text: "Your VPNs" }
            Pill {
                objectName: "vpnAdd"
                anchors.right: parent.right
                height: 32
                iconName: "list-add-symbolic"
                text: "Add from a file"
                onClicked: tab.source.chooseVpn()
            }
            Hint {
                id: vpnError
                objectName: "vpnError"
                y: 44
                visible: text !== ""
                textFormat: Text.PlainText
                color: "#ff6b6b"
                text: tab.source.importError
            }
            Hint {
                objectName: "vpnNone"
                y: vpnError.visible ? vpnError.y + vpnError.height + 8 : 44
                visible: tab.source.vpns.length === 0
                text: "None yet. Add one from the WireGuard (.conf) or OpenVPN (.ovpn) file its provider or your company gave you."
            }
            Rows {
                y: vpnError.visible ? vpnError.y + vpnError.height + 8 : 40
                height: parent.height - y - 28
                model: tab.source.vpns.length
                delegate: DeviceRow {
                    required property int index
                    readonly property var vpn: tab.source.vpns[index] || { path: "", name: "", kind: "", external: false, connected: false, busy: false, failed: false }
                    objectName: "vpn-" + vpn.name
                    device: ({ path: vpn.path, name: vpn.name, icon: A.networkIcon("vpn"), connected: vpn.connected, busy: vpn.busy, failed: vpn.failed, battery: -1 })
                    fallbackIcon: "network-vpn"
                    width: ListView.view.width
                    accent: tab.accent
                    canForget: !vpn.external
                    detail: vpn.external ? "From its own app" : A.linkState(vpn, hovered) || vpn.kind
                    onClicked: tab.source.toggleVpn(vpn.path)
                    onForgotten: tab.source.forgetVpn(vpn.path)
                }
            }
            Link {
                objectName: "vpnSettings"
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                text: "Other kinds of VPN…"
                onClicked: tab.source.openSettings("network")
            }
        }

        // Proxy.
        Item {
            anchors.fill: parent
            visible: tab.section === "proxy" && tab.proxy !== null
            Row {
                spacing: 6
                Repeater {
                    model: [{ key: "off", name: "Off" }, { key: "manual", name: "Manual" }, { key: "auto", name: "Automatic" }]
                    delegate: Pill {
                        required property var modelData
                        objectName: "proxyMode-" + modelData.key
                        height: 32
                        text: modelData.name
                        selected: tab.proxyPage === modelData.key
                        onClicked: {
                            tab.proxyPage = modelData.key
                            // The others need an address first.
                            if (modelData.key === "off" && tab.proxy.mode !== "off")
                                tab.proxy.turnOff()
                        }
                    }
                }
            }
            Pill {
                id: proxySave
                objectName: "proxySave"
                readonly property bool manual: tab.proxyPage === "manual"
                readonly property bool good: !manual || (!httpField.bad && !socksField.bad && (httpField.text.trim() !== "" || socksField.text.trim() !== ""))
                readonly property bool fresh: tab.proxy !== null && (tab.proxy.mode !== tab.proxyPage
                    || (manual ? httpField.changed || socksField.changed || exceptField.changed : scriptField.changed))
                function save() {
                    if (!good || !fresh)
                        return
                    if (manual)
                        tab.proxy.useManual(httpField.text.trim(), socksField.text.trim(), exceptField.text.trim())
                    else
                        tab.proxy.useAutomatic(scriptField.text.trim())
                }
                visible: tab.proxyPage !== "off"
                anchors.right: parent.right
                height: 32
                primary: fresh
                opacity: good ? 1 : 0.45
                text: fresh ? "Use it" : "In use"
                onClicked: save()
            }
            Hint {
                objectName: "proxyHint"
                y: 44
                visible: tab.proxyPage === "off"
                text: tab.proxy !== null && tab.proxy.mode === "system" ? "It comes from the environment, as set in System Settings. Off turns it off."
                    : "Apps reach the internet straight away, with no proxy in between."
            }
            Column {
                y: 44
                width: parent.width
                spacing: 8
                visible: tab.proxyPage !== "off"
                Field {
                    id: httpField
                    objectName: "proxyHttp"
                    visible: proxySave.manual
                    label: "Web (HTTP and HTTPS)"
                    hint: "proxy.example.com:8080"
                    saved: tab.proxy ? tab.proxy.http : ""
                    bad: text.trim() !== "" && tab.proxy !== null && !tab.proxy.valid(text)
                    onAccepted: proxySave.save()
                }
                Field {
                    id: socksField
                    objectName: "proxySocks"
                    visible: proxySave.manual
                    label: "SOCKS"
                    hint: "127.0.0.1:1080"
                    saved: tab.proxy ? tab.proxy.socks : ""
                    bad: text.trim() !== "" && tab.proxy !== null && !tab.proxy.valid(text)
                    onAccepted: proxySave.save()
                }
                Field {
                    id: exceptField
                    objectName: "proxyExcept"
                    visible: proxySave.manual
                    label: "Not for these addresses"
                    hint: "localhost, 192.168.0.0/16"
                    saved: tab.proxy ? tab.proxy.except : ""
                    onAccepted: proxySave.save()
                }
                Field {
                    id: scriptField
                    objectName: "proxyScript"
                    visible: !proxySave.manual
                    label: "Address of the settings script (PAC)"
                    hint: "Empty to take what the network says"
                    saved: tab.proxy ? tab.proxy.script : ""
                    onAccepted: proxySave.save()
                }
            }
            Hint {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                font.pixelSize: 11
                text: "For apps that follow KDE's settings, such as Dolphin and Chrome. Firefox and the terminal have their own."
            }
        }
    }
}
