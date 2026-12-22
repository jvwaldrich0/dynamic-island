import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "tiles.js" as T

// The Window layouts page: the list, the one picked to edit, then how dragging behaves.
ColumnLayout {
    id: page
    required property var prefs
    // "3840x2160": the drawings have the screen's shape.
    property string screenSize: ""
    // KZones' saved layouts, "" when it isn't there.
    property string kzones: ""
    readonly property real aspect: {
        const s = screenSize.split("x").map(Number)
        return s.length === 2 && s[0] > 0 && s[1] > 0 ? Math.max(0.5, Math.min(3, s[0] / s[1])) : 16 / 9
    }
    readonly property var layouts: T.parse(prefs.tiling.layouts)
    property int current: 0
    readonly property var layout: layouts[Math.min(current, layouts.length - 1)]
    spacing: Kirigami.Units.largeSpacing

    function save(list) { prefs.tiling.layouts = T.write(list) }
    function pick(i) {
        current = i
        editor.forget()
    }
    function add(start) {
        save(T.added(layouts, start))
        pick(layouts.length - 1)
    }
    property string note: ""
    // The list from before something was taken off it, null when there is nothing to bring back.
    property var lost: null
    function lose(list) {
        lost = prefs.tiling.layouts
        prefs.tiling.layouts = list
    }
    // After the user's own ones, or instead of the ones it comes with.
    function bringIn(text, from) {
        const list = T.read(text)
        if (!list.length) {
            note = "No layouts found in that text."
            return
        }
        const mine = prefs.tiling.layouts ? layouts : []
        lost = null
        save(T.withIds(mine.concat(list)))
        pick(mine.length)
        note = "Added " + list.length + (list.length === 1 ? " layout" : " layouts") + " from " + from + "."
    }

    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        opacity: 0.7
        text: "Drag a window to the island and it opens into these layouts. Let go over a tile and the window takes its place on the screen."
    }
    QQC.Switch {
        objectName: "tilingOn"
        text: "Snap windows into layouts"
        checked: page.prefs.tiling.enabled
        onToggled: page.prefs.tiling.enabled = checked
    }

    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        Repeater {
            model: page.layouts.length
            QQC.AbstractButton {
                id: card
                required property int index
                objectName: "layoutCard" + index
                readonly property var layout: page.layouts[index]
                readonly property bool current: page.current === index
                width: 112
                height: Math.round(96 / page.aspect) + 38
                hoverEnabled: true
                onClicked: page.pick(index)
                background: Rectangle {
                    radius: 8
                    color: Qt.alpha(Kirigami.Theme.textColor, card.hovered || card.current ? 0.08 : 0.03)
                    border.color: card.current ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.12)
                    border.width: card.current ? 2 : 1
                }
                contentItem: Item {
                    LayoutThumb {
                        x: (parent.width - width) / 2
                        y: 8
                        width: 96
                        height: Math.round(96 / page.aspect)
                        tiles: card.layout ? card.layout.tiles : []
                        ink: Kirigami.Theme.textColor
                    }
                    QQC.Label {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: card.layout ? card.layout.name : ""
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
        }
        QQC.Button {
            objectName: "addLayout"
            width: 112
            height: Math.round(96 / page.aspect) + 38
            text: "New"
            icon.name: "list-add"
            display: QQC.AbstractButton.TextUnderIcon
            onClicked: starts.popup(this, 0, height)
            QQC.Menu {
                id: starts
                Repeater {
                    model: T.STARTS
                    QQC.MenuItem {
                        required property var modelData
                        text: modelData.name
                        onTriggered: page.add(modelData)
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        QQC.TextField {
            objectName: "layoutNameField"
            Layout.fillWidth: true
            Layout.maximumWidth: 260
            text: page.layout.name
            placeholderText: "Name"
            onEditingFinished: if (text.trim() && text !== page.layout.name) page.save(T.changed(page.layouts, page.current, { name: text.trim() }))
        }
        Item { Layout.fillWidth: true }
        component Tool: QQC.ToolButton {
            display: QQC.AbstractButton.IconOnly
            QQC.ToolTip.visible: hovered
            QQC.ToolTip.text: text
        }
        Tool {
            objectName: "splitWay"
            text: editor.across ? "Split into rows (Ctrl: columns)" : "Split into columns (Ctrl: rows)"
            icon.name: editor.across ? "view-split-top-bottom" : "view-split-left-right"
            onClicked: editor.across = !editor.across
        }
        Tool { objectName: "undoLayout"; text: "Undo"; icon.name: "edit-undo"; enabled: editor.canUndo; onClicked: editor.undo() }
        Tool {
            objectName: "layoutEarlier"
            text: "Move earlier"
            icon.name: "go-previous"
            enabled: page.current > 0
            onClicked: { const i = page.current; page.save(T.moved(page.layouts, i, i - 1)); page.current = i - 1 }
        }
        Tool {
            objectName: "layoutLater"
            text: "Move later"
            icon.name: "go-next"
            enabled: page.current < page.layouts.length - 1
            onClicked: { const i = page.current; page.save(T.moved(page.layouts, i, i + 1)); page.current = i + 1 }
        }
        Tool { objectName: "copyLayout"; text: "Duplicate"; icon.name: "edit-copy"; onClicked: { page.save(T.duplicated(page.layouts, page.current)); page.pick(page.current + 1) } }
        Tool {
            objectName: "deleteLayout"
            text: "Delete"
            icon.name: "edit-delete"
            enabled: page.layouts.length > 1
            onClicked: { const i = page.current; page.lose(T.write(T.removed(page.layouts, i))); page.pick(Math.min(i, page.layouts.length - 1)); page.note = "Deleted." }
        }
        Tool { objectName: "editBig"; text: "Edit on the whole screen"; icon.name: "view-fullscreen"; onClicked: big.edit(page.layout.name, page.layout.tiles) }
    }
    Rectangle {
        Layout.fillWidth: true
        Layout.maximumWidth: 560
        Layout.preferredHeight: (width - 12) / page.aspect + 12
        radius: 12
        color: Qt.alpha(Kirigami.Theme.textColor, 0.05)
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
        LayoutEditor {
            id: editor
            objectName: "layoutEditor"
            anchors.fill: parent
            anchors.margins: 6
            tiles: page.layout.tiles
            onEdited: tiles => page.save(T.changed(page.layouts, page.current, { tiles: tiles }))
        }
    }
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        opacity: 0.7
        font: Kirigami.Theme.smallFont
        text: "Click a tile to split it where the line is; hold Ctrl to turn the line. Right-click takes a tile out. Drag an edge between tiles to resize them; hold Shift to place it freely."
    }
    LayoutEditorWindow {
        id: big
        onDone: (name, tiles) => {
            editor.forget()
            page.save(T.changed(page.layouts, page.current, { name: name.trim() || page.layout.name, tiles: tiles }))
        }
    }

    component Amount: RowLayout {
        id: amount
        property int from: 0
        property int to: 100
        property int step: 1
        property string unit: " px"
        property string group: "tiling"
        required property string key
        QQC.Slider {
            objectName: "tiling-" + amount.key
            Layout.preferredWidth: 200
            from: amount.from
            to: amount.to
            stepSize: amount.step
            value: page.prefs.tiling[amount.key]
            onMoved: page.prefs.tiling[amount.key] = Math.round(value)
        }
        QQC.Label { text: page.prefs.tiling[amount.key] + amount.unit }
    }
    Kirigami.FormLayout {
        Layout.fillWidth: true
        Amount { Kirigami.FormData.label: "Opens this close to the island:"; key: "reach"; to: 300; step: 10 }
        Amount { Kirigami.FormData.label: "Size of the layouts in it:"; key: "thumb"; from: 90; to: 220; step: 2 }
        Amount { Kirigami.FormData.label: "Gap between windows:"; key: "innerGap"; to: 60 }
        Amount { Kirigami.FormData.label: "Gap around the screen:"; key: "outerGap"; to: 400; step: 5 }
        Amount { Kirigami.FormData.label: "Preview animation:"; key: "speed"; to: 800; step: 20; unit: " ms" }
        QQC.ComboBox {
            objectName: "tilingOverlay"
            Kirigami.FormData.label: "Show the tiles on the screen:"
            implicitContentWidthPolicy: QQC.ComboBox.WidestText
            readonly property var ways: ["ctrl", "always", "never"]
            model: ["While holding Ctrl", "Whenever a window is dragged", "Never"]
            currentIndex: Math.max(0, ways.indexOf(page.prefs.tiling.overlay))
            onActivated: index => page.prefs.tiling.overlay = ways[index]
        }
        QQC.CheckBox {
            objectName: "tilingEdges"
            text: "Snap to the nearest tile at the left, right and bottom edges"
            checked: page.prefs.tiling.edges
            onToggled: page.prefs.tiling.edges = checked
        }
        QQC.CheckBox {
            objectName: "tilingRestore"
            text: "Give a window its own size back when it's dragged out"
            checked: page.prefs.tiling.restoreSize
            onToggled: page.prefs.tiling.restoreSize = checked
        }
    }
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        opacity: 0.7
        text: "Hold Alt while dragging to fill several tiles. Ctrl+Alt+arrows move the active window from tile to tile and Ctrl+Alt+D switches layouts; System Settings → Shortcuts → KWin has these and more, under “Island layouts”."
    }

    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        QQC.Button {
            objectName: "kzonesIn"
            visible: T.read(page.kzones).length > 0
            text: "Use my KZones layouts"
            icon.name: "document-import"
            onClicked: {
                const gap = T.kzonesGap(page.kzones)
                if (gap >= 0) {
                    page.prefs.tiling.innerGap = gap
                    page.prefs.tiling.outerGap = gap
                }
                page.bringIn(page.kzones, "KZones")
            }
        }
        QQC.Button {
            text: "Copy as text"
            icon.name: "edit-copy"
            onClicked: {
                clip.text = T.write(page.layouts)
                clip.selectAll()
                clip.copy()
                page.note = "Copied. Keep it as a backup or share it."
            }
        }
        QQC.Button {
            text: "Paste from text"
            icon.name: "edit-paste"
            onClicked: {
                clip.clear()
                clip.paste()
                page.bringIn(clip.text, "the clipboard")
            }
            QQC.ToolTip.visible: hovered
            QQC.ToolTip.text: "Adds layouts copied from here, Tiling Shell or KZones"
        }
        QQC.Button {
            text: "Back to the ones it comes with"
            icon.name: "edit-reset"
            enabled: page.prefs.tiling.layouts !== ""
            onClicked: { page.lose(""); page.pick(0); page.note = "Your layouts are off the list." }
        }
        TextEdit { id: clip; visible: false }
    }
    RowLayout {
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        QQC.Label {
            objectName: "tilingNote"
            text: page.note
            opacity: 0.7
        }
        QQC.Button {
            objectName: "bringBack"
            visible: page.lost !== null
            text: "Bring back"
            icon.name: "edit-undo"
            onClicked: {
                page.prefs.tiling.layouts = page.lost
                page.lost = null
                page.pick(0)
                page.note = ""
            }
        }
    }
}
