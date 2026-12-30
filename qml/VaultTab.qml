import QtQuick
import org.kde.kirigami as Kirigami

// The Passwords tab: finds an entry of Waldrich KeePass and has the app copy its password, name or code.
// source is a VaultLink; only names come through it, never a password.
Item {
    id: tab

    property var source: null
    readonly property bool typing: search.activeFocus && search.text !== ""
    readonly property bool ready: source !== null && source.open && source.allowed
    readonly property color line: Qt.alpha(palette.windowText, 0.08)
    property int selected: 0
    // What the bar below says about the last copy: "", or the words after it was copied, cleared or refused.
    property string said: ""
    // Copied with the keyboard: the panel closes, and the window it was over has the keys to paste.
    property bool leaving: false
    // Enter before the answer came: it is for the entries of what was typed, not the ones still on show.
    property bool waiting: false
    signal closeRequested()

    implicitHeight: 334
    function focusSearch() { search.forceActiveFocus() }
    onActiveFocusChanged: if (activeFocus && !search.activeFocus && ready) focusSearch()
    // What was typed doesn't stay for the next time, nor for who comes after a lock.
    onReadyChanged: {
        search.text = ""
        said = ""
        if (ready)
            focusSearch()
    }
    Component.onDestruction: if (source) source.query = ""

    function names(what) { return ({ password: "Password", username: "Username", code: "Code" })[what] }
    function copy(entry, what, leave) {
        if (!entry)
            return
        if (what === "password" && !entry.password) {
            said = entry.title + " has no password"
            return
        }
        leaving = leave === true
        source.copy(entry.id, what)
    }
    function enter() {
        waiting = source.looking
        if (!waiting)
            copy(source.entries[selected], "password", true)
    }
    Connections {
        target: tab.source
        function onLookingChanged() { if (tab.waiting && !tab.source.looking) tab.enter() }
        function onEntriesChanged() { tab.selected = 0 }
        function onCopied(what, ok) {
            tab.said = ok ? tab.names(what) + " copied" : "Waldrich KeePass didn't copy it"
            if (ok && tab.leaving)
                tab.closeRequested()
            tab.leaving = false
        }
        function onCleared() { tab.said = "Clipboard cleared" }
    }

    component Words: Text {
        color: palette.placeholderText
        font.pixelSize: 12
        font.features: { "tnum": 1 }
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    // Not running, locked, or not letting the island in: what to do about it.
    Column {
        visible: !tab.ready
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 380)
        spacing: 12
        readonly property bool closed: tab.source === null || !tab.source.running
        readonly property bool locked: !closed && !tab.source.open
        Kirigami.Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 32
            height: 32
            source: "object-locked-symbolic"
            color: palette.placeholderText
            isMask: true
        }
        Words {
            objectName: "vaultWhy"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.pixelSize: 13
            text: parent.closed ? "Waldrich KeePass isn't open."
                : parent.locked ? "The vault is locked."
                : "Waldrich KeePass doesn't let the island look for entries yet. It is a choice in its preferences."
        }
        Pill {
            objectName: "vaultOpen"
            anchors.horizontalCenter: parent.horizontalCenter
            height: 32
            primary: true
            text: parent.closed ? "Open Waldrich KeePass" : parent.locked ? "Unlock" : "Open preferences"
            onClicked: {
                tab.source.show(parent.closed || parent.locked ? "" : "island")
                tab.closeRequested()
            }
        }
    }

    Rectangle {
        id: box
        visible: tab.ready
        width: parent.width - 40
        height: 32
        radius: 16
        color: palette.base
        border.color: search.activeFocus ? palette.accent : tab.line
        Kirigami.Icon {
            id: findIcon
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            source: "edit-find-symbolic"
            color: palette.placeholderText
            isMask: true
        }
        TextInput {
            id: search
            objectName: "vaultSearch"
            anchors { left: findIcon.right; leftMargin: 8; right: parent.right; rightMargin: 12 }
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            color: palette.windowText
            selectionColor: palette.accent
            font.pixelSize: 13
            clip: true
            selectByMouse: true
            Accessible.name: "Search the vault"
            onTextChanged: if (tab.source) tab.source.query = text.trim()
            Keys.onUpPressed: tab.selected = Math.max(0, tab.selected - 1)
            Keys.onDownPressed: tab.selected = Math.min(list.count - 1, tab.selected + 1)
            onAccepted: tab.enter()
            Words {
                visible: search.text === "" && search.preeditText === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Search " + (tab.ready ? tab.source.name : "")
                width: parent.width
                font.pixelSize: 13
            }
        }
    }
    ControlButton {
        objectName: "vaultLock"
        visible: tab.ready
        anchors { right: parent.right; verticalCenter: box.verticalCenter }
        iconName: "object-locked-symbolic"
        iconSize: 18
        Accessible.role: Accessible.Button
        Accessible.name: "Lock the vault"
        onClicked: tab.source.lock()
    }

    ListView {
        id: list
        objectName: "vaultList"
        visible: tab.ready
        y: 42
        width: parent.width
        height: status.y - 8 - y
        spacing: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: tab.ready ? tab.source.entries : []
        currentIndex: tab.selected
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: index === tab.selected
            objectName: "vaultRow" + index
            width: ListView.view.width
            height: 46
            radius: 13
            color: hover.hovered ? palette.alternateBase : palette.base
            // The one Enter copies. The pointer doesn't choose it: rows come and go below it while typing.
            border.color: current ? palette.accent : tab.line
            HoverHandler { id: hover }
            MouseArea {
                anchors.fill: parent
                cursorShape: row.modelData.password ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: tab.copy(row.modelData, "password")
            }
            Column {
                anchors { left: parent.left; leftMargin: 14; right: buttons.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 2
                Words {
                    objectName: "vaultTitle" + row.index
                    width: parent.width
                    text: row.modelData.title
                    color: palette.windowText
                    font.pixelSize: 13
                }
                Words {
                    visible: text !== ""
                    width: parent.width
                    text: [row.modelData.username, row.modelData.place].filter(t => t).join("  ·  ")
                    font.pixelSize: 11
                }
            }
            Row {
                id: buttons
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 2
                Repeater {
                    model: [["code", "chronometer-symbolic", row.modelData.code], ["username", "username-copy-symbolic", row.modelData.username !== ""], ["password", "password-copy-symbolic", row.modelData.password]].filter(b => b[2])
                    ControlButton {
                        required property var modelData
                        objectName: "vaultCopy-" + modelData[0] + row.index
                        iconName: modelData[1]
                        iconSize: 18
                        Accessible.role: Accessible.Button
                        Accessible.name: "Copy the " + modelData[0] + " of " + row.modelData.title
                        onClicked: tab.copy(row.modelData, modelData[0])
                    }
                }
            }
        }
    }
    Words {
        objectName: "vaultEmpty"
        visible: tab.ready && list.count === 0
        anchors.centerIn: list
        width: list.width - 40
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: search.text.trim() === "" ? "Type a name, an address or a group. The last ones you copied show up here." : "Nothing found."
    }

    Words {
        id: status
        objectName: "vaultStatus"
        visible: tab.ready
        anchors.bottom: parent.bottom
        x: 4
        width: parent.width - 8
        height: 20
        text: tab.source && tab.source.left > 0 ? (tab.said || "Copied") + ". The clipboard is cleared in " + tab.source.left + " s"
            : tab.said !== "" ? tab.said : "Enter copies the password"
    }
}
