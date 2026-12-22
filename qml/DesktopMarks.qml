import QtQuick
import "addons.js" as A

// One mark per virtual desktop, with a highlight that glides to the one on screen. A click on a mark
// goes there; the wheel is the whole block's, in AddonChip.
Item {
    id: marks
    // VirtualDesktops.
    property var source: null
    property var options: A.entry("desktops").options
    readonly property var desktops: source ? source.desktops : []
    readonly property string current: source ? source.current : ""
    readonly property bool empty: desktops.length === 0
    readonly property bool dots: options.style === "dots"
    implicitWidth: row.implicitWidth

    // The highlighted mark, once it's there.
    property int built: 0
    readonly property Item here: {
        built
        const i = desktops.findIndex(d => d.id === current)
        return i >= 0 && i < repeater.count ? repeater.itemAt(i) : null
    }
    // It's in its place from the start, and glides only after that.
    property bool settled: false
    onHereChanged: if (here && !settled) Qt.callLater(() => marks.settled = true)
    onDesktopsChanged: settled = false

    Rectangle {
        id: glow
        objectName: "desktopGlow"
        visible: marks.here !== null
        anchors.verticalCenter: parent.verticalCenter
        x: marks.here ? marks.here.x : 0
        width: marks.here ? marks.here.width : 0
        height: marks.dots ? 8 : Math.min(20, marks.height - 4)
        radius: height / 2
        color: marks.dots ? palette.windowText : palette.accent
        Behavior on x { enabled: marks.settled; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on width { enabled: marks.settled; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
    Row {
        id: row
        height: parent.height
        Repeater {
            id: repeater
            model: marks.desktops
            onItemAdded: marks.built++
            onItemRemoved: marks.built++
            delegate: Item {
                id: mark
                required property var modelData
                required property int index
                readonly property bool current: modelData.id === marks.current
                objectName: "desktop-" + modelData.id
                height: row.height
                width: marks.dots ? 18 : Math.max(20, label.width + 14)
                Rectangle {
                    visible: marks.dots
                    anchors.centerIn: parent
                    width: 6
                    height: 6
                    radius: 3
                    color: palette.windowText
                    opacity: area.containsMouse ? 0.8 : 0.35
                    scale: area.containsMouse ? 1.5 : 1
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                }
                Text {
                    id: label
                    visible: !marks.dots
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 120)
                    scale: area.pressed ? 0.9 : area.containsMouse ? 1.12 : 1
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                    elide: Text.ElideRight
                    text: marks.options.style === "names" && mark.modelData.name ? mark.modelData.name : mark.index + 1
                    color: mark.current ? A.textOn(palette.accent) : area.containsMouse ? palette.windowText : palette.placeholderText
                    Behavior on color { ColorAnimation { duration: 150 } }
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: marks.source.activate(mark.modelData.id)
                }
            }
        }
    }
}
