import QtQuick
import "addons.js" as A
import "logic.js" as L

// The addons on both sides of the island. Fills the window; the island tells it where it is, so the
// blocks make room as it grows, and fold away when there is none left.
Item {
    id: bar
    // A.parse()'s list, and how it's laid out: see Prefs.addons.
    property var addons: []
    property string place: "island"
    property bool joined: false
    property int gap: 10
    property rect islandRect: Qt.rect(0, 0, 0, 0)

    property bool pill: false
    property int barHeight: 32
    property int cornerRadius: 12
    property int earSize: 8
    property real fillOpacity: 1
    property bool lightLook: false
    // The island's colours (L.themeColors).
    property var theme: L.themeColors(false, "")
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.dark: theme.dark
    property bool hour12: false

    // Behind a full-screen app, or hidden from the island's menu.
    property bool folded: false
    property bool userIdle: false
    readonly property bool asleep: folded || userIdle

    // What the addons read: TrayHost, ClaudeUsage, WeatherSource, SystemStats and SystemStatus.
    property var tray: null
    property var claude: null
    property var weather: null
    property var stats: null
    property var status: null
    // Opens the island's panel on a tab.
    signal tabRequested(string tab)

    property date now: new Date()
    Timer {
        // Just after each minute starts.
        interval: 60050 - Date.now() % 60000
        running: bar.addons.some(a => a.on)
        onTriggered: {
            bar.now = new Date()
            interval = 60050 - Date.now() % 60000
            restart()
        }
    }

    function addonFor(id) { return addons.find(a => a.id === id) || addons[0] }
    // The blocks' outlines, for the window's input and blur regions.
    readonly property var shapes: leftSide.shapes.concat(rightSide.shapes)

    // Not a Row: it moves its items a frame after they change size, and an opening block would shake.
    component Side: Item {
        id: side
        property string name
        readonly property var blocks: A.blocks(bar.addons, name, bar.joined)
        readonly property real ear: bar.pill ? 0 : bar.earSize
        readonly property real spacing: bar.gap + 2 * ear
        readonly property var layout: A.starts(pods.map(p => p.visible ? p.width : 0), spacing)
        readonly property var pods: {
            const out = []
            for (let i = 0; i < repeater.count; ++i)
                if (repeater.itemAt(i))
                    out.push(repeater.itemAt(i))
            return out
        }
        readonly property var filled: pods.filter(p => !p.empty)
        readonly property var where: ({
            side: name, place: bar.place, gap: bar.gap, ear: ear, screen: bar.width, width: width,
            islandX: bar.islandRect.x, islandWidth: bar.islandRect.width
        })
        // They stay at this end, next to the island or in the corner.
        readonly property bool fromRight: (name === "left") === (bar.place !== "edges")
        readonly property var fit: A.fitting(pods.map(p => p.restingWidth), spacing, A.room(where), fromRight)
        readonly property var shapes: filled.filter(p => p.visible).map(p => Object.assign({}, p.shape, {
            rect: Qt.rect(x + p.shape.rect.x, y + p.shape.rect.y, p.shape.rect.width, p.shape.rect.height)
        }))
        x: A.rowX(where)
        y: bar.pill ? 6 : 0
        width: layout.width
        height: bar.height
        Repeater {
            id: repeater
            // By count, so a changed option doesn't rebuild every block.
            model: side.blocks.length
            delegate: AddonPod {
                required property int index
                objectName: "addonPod-" + side.name + index
                bar: side.barItem
                x: side.layout.xs[index] || 0
                ids: side.blocks[index] || []
                alignRight: side.fromRight
                spare: side.fit.spare
                folded: bar.folded || side.fit.fits[index] === false
            }
        }
        readonly property var barItem: bar
    }
    Side { id: leftSide; objectName: "addonsLeft"; name: "left" }
    Side { id: rightSide; objectName: "addonsRight"; name: "right" }
}
