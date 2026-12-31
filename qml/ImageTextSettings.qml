import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts

// The options of the part that reads pictures: the languages, of those that are installed.
ColumnLayout {
    id: page
    // ImageTextHub, null while the part is off.
    property var hub: null
    property var chosen: []
    signal picked(var codes)
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        opacity: 0.7
        text: page.hub === null ? "Turn it on to choose the languages." : page.hub.missing || "It reads better with only the languages you need. Without a choice it's the system's language and English, if they're installed. More come with Tesseract's own packages."
    }
    Flow {
        Layout.fillWidth: true
        spacing: 12
        Repeater {
            model: page.hub ? page.hub.languages : []
            delegate: QQC.CheckBox {
                required property var modelData
                objectName: "imageLanguage-" + modelData.code
                text: modelData.name
                checked: page.chosen.includes(modelData.code)
                onToggled: page.picked(page.chosen.filter(c => c !== modelData.code).concat(checked ? [modelData.code] : []))
            }
        }
    }
}
