import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// The layout editor over the whole screen, at the size the windows will have.
Window {
    id: win
    property var tiles: []
    property string name: ""
    signal done(string name, var tiles)
    function edit(name, tiles) {
        win.name = name
        win.tiles = tiles
        editor.forget()
        showFullScreen()
        requestActivate()
        editor.forceActiveFocus()
    }
    title: "Edit layout"
    color: "#e6101318"
    flags: Qt.FramelessWindowHint
    transientParent: null

    Shortcut { sequences: [StandardKey.Cancel]; onActivated: win.close() }

    LayoutEditor {
        id: editor
        objectName: "bigEditor"
        anchors.fill: parent
        anchors.margins: 12
        anchors.bottomMargin: 12 + bar.height + 12
        tiles: win.tiles
        ink: "white"
        gap: 10
        onEdited: tiles => win.tiles = tiles
    }
    Rectangle {
        id: bar
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: row.implicitWidth + 28
        height: row.implicitHeight + 16
        radius: 14
        color: Kirigami.Theme.backgroundColor
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: Kirigami.Units.largeSpacing
            QQC.TextField {
                id: nameField
                objectName: "bigName"
                text: win.name
                onTextEdited: win.name = text
                Layout.preferredWidth: 180
            }
            QQC.Button {
                text: editor.across ? "Rows" : "Columns"
                icon.name: editor.across ? "view-split-top-bottom" : "view-split-left-right"
                onClicked: editor.across = !editor.across
            }
            QQC.Label {
                text: "Click: split · Ctrl: turn the line · Right-click: take out · Drag an edge: resize"
                opacity: 0.75
            }
            QQC.Button {
                text: "Undo"
                icon.name: "edit-undo"
                enabled: editor.canUndo
                onClicked: editor.undo()
            }
            QQC.Button {
                text: "Cancel"
                onClicked: win.close()
            }
            QQC.Button {
                objectName: "bigDone"
                text: "Done"
                highlighted: true
                onClicked: {
                    win.done(win.name, win.tiles)
                    win.close()
                }
            }
        }
    }
}
