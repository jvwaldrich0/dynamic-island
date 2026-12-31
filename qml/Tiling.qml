import QtQuick
import "tiles.js" as T

// Snapping windows into layouts: follows a window being dragged (WindowTiler tells where the pointer
// is), decides whether the island shows its choices and which tile the window would go into, and
// answers with its place. Nothing here is drawn; Island.qml and TileOverlay.qml show it.
QtObject {
    id: tiling

    // Saved as JSON text; the layout in use on each screen as { screen: layout id }.
    property string saved: ""
    property string savedInUse: ""
    signal inUseEdited(string text)
    readonly property var layouts: T.parse(saved)

    // How close to the island the pointer has to come, and how wide each choice is.
    property int reach: 40
    property int thumb: 132
    property int innerGap: 8
    property int outerGap: 8
    // When the tiles of the layout in use show on the screen: "ctrl", "always" or "never".
    property string overlay: "ctrl"
    property bool edges: true
    property bool restoreSize: true
    // Held keys (WindowTiler).
    property bool ctrl: false
    property bool alt: false

    // The island's screen, its size as the island sees it, its zoom, and the size it's closed at.
    property string islandScreen: ""
    property size screenSize: Qt.size(1920, 1080)
    property real zoom: 1
    property real drop: 0
    property size closedSize: Qt.size(180, 32)
    property real mostWide: 880

    // --- The drag.
    property var screens: []
    property bool dragging: false
    property point pointer: Qt.point(0, 0)
    // The one it's on; the island's own where two show the same part of the desktop.
    readonly property var screen: dragging || flashing ? screenAt(pointer.x, pointer.y) : null
    readonly property bool sharesScreen: screen !== null && (screen.name === islandScreen || screens.length === 1)
    // KWin's units per one of the island's: not 1 on X11 with a scaled screen.
    readonly property real ratio: screen ? ratioOf(screen) : 1
    // The width the app sees of each screen, by name.
    property var screenWidths: ({})
    function ratioOf(on) { return on.w / Math.max(1, screenWidths[on.name] || (on.name === islandScreen || screens.length === 1 ? screenSize.width : on.w)) }

    readonly property var grid: T.gridWithin(layouts.length, thumb, screenSize.width / Math.max(1, screenSize.height),
                                                Math.min(mostWide, screenSize.width / zoom - 20), screenSize.height / zoom * 0.7)
    // The island is showing the choices.
    property bool choosing: false
    // The pointer inside the grid, in its units.
    readonly property point spot: {
        if (!screen)
            return Qt.point(-1, -1)
        const x = (pointer.x - screen.x) / ratio, y = (pointer.y - screen.y) / ratio
        return Qt.point((x - screenSize.width / 2) / zoom + grid.w / 2, y / zoom - drop)
    }
    function nearIsland() {
        if (!dragging || !sharesScreen)
            return false
        // Once open it's as big as the choices, and closes a little further out than it opened.
        const wide = choosing ? grid.w / 2 + 24 : closedSize.width / 2 + reach
        const high = choosing ? grid.h + 24 : closedSize.height + reach
        return Math.abs(spot.x - grid.w / 2) <= wide && spot.y <= high
    }
    readonly property var picked: choosing ? T.pick(grid, layouts, spot.x, spot.y) : { layout: -1, tile: -1 }

    // The layout in use on the pointer's screen.
    readonly property var inUse: { try { return JSON.parse(savedInUse || "{}") || {} } catch (e) { return {} } }
    function indexFor(name) { return Math.max(0, layouts.findIndex(l => l.id === inUse[name])) }
    readonly property int usedIndex: screen ? indexFor(screen.name) : 0
    function use(name, index) {
        if (!layouts[index] || inUse[name] === layouts[index].id)
            return
        const next = Object.assign({}, inUse)
        next[name] = layouts[index].id
        inUseEdited(JSON.stringify(next))
    }

    // The pointer over the work area, in fractions of it.
    readonly property var workArea: screen ? areaOf(screen) : null
    readonly property point share: screen ? Qt.point((pointer.x - workArea.x) / workArea.w, (pointer.y - workArea.y) / workArea.h) : Qt.point(0, 0)
    readonly property bool atEdge: edges && dragging && screen !== null
        && (pointer.x <= screen.x + 1 || pointer.x >= screen.x + screen.w - 2 || pointer.y >= screen.y + screen.h - 2)
    // Every tile of the layout in use shows, to drop on.
    readonly property bool showingTiles: flashing || (dragging && !choosing && (overlay === "always" || (overlay === "ctrl" && ctrl) || atEdge))

    // The tile under the pointer, in the island or on the screen.
    readonly property int layoutIndex: choosing ? picked.layout : dragging && showingTiles ? usedIndex : -1
    readonly property int tileIndex: choosing ? picked.tile : layoutIndex >= 0 ? T.at(layouts[layoutIndex].tiles, share.x, share.y) : -1
    // Holding Alt keeps the tile it was pressed on, and the window spans from there.
    property var anchor: null
    onAltChanged: anchor = alt && tileIndex >= 0 ? { layout: layoutIndex, tile: tileIndex } : null
    onTileIndexChanged: if (alt && !anchor && tileIndex >= 0) anchor = { layout: layoutIndex, tile: tileIndex }
    readonly property var chosen: {
        if (layoutIndex < 0 || tileIndex < 0)
            return []
        const from = anchor && anchor.layout === layoutIndex ? anchor.tile : tileIndex
        return T.span(layouts[layoutIndex].tiles, from, tileIndex)
    }
    // Where the window would go, in KWin's units.
    readonly property var target: chosen.length > 0 && screen ? place(T.bounds(layouts[layoutIndex].tiles, chosen), screen) : null

    function areaOf(on) { return T.workArea(on.area, outerGap * ratioOf(on)) }
    function place(tile, on) { return T.pixels(tile, areaOf(on), innerGap * ratioOf(on), outerGap * ratioOf(on)) }
    function screenAt(x, y) {
        const inside = screens.filter(s => x >= s.x && x < s.x + s.w && y >= s.y && y < s.y + s.h)
        return inside.find(s => s.name === islandScreen) || inside[0] || screens[0] || null
    }
    // A place on the pointer's screen, in the units of a window covering it.
    function inWindow(r) { return screen && r ? Qt.rect((r.x - screen.x) / ratio, (r.y - screen.y) / ratio, r.w / ratio, r.h / ratio) : Qt.rect(0, 0, 0, 0) }
    // Where the chosen tile is drawn in the island, for the preview to grow out of.
    readonly property rect thumbRect: {
        if (!choosing || chosen.length === 0)
            return Qt.rect(0, 0, 0, 0)
        const c = grid.cards[layoutIndex], t = T.bounds(layouts[layoutIndex].tiles, chosen)
        return Qt.rect(screenSize.width / 2 + (c.x + t.x * c.w - grid.w / 2) * zoom, (drop + c.y + t.y * c.h) * zoom, t.w * c.w * zoom, t.h * c.h * zoom)
    }

    // After a shortcut changes the layout, its tiles show for a moment.
    property bool flashing: false
    readonly property Timer flashEnd: Timer {
        interval: 1100
        onTriggered: tiling.flashing = false
    }

    // A window was let go into a tile.
    signal dropped()

    // --- What the script calls, through WindowTiler.
    function began(text) {
        const info = JSON.parse(text)
        flashing = false
        screens = info.screens
        pointer = Qt.point(info.pointer.x, info.pointer.y)
        anchor = null
        choosing = false
        dragging = true
        return restoreSize
    }
    function moved(text) {
        if (!dragging)
            return false
        const p = JSON.parse(text)
        pointer = Qt.point(p.x, p.y)
        choosing = nearIsland()
        return choosing || showingTiles
    }
    function finished(text) {
        const p = JSON.parse(text)
        if (!dragging)
            return "null"
        if (!p.cancelled) {
            pointer = Qt.point(p.x, p.y)
            choosing = nearIsland()
        }
        const to = p.cancelled ? null : target
        if (to) {
            use(screen.name, layoutIndex)
            dropped()
        }
        dragging = false
        choosing = false
        anchor = null
        return JSON.stringify(to)
    }
    // action: a direction, "next", "previous", "arrange", "tile:3", "layout:2", "layout:next" or
    // "layout:previous".
    function act(text) {
        const info = JSON.parse(text)
        screens = info.screens
        const win = info.windows.find(w => w.id === info.active) || null
        const at = win ? win : info.pointer
        const on = (win && screens.find(s => s.name === win.screen && s.name === islandScreen)) || screenAt(at.x + (win ? win.w / 2 : 0), at.y + (win ? win.h / 2 : 0))
        if (!on)
            return "[]"
        const index = indexFor(on.name)
        const parts = info.action.split(":")
        if (parts[0] === "layout") {
            const n = layouts.length
            const next = parts[1] === "next" ? (index + 1) % n : parts[1] === "previous" ? (index + n - 1) % n : Number(parts[1]) - 1
            if (!layouts[next])
                return "[]"
            use(on.name, next)
            pointer = Qt.point(on.x + on.w / 2, on.y + on.h / 2)
            flashing = true
            flashEnd.restart()
            return "[]"
        }
        const rects = layouts[index].tiles.map(t => place(t, on))
        if (parts[0] === "arrange") {
            const here = info.windows.filter(w => screenAt(w.x + w.w / 2, w.y + w.h / 2) === on)
            const to = T.arrange(rects, here)
            return JSON.stringify(here.map((w, i) => Object.assign({ id: w.id }, rects[to[i]])))
        }
        if (!win)
            return "[]"
        const held = T.holding(rects, win)
        const i = parts[0] === "tile" ? Number(parts[1]) - 1
            : parts[0] === "next" ? (held + 1) % rects.length
            : parts[0] === "previous" ? (held <= 0 ? rects.length : held) - 1
            : T.towards(rects, win, parts[0])
        return JSON.stringify(rects[i] ? [Object.assign({ id: win.id }, rects[i])] : [])
    }
}
