import QtQuick
import org.kde.kirigami as Kirigami

// Jobs never use a circle, so they can't be mistaken for the idle battery ring.
Rectangle {
    width: 18
    height: 18
    radius: 6
    color: Qt.rgba(palette.accent.r, palette.accent.g, palette.accent.b, 0.22)
    Kirigami.Icon {
        anchors.centerIn: parent
        width: 12
        height: 12
        source: "download-symbolic"
        color: Qt.lighter(palette.accent, 1.45)
        isMask: true
    }
}
