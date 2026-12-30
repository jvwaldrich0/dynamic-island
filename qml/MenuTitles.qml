import QtQuick
import org.kde.kirigami as Kirigami
import "addons.js" as A

// The Global menu addon's block: the app in front and its menus' titles, each opening below itself.
// Like in any menu bar, with one open the others open as the pointer reaches them.
Item {
    id: titles
    required property var owner
    readonly property var bar: owner.bar
    readonly property var app: bar.app
    readonly property bool empty: !app || app.key === "" || all.length === 0
    readonly property var all: A.menuTitles(app, owner.options, t => measure.advanceWidth(t.text) + (t.id === "app" ? 8 : 0))
    readonly property string openKey: bar.popupChip === owner ? bar.popupPart : ""
    height: parent ? parent.height : 0
    implicitWidth: row.implicitWidth

    FontMetrics { id: measure; font.pixelSize: 12; font.weight: Font.DemiBold }

    // Another app's name and menus come in from the side; the block's width follows by itself.
    property real shift: 0
    ParallelAnimation {
        id: arrive
        NumberAnimation { target: row; property: "opacity"; from: 0; to: 1; duration: Motion.ms(260); easing.type: Easing.OutQuad }
        NumberAnimation { target: titles; property: "shift"; from: 10; to: 0; duration: Motion.ms(420); easing.type: Easing.OutBack; easing.overshoot: 1.2 }
    }
    Connections {
        target: titles.app
        function onKeyChanged() { arrive.restart() }
    }

    // One highlight for all, which slides from title to title.
    property Item lit: null
    readonly property Item opened: {
        for (let i = 0; i < repeater.count; ++i)
            if (repeater.itemAt(i) && repeater.itemAt(i).modelData.id === openKey && openKey !== "")
                return repeater.itemAt(i)
        return null
    }
    readonly property Item marked: opened || lit
    Rectangle {
        id: glow
        objectName: "menuHighlight"
        property Item last: null
        readonly property Item at: titles.marked || last
        x: at ? at.x + titles.shift : 0
        width: at ? at.width : 0
        height: 22
        anchors.verticalCenter: parent.verticalCenter
        radius: 7
        color: palette.windowText
        opacity: !titles.marked ? 0 : titles.opened ? 0.2 : 0.12
        Behavior on x { enabled: titles.marked !== null && slides.running; NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutCubic } }
        Behavior on width { enabled: titles.marked !== null && slides.running; NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
    }
    // It slides only from a title it was already on, not from where it was last seen.
    Timer { id: slides; interval: 280 }
    onMarkedChanged: if (marked) {
        if (glow.last && glow.opacity > 0.01)
            slides.restart()
        glow.last = marked
    }

    Row {
        id: row
        x: titles.shift
        height: parent.height
        Repeater {
            id: repeater
            model: titles.empty ? [] : titles.all
            delegate: Item {
                id: title
                required property var modelData
                objectName: "menuTitle-" + modelData.id
                height: row.height
                implicitWidth: words.implicitWidth + 16
                Row {
                    id: words
                    x: 8
                    height: parent.height
                    spacing: 6
                    scale: area.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.InOutQuad } }
                    Kirigami.Icon {
                        visible: title.modelData.id === "app" && titles.owner.options.icon
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        source: visible ? titles.app.icon : ""
                    }
                    Text {
                        visible: text !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: title.modelData.text
                        color: palette.windowText
                        opacity: title.modelData.enabled === false ? 0.4 : 1
                        font.pixelSize: 12
                        font.weight: title.modelData.id === "app" ? Font.Bold : Font.Medium
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: {
                        titles.lit = title
                        if (titles.openKey !== "" && titles.openKey !== title.modelData.id)
                            titles.bar.openMenu(titles.owner, title, title.modelData.id, titles.all)
                        else if (titles.openKey === "" && titles.bar.openOnHover)
                            resting.restart()
                    }
                    onExited: {
                        resting.stop()
                        if (titles.lit === title)
                            titles.lit = null
                    }
                    Timer {
                        id: resting
                        interval: titles.bar.hoverMs
                        onTriggered: if (titles.openKey !== title.modelData.id) titles.bar.peek(() => titles.bar.openMenu(titles.owner, title, title.modelData.id, titles.all))
                    }
                    onPressed: resting.stop()
                    onClicked: titles.bar.openMenu(titles.owner, title, title.modelData.id, titles.all)
                }
            }
        }
    }
}
