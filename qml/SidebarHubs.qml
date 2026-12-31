import QtQuick
import "sidebar.js" as S

// What stands behind the parts of a sidebar that do something of their own, each only there while its part is
// on: it lasts while the sidebar is closed.
Item {
    id: hubs
    required property var prefs
    // The left sidebar, where they all are, is open.
    property bool open: false
    // It's in the way of what's being picked, and wanted again after.
    signal hiding()
    signal showing()
    function on(id) { return S.partOn(prefs, "left", id) }
    function options(id) { return S.parse(prefs.sidebars.leftParts, "left").find(p => p.id === id).options }
    function setOption(id, key, value) { prefs.sidebars.leftParts = JSON.stringify(S.setOption(S.parse(prefs.sidebars.leftParts, "left"), id, key, value)) }

    // By the part's id, for SidebarPanel. setup is ProviderSetup, for the settings.
    readonly property var all: ({ assistant: assistant.item, translate: translate.item, dictation: dictation.item, image: image.item })
    readonly property var setup: chosen.item
    // About to be looked at: something may have been installed meanwhile.
    function look() { [chosen, assistant, dictation, image].forEach(l => { if (l.item) l.item.look() }) }

    Loader {
        id: chosen
        active: hubs.on("assistant") || hubs.on("translate")
        sourceComponent: ProviderSetup { prefs: hubs.prefs }
    }
    Loader {
        id: assistant
        active: hubs.on("assistant") && chosen.item !== null
        sourceComponent: AssistantHub { setup: chosen.item }
    }
    Loader {
        id: translate
        active: hubs.on("translate") && chosen.item !== null
        sourceComponent: TranslatorHub {
            setup: chosen.item
            options: hubs.options("translate")
            onOptionPicked: (key, value) => hubs.setOption("translate", key, value)
        }
    }
    Loader {
        id: dictation
        active: hubs.on("dictation")
        sourceComponent: DictationHub { open: hubs.open }
    }
    Loader {
        id: image
        active: hubs.on("image")
        sourceComponent: ImageTextHub {
            options: hubs.options("image")
            onHiding: hubs.hiding()
            onShowing: hubs.showing()
        }
    }
}
