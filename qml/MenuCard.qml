import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A

// An open menu, in the Global menu addon's popup. A submenu takes its place, sliding in from the
// right, with a way back at the top.
Item {
    id: card
    // ActiveApp, and which of its titles this is: "app", "more" or a menu's id.
    property var app: null
    property string part: ""
    property var options: ({})
    property var titles: []
    property real maxHeight: 400
    // Another size is on its way: the popup glides to it.
    signal resizing()
    signal done()

    // The submenus gone into, outermost first: { id, text }.
    property var trail: []
    property var entries: []
    readonly property var here: trail.length ? trail[trail.length - 1] : { id: part, text: "" }
    readonly property bool marks: entries.some(e => e.toggle)
    readonly property int rowHeight: 28
    readonly property int headHeight: trail.length ? 34 : 0
    // The ones the app was told are open.
    property var told: []

    FontMetrics { id: measure; font.pixelSize: 13 }
    implicitWidth: {
        let w = 0
        for (const e of entries)
            if (!e.separator)
                w = Math.max(w, measure.advanceWidth(e.text) + (e.shortcut ? measure.advanceWidth(e.shortcut) + 28 : 0) + (e.submenu ? 28 : 0))
        if (trail.length)
            w = Math.max(w, measure.advanceWidth(here.text) + 30)
        return Math.ceil(Math.max(170, Math.min(440, w + 24 + (marks ? 22 : 0))))
    }
    implicitHeight: Math.min(maxHeight, headHeight + (entries.length ? list.contentHeight : rowHeight))

    // The first one is asked for once it's all set up.
    property bool ready: false
    onPartChanged: if (ready) {
        letGo()
        trail = []
        ask(0)
    }
    Component.onCompleted: {
        ready = true
        ask(0)
    }
    Component.onDestruction: letGo()
    function letGo() {
        for (const id of told.slice().reverse())
            if (app)
                app.shut(id)
        told = []
    }
    property int coming: 0
    // Before the app's first answer there is nothing to say yet.
    property bool answered: false
    function ask(from) {
        if (!app || part === "")
            return
        coming = from
        const id = here.id
        if (id === "app")
            fill(A.windowEntries(app.can))
        else if (id === "more")
            fill(A.moreMenus(app.menus, titles))
        else {
            told = told.concat([Number(id)])
            app.load(Number(id), true)
        }
    }
    function fill(found) {
        answered = true
        const same = JSON.stringify(found) === JSON.stringify(entries)
        if (!same) {
            resizing()
            entries = found
            lit = -1
            view.contentY = 0
        }
        if (coming !== 0 || !same)
            slide.restart()
    }
    function into(entry) {
        trail = trail.concat([{ id: entry.id, text: entry.text }])
        ask(1)
    }
    function back() {
        const left = here.id
        app.shut(Number(left))
        told = told.filter(id => id !== Number(left))
        trail = trail.slice(0, -1)
        ask(-1)
    }
    function picked(entry) {
        if (entry.enabled === false)
            return
        if (entry.submenu) {
            into(entry)
            return
        }
        chosen = entry
        flash.restart()
    }
    Connections {
        target: card.app
        function onLoaded(id, entries) {
            if (String(id) !== String(card.here.id))
                return
            if (card.renewing) {
                card.renewing = false
                // Ticked, renamed or greyed out while open: in place, without the slide.
                if (JSON.stringify(entries) !== JSON.stringify(card.entries)) {
                    card.resizing()
                    card.entries = entries
                }
                return
            }
            card.fill(entries)
        }
        function onStale() {
            if (card.here.id !== "app" && card.here.id !== "more" && card.entries.length) {
                card.renewing = true
                card.app.load(Number(card.here.id), false)
            }
        }
    }
    property bool renewing: false

    // The entry blinks once before the menu goes, so it's clear which one was hit.
    property var chosen: null
    SequentialAnimation {
        id: flash
        PropertyAction { target: glow; property: "blink"; value: true }
        PauseAnimation { duration: 60 }
        PropertyAction { target: glow; property: "blink"; value: false }
        PauseAnimation { duration: 60 }
        ScriptAction {
            script: {
                const id = card.chosen.id
                if (typeof id === "string")
                    card.app.run(id)
                else
                    card.app.pick(id)
                card.done()
            }
        }
    }

    property real offset: 0
    ParallelAnimation {
        id: slide
        NumberAnimation { target: card; property: "offset"; from: card.coming * 36; to: 0; duration: Motion.ms(320); easing.type: Easing.OutCubic }
        NumberAnimation { target: body; property: "opacity"; from: 0; to: 1; duration: Motion.ms(200); easing.type: Easing.OutQuad }
    }

    Item {
        id: body
        width: card.width
        height: card.height
        x: card.offset

        Item {
            id: head
            objectName: "menuBack"
            visible: card.trail.length > 0
            width: parent.width
            height: card.rowHeight
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: palette.windowText
                opacity: backArea.containsMouse ? 0.12 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
            }
            Kirigami.Icon {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                source: "go-previous-symbolic"
                color: palette.placeholderText
                isMask: true
            }
            Text {
                x: 26
                width: parent.width - x - 8
                anchors.verticalCenter: parent.verticalCenter
                text: card.here.text
                elide: Text.ElideRight
                color: palette.placeholderText
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            MouseArea {
                id: backArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: card.back()
            }
        }
        Text {
            visible: card.answered && card.entries.length === 0
            x: 12
            y: card.headHeight + 6
            text: "Nothing here"
            color: palette.placeholderText
            font.pixelSize: 13
        }
        Flickable {
            id: view
            objectName: "menuView"
            y: card.headHeight
            width: parent.width
            height: parent.height - y
            contentHeight: list.contentHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: contentHeight > height + 1

            Rectangle {
                id: glow
                objectName: "menuGlow"
                property bool blink: false
                readonly property Item at: card.lit >= 0 ? rows.itemAt(card.lit) : null
                property real place: 0
                property bool placed: false
                onAtChanged: {
                    if (at) {
                        place = at.y
                        placed = true
                    } else
                        placed = false
                }
                width: parent.width
                height: card.rowHeight
                y: place
                radius: 8
                color: palette.accent
                opacity: at && !blink ? 1 : 0
                Behavior on y { enabled: glow.placed; NumberAnimation { duration: Motion.ms(130); easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: Motion.ms(90) } }
            }
            Column {
                id: list
                readonly property real contentHeight: implicitHeight
                width: parent.width
                Repeater {
                    id: rows
                    model: card.entries
                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool usable: modelData.enabled !== false
                        readonly property bool on: card.lit === index
                        readonly property color ink: on ? palette.highlightedText : palette.windowText
                        objectName: "menuEntry-" + modelData.id
                        width: list.width
                        height: modelData.separator ? 11 : card.rowHeight
                        Rectangle {
                            visible: row.modelData.separator === true
                            anchors.verticalCenter: parent.verticalCenter
                            x: 12
                            width: parent.width - 24
                            height: 1
                            color: palette.windowText
                            opacity: 0.14
                        }
                        Text {
                            visible: !!row.modelData.toggle && row.modelData.on === true && row.modelData.toggle !== "radio"
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: "✓"
                            color: row.ink
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }
                        Rectangle {
                            visible: row.modelData.toggle === "radio" && row.modelData.on === true
                            x: 15
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6
                            height: 6
                            radius: 3
                            color: row.ink
                        }
                        Text {
                            visible: !row.modelData.separator
                            x: card.marks ? 34 : 12
                            width: parent.width - x - 12 - (tail.visible ? tail.width + 12 : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.text || ""
                            elide: Text.ElideRight
                            color: row.ink
                            opacity: row.usable ? 1 : 0.38
                            font.pixelSize: 13
                        }
                        Text {
                            id: tail
                            visible: text !== ""
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.shortcut || ""
                            color: row.on ? palette.highlightedText : palette.placeholderText
                            opacity: row.usable ? row.on ? 0.85 : 1 : 0.5
                            font.pixelSize: 12
                        }
                        Kirigami.Icon {
                            visible: row.modelData.submenu === true
                            anchors.right: parent.right
                            anchors.rightMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 12
                            source: "go-next-symbolic"
                            color: row.on ? palette.highlightedText : palette.placeholderText
                            isMask: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !row.modelData.separator && !flash.running
                            hoverEnabled: true
                            onEntered: card.lit = row.usable ? row.index : -1
                            onExited: if (card.lit === row.index && !flash.running) card.lit = -1
                            onClicked: card.picked(row.modelData)
                        }
                    }
                }
            }
        }
        // There's more below, or above.
        component Edge: Rectangle {
            property bool up: false
            width: parent.width
            height: 26
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
            gradient: Gradient {
                GradientStop { position: 0; color: up ? palette.window : "transparent" }
                GradientStop { position: 1; color: up ? "transparent" : palette.window }
            }
        }
        Edge { up: true; y: view.y; opacity: view.contentY > 4 ? 1 : 0 }
        Edge { y: parent.height - height; opacity: view.contentHeight - view.height - view.contentY > 4 ? 1 : 0 }
    }
    property int lit: -1
}
