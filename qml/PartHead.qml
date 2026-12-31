import QtQuick

// The first line of a part in a sidebar: its name, a word on it, and its buttons at the end.
Item {
    id: head
    property string title
    property alias note: note.text
    property alias noteName: note.objectName
    default property alias buttons: row.data
    height: 28
    Text {
        id: name
        anchors.verticalCenter: parent.verticalCenter
        text: head.title
        color: palette.windowText
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }
    Text {
        id: note
        anchors.left: name.right
        anchors.leftMargin: 10
        anchors.right: row.left
        anchors.rightMargin: 6
        anchors.baseline: name.baseline
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: palette.placeholderText
        font.pixelSize: 12
    }
    Row {
        id: row
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
    }
}
