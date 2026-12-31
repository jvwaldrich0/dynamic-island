import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "shortcuts.js" as K

// Every shortcut of the desktop, to look up and to change. The search box keeps the keyboard: the arrows
// pick a shortcut, Enter changes its keys, and Tab goes through each of its keys and what else there is.
Window {
    id: win
    // ShortcutList.
    required property var list
    signal settingsRequested()

    title: "Shortcuts"
    width: 860
    height: 680
    minimumWidth: 520
    minimumHeight: 360
    color: Kirigami.Theme.backgroundColor
    transientParent: null

    readonly property var found: list.state === "loading" ? [] : K.find(list.rows.concat(K.FIXED), search.text)
    property int at: -1
    // Which of K.stops(), -1 for the row itself.
    property int stop: -1
    readonly property var picked: found[at] && found[at].row || null
    readonly property var stops: K.stops(picked)
    readonly property bool asking: list.question.id !== undefined
    property string lastId: ""
    onFoundChanged: {
        // The same one while the list only changes under it.
        const kept = found.findIndex(r => r.row && r.row.id === lastId)
        at = kept >= 0 ? kept : K.first(found)
        stop = Math.min(stop, stops.length - 1)
        Qt.callLater(show, at)
    }
    onPickedChanged: if (picked) lastId = picked.id
    function show(row) {
        // With the first of a group its heading comes along.
        view.positionViewAtIndex(row > 0 && found[row - 1] && found[row - 1].header !== undefined ? row - 1 : row, ListView.Contain)
        view.positionViewAtIndex(row, ListView.Contain)
    }
    function pick(row, on = -1) {
        at = row
        stop = on
        show(row)
    }
    function use() {
        if (!picked || picked.fixed)
            return
        const it = stop < 0 ? { what: "keys", index: picked.keys.length ? 0 : -1 } : stops[stop]
        if (it.what === "reset")
            list.reset(picked.id)
        else
            list.record(picked.id, it.index, win)
    }
    Component.onCompleted: {
        list.load()
        search.forceActiveFocus()
    }
    onAskingChanged: asking ? keep.forceActiveFocus(Qt.TabFocusReason) : search.forceActiveFocus()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            QQC.TextField {
                id: search
                objectName: "shortcutSearch"
                Layout.fillWidth: true
                enabled: !win.asking
                placeholderText: "Search by what it does, app or keys, like meta+e"
                onTextEdited: {
                    win.lastId = ""
                    win.stop = -1
                    win.at = K.first(win.found)
                }
                Keys.onPressed: event => {
                    event.accepted = true
                    if (event.key === Qt.Key_Escape)
                        win.close()
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        win.use()
                    else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up)
                        win.pick(K.next(win.found, win.at, event.key === Qt.Key_Down ? 1 : -1))
                    else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)
                        win.pick(K.next(win.found, win.at, event.key === Qt.Key_PageDown ? 1 : -1, 10))
                    else if (event.key === Qt.Key_Tab)
                        win.stop = win.stop + 1 < win.stops.length ? win.stop + 1 : -1
                    else if (event.key === Qt.Key_Backtab)
                        win.stop = win.stop < 0 ? win.stops.length - 1 : win.stop - 1
                    else if (event.key === Qt.Key_Delete && win.stop >= 0 && win.stops[win.stop].what === "keys") {
                        const index = win.stop
                        win.stop = -1
                        win.list.removeKeys(win.picked.id, index)
                    } else if (event.matches(StandardKey.Undo) && win.list.changeText)
                        win.list.undo()
                    else
                        event.accepted = false
                }
            }
            QQC.ToolButton {
                icon.name: "configure"
                text: "Settings"
                display: QQC.AbstractButton.IconOnly
                focusPolicy: Qt.NoFocus
                onClicked: win.settingsRequested()
                QQC.ToolTip.visible: hovered
                QQC.ToolTip.text: "How this list opens"
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            QQC.Label {
                objectName: "shortcutsNothing"
                anchors.centerIn: parent
                width: Math.min(parent.width, 420)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: win.found.length === 0 || (win.list.state !== "ready" && !search.text)
                z: 1
                text: win.list.state === "loading" ? "" : win.list.state === "missing" ? "Plasma's shortcut service doesn't answer, so only the island's own keys are here." : "No shortcut like that"
                opacity: 0.7
                y: 20
                anchors.verticalCenter: undefined
            }
            ListView {
                id: view
                objectName: "shortcutList"
                anchors.fill: parent
                anchors.topMargin: win.list.state === "missing" ? 60 : 0
                clip: true
                model: win.found
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                QQC.ScrollBar.vertical: QQC.ScrollBar {}
                delegate: Item {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property var row: modelData.row || null
                    readonly property bool current: row !== null && win.at === index
                    readonly property bool waits: row !== null && win.list.recording === row.id
                    objectName: row ? "shortcut" + index : "shortcutApp" + index
                    width: view.width - 14
                    height: row ? 40 : 38

                    Row {
                        visible: line.row === null
                        x: 6
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 5
                        spacing: 8
                        Kirigami.Icon {
                            width: 18
                            height: 18
                            source: line.modelData.icon || ""
                            fallback: "preferences-desktop-keyboard-shortcut"
                        }
                        QQC.Label {
                            text: line.modelData.header || ""
                            textFormat: Text.PlainText
                            font.weight: Font.DemiBold
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        visible: line.row !== null
                        radius: 8
                        color: Qt.alpha(line.waits ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor, line.waits ? 0.25 : line.current ? 0.1 : 0)
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: line.row !== null && !win.asking
                        onClicked: win.pick(line.index)
                        onDoubleClicked: win.use()
                    }
                    QQC.Label {
                        objectName: "shortcutName"
                        visible: line.row !== null
                        x: 32
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(80, parent.width - x - keys.width - 24)
                        text: line.row ? line.row.name : ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                    Row {
                        id: keys
                        visible: line.row !== null
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        QQC.Label {
                            objectName: "shortcutWaits"
                            visible: line.waits
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.list.pressed ? win.list.pressed : "Press the new keys, or Esc"
                            font.italic: true
                        }
                        Repeater {
                            model: line.row && !line.waits ? line.row.texts : []
                            KeyCap {
                                required property string modelData
                                required property int index
                                objectName: "shortcutKey" + index
                                text: modelData
                                fixed: line.row.fixed === true
                                current: line.current && win.stop === index
                                onClicked: {
                                    win.pick(line.index, index)
                                    win.use()
                                }
                                onRemoved: {
                                    win.pick(line.index)
                                    win.list.removeKeys(line.row.id, index)
                                }
                            }
                        }
                        RowButton {
                            objectName: "shortcutAdd"
                            readonly property int place: line.row ? line.row.keys.length : 0
                            visible: line.row !== null && !line.row.fixed && !line.waits && (line.current || line.row.keys.length === 0)
                            current: line.current && win.stop >= 0 && win.stops[win.stop] !== undefined && win.stops[win.stop].what === "add"
                            iconName: "list-add"
                            tip: line.row && line.row.keys.length ? "Add other keys" : "Choose its keys"
                            onClicked: {
                                win.pick(line.index)
                                win.list.record(line.row.id, -1, win)
                            }
                        }
                        RowButton {
                            objectName: "shortcutReset"
                            visible: line.current && !line.waits && line.row.changed
                            current: line.current && win.stop >= 0 && win.stops[win.stop] !== undefined && win.stops[win.stop].what === "reset"
                            iconName: "edit-reset"
                            tip: line.row && line.row.defaults ? "Back to " + line.row.defaults : "Back to none"
                            onClicked: {
                                win.pick(line.index)
                                win.list.reset(line.row.id)
                            }
                        }
                    }
                }
            }
        }

        // What has to be agreed to, what went wrong, or the last change.
        Rectangle {
            objectName: "shortcutBar"
            Layout.fillWidth: true
            visible: win.asking || win.list.problem !== "" || win.list.changeText !== ""
            implicitHeight: bar.implicitHeight + 20
            radius: 10
            color: Qt.alpha(win.asking || win.list.problem ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor, 0.12)
            RowLayout {
                id: bar
                anchors.fill: parent
                anchors.margins: 10
                QQC.Label {
                    objectName: "shortcutMessage"
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: win.asking ? win.list.question.text : win.list.problem || win.list.changeText
                }
                QQC.Button {
                    id: keep
                    objectName: "shortcutKeep"
                    visible: win.asking
                    text: "Leave it"
                    onClicked: win.list.answer(false)
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    Keys.onEscapePressed: win.list.answer(false)
                    Keys.onRightPressed: takeIt.forceActiveFocus(Qt.TabFocusReason)
                }
                QQC.Button {
                    id: takeIt
                    objectName: "shortcutTake"
                    visible: win.asking
                    text: "Use the keys here"
                    onClicked: win.list.answer(true)
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    Keys.onEscapePressed: win.list.answer(false)
                    Keys.onLeftPressed: keep.forceActiveFocus(Qt.TabFocusReason)
                }
                QQC.Button {
                    objectName: "shortcutUndo"
                    visible: !win.asking && win.list.changeText !== ""
                    focusPolicy: Qt.NoFocus
                    text: "Undo"
                    icon.name: "edit-undo"
                    onClicked: win.list.undo()
                }
            }
        }
        QQC.Label {
            Layout.fillWidth: true
            elide: Text.ElideRight
            opacity: 0.65
            font: Kirigami.Theme.smallFont
            text: "↑ ↓ pick · Enter new keys · Tab its keys, add, back to the first ones · Delete removes the keys picked with Tab · Esc closes"
        }
    }

    component KeyCap: Rectangle {
        id: cap
        property string text
        property bool fixed: false
        property bool current: false
        signal clicked()
        signal removed()
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: capText.implicitWidth + 16
        height: 26
        radius: 6
        color: Qt.alpha(Kirigami.Theme.textColor, capArea.containsMouse ? 0.18 : 0.1)
        border.width: current ? 2 : fixed ? 0 : 1
        border.color: current ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.2)
        QQC.Label {
            id: capText
            anchors.centerIn: parent
            text: cap.text
            textFormat: Text.PlainText
            opacity: cap.fixed ? 0.7 : 1
        }
        MouseArea {
            id: capArea
            anchors.fill: parent
            enabled: !cap.fixed
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: mouse => mouse.button === Qt.MiddleButton ? cap.removed() : cap.clicked()
        }
        Rectangle {
            objectName: "shortcutRemove"
            visible: capArea.containsMouse || removeArea.containsMouse
            anchors.horizontalCenter: parent.right
            anchors.verticalCenter: parent.top
            width: 16
            height: 16
            radius: 8
            color: Kirigami.Theme.negativeTextColor
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 10
                height: 10
                source: "window-close-symbolic"
                color: Kirigami.Theme.backgroundColor
                isMask: true
            }
            MouseArea {
                id: removeArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: cap.removed()
            }
        }
        Accessible.role: Accessible.Button
        Accessible.name: text
    }
    component RowButton: QQC.ToolButton {
        property bool current: false
        property string iconName
        property string tip
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 28
        height: 28
        focusPolicy: Qt.NoFocus
        icon.name: iconName
        icon.width: 16
        icon.height: 16
        text: tip
        display: QQC.AbstractButton.IconOnly
        highlighted: current
        QQC.ToolTip.visible: hovered || current
        QQC.ToolTip.text: tip
    }
}
