import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// An icon button: a soft circle on hover, and a small bounce and pulse on a click.
Item {
    id: button

    property string iconName
    property int iconSize: 20
    property color iconColor: palette.windowText
    // Previous and next lean the way they skip.
    readonly property int lean: iconName === "media-skip-backward" ? -1 : iconName === "media-skip-forward" ? 1 : 0
    property string toolTip
    signal clicked()

    width: iconSize + 12
    height: iconSize + 12
    opacity: enabled ? 1 : 0.35

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: button.iconColor
        opacity: area.containsMouse ? 0.12 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(150) } }
    }
    Rectangle {
        id: pulse
        anchors.fill: parent
        radius: height / 2
        color: button.iconColor
        opacity: 0
    }
    // Only the icon shrinks, not the click area, so a click on the very edge still counts.
    Item {
        anchors.fill: parent
        scale: area.pressed ? 0.8 : 1
        Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.InOutQuad } }
        Kirigami.Icon {
            id: glyph
            anchors.centerIn: parent
            width: button.iconSize
            height: button.iconSize
            source: button.iconName
            color: button.iconColor
            transform: Translate { id: shift }
            isMask: true
        }
    }
    ParallelAnimation {
        id: feedback
        NumberAnimation { target: pulse; property: "opacity"; from: 0.2; to: 0; duration: Motion.ms(260); easing.type: Easing.OutQuad }
        NumberAnimation { target: pulse; property: "scale"; from: 0.75; to: 1.3; duration: Motion.ms(260); easing.type: Easing.OutQuad }
        SequentialAnimation {
            ParallelAnimation {
                NumberAnimation { target: glyph; property: "scale"; to: 1.14; duration: Motion.ms(110); easing.type: Easing.OutQuad }
                NumberAnimation { target: shift; property: "x"; to: 3 * button.lean; duration: Motion.ms(110); easing.type: Easing.OutQuad }
            }
            ParallelAnimation {
                NumberAnimation { target: glyph; property: "scale"; to: 1; duration: Motion.ms(280); easing.type: Easing.OutBack }
                NumberAnimation { target: shift; property: "x"; to: 0; duration: Motion.ms(280); easing.type: Easing.OutBack }
            }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: button.press()
    }
    function press() {
        feedback.restart()
        clicked()
    }
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: toolTip
    Accessible.onPressAction: press()
    Keys.onPressed: event => { if (L.isPress(event)) button.press() }
    FocusRing {}
    QQC.ToolTip.visible: toolTip !== "" && area.containsMouse
    QQC.ToolTip.text: toolTip
    QQC.ToolTip.delay: 500
}
