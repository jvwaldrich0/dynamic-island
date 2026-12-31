import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "chat.js" as C

// Who answers in the left sidebar, what that one needs, and where what's typed goes. The same for every part
// that asks a provider.
ColumnLayout {
    id: page
    // ProviderSetup, null while no part that needs it is on.
    property var hub: null
    readonly property var service: hub ? hub.service : null
    readonly property string provider: hub ? hub.provider : ""
    readonly property bool online: provider === "anthropic" || provider === "openai"
    property string keyNote: ""
    spacing: Kirigami.Units.smallSpacing

    function look() { if (service && (provider === "ollama" || provider === "openai" || (provider === "anthropic" && service.hasKey))) service.lookForModels() }
    onProviderChanged: keyNote = ""

    component Note: QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        opacity: 0.7
    }
    Note {
        visible: page.hub === null
        text: "Turn it on to choose who answers."
    }
    QQC.Label {
        visible: page.hub !== null
        text: "Who answers:"
    }
    QQC.ButtonGroup { id: group }
    Repeater {
        model: page.hub ? C.PROVIDERS : []
        delegate: QQC.RadioButton {
            required property var modelData
            objectName: "assistantProvider-" + modelData.key
            text: modelData.label
            QQC.ButtonGroup.group: group
            checked: page.provider === modelData.key
            onToggled: page.hub.setOption("provider", modelData.key)
        }
    }
    Note {
        objectName: "assistantWhere"
        visible: page.provider !== ""
        text: C.whereItGoes(page.provider, page.service ? page.service.address : "")
    }
    GridLayout {
        visible: page.provider !== "" && page.provider !== "claude"
        columns: 2
        columnSpacing: Kirigami.Units.largeSpacing
        QQC.Label {
            visible: address.visible
            text: "Address:"
        }
        QQC.TextField {
            id: address
            objectName: "assistantAddress"
            readonly property string option: page.provider === "ollama" ? "ollamaAddress" : "openaiAddress"
            visible: page.provider === "ollama" || page.provider === "openai"
            Layout.fillWidth: true
            placeholderText: page.provider === "ollama" ? "http://localhost:11434" : "https://api.openai.com/v1"
            text: page.hub && visible ? page.hub.options[option] : ""
            onEditingFinished: if (text.trim() !== page.hub.options[option]) page.hub.setOption(option, text.trim())
        }
        QQC.Label {
            visible: page.online
            text: "Key:"
        }
        RowLayout {
            visible: page.online
            QQC.Label {
                objectName: "assistantKeyKept"
                visible: page.service !== null && page.service.hasKey
                text: "In the wallet"
            }
            QQC.TextField {
                id: key
                objectName: "assistantKey"
                visible: page.service !== null && !page.service.hasKey
                Layout.fillWidth: true
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                placeholderText: page.provider === "openai" ? "None, if it needs none" : ""
                onAccepted: save.clicked()
            }
            QQC.Button {
                id: save
                objectName: "assistantKeySave"
                visible: key.visible
                enabled: key.text.trim() !== ""
                text: "Keep in the wallet"
                onClicked: {
                    const typed = key.text
                    key.clear()
                    page.service.setKey(typed)
                }
            }
            QQC.Button {
                objectName: "assistantKeyForget"
                visible: !key.visible
                text: "Forget it"
                onClicked: page.service.forgetKey()
            }
        }
        QQC.Label { text: "Model:" }
        RowLayout {
            QQC.ComboBox {
                id: model
                objectName: "assistantModel"
                readonly property string option: page.provider + "Model"
                readonly property string chosen: page.hub && page.hub.options[option] || ""
                Layout.fillWidth: true
                Layout.preferredWidth: 260
                editable: true
                model: page.service ? page.service.models : []
                // Typing goes over a choice, and a new list over both.
                function show() { editText = chosen }
                onChosenChanged: show()
                onModelChanged: Qt.callLater(show)
                Component.onCompleted: show()
                function choose(name) { if (name.trim() !== chosen) page.hub.setOption(option, name.trim()) }
                onActivated: index => choose(textAt(index))
                onAccepted: choose(editText)
                onActiveFocusChanged: if (!activeFocus) choose(editText)
            }
            QQC.ToolButton {
                objectName: "assistantLook"
                icon.name: "view-refresh"
                display: QQC.AbstractButton.IconOnly
                text: "Ask which models there are"
                enabled: page.service !== null && !page.service.lookingForModels
                onClicked: page.service.lookForModels()
                QQC.ToolTip.text: text
                QQC.ToolTip.visible: hovered
            }
        }
    }
    Note {
        objectName: "assistantProblem"
        visible: text !== ""
        color: Kirigami.Theme.neutralTextColor
        opacity: 1
        text: page.keyNote || (page.provider === "claude" ? page.service.missing : page.service ? page.service.modelsProblem : "")
    }
    Connections {
        target: page.service
        function onKeySaved(problem) {
            page.keyNote = problem
            if (!problem)
                page.look()
        }
    }
    // Opened by the user, to set it up: the list is wanted.
    onServiceChanged: Qt.callLater(look)
    readonly property string who: hub ? hub.who : ""
    onWhoChanged: Qt.callLater(look)
}
