import QtQuick
import QtTest
import "../qml"
import "../qml/tiles.js" as T

Item {
    width: 1200
    height: 700

    Tiling {
        id: tiles
        islandScreen: "A"
        screenSize: Qt.size(1600, 900)
        innerGap: 10
        outerGap: 20
        onInUseEdited: text => savedInUse = text
    }
    SignalSpy { id: drops; target: tiles; signalName: "dropped" }
    Component { id: choicesComponent; TileChoices { width: 880; height: 300; tiling: tiles; shown: true } }
    Component { id: overlayComponent; TileOverlay { tiling: tiles; speed: 0 } }

    QtObject {
        id: fakePrefs
        property QtObject tiling: QtObject {
            property bool enabled: true
            property string layouts: ""
            property string inUse: ""
            property int reach: 40
            property int thumb: 132
            property int innerGap: 8
            property int outerGap: 8
            property string overlay: "ctrl"
            property bool edges: true
            property bool restoreSize: true
            property int speed: 320
        }
    }
    Component { id: settingsComponent; TilingSettings { width: 560; prefs: fakePrefs; screenSize: "1600x900" } }
    Component {
        id: editorComponent
        LayoutEditor { width: 400; height: 200; tiles: [T.tile(0, 0, 1, 1)]; onEdited: t => tiles = t }
    }

    TestCase {
        id: test
        name: "Tiling"
        when: windowShown

        readonly property var one: [{ name: "A", x: 0, y: 0, w: 1600, h: 900, area: { x: 0, y: 0, w: 1600, h: 860 } }]
        readonly property var two: one.concat([{ name: "B", x: 1600, y: 0, w: 1000, h: 800, area: { x: 1600, y: 0, w: 1000, h: 800 } }])
        function begin(screens, x, y) { return tiles.began(JSON.stringify({ screens: screens || one, pointer: { x: x || 800, y: y || 500 } })) }
        function move(x, y) { return tiles.moved(JSON.stringify({ x: x, y: y })) }
        function drop(x, y) { return JSON.parse(tiles.finished(JSON.stringify({ x: x, y: y }))) }
        function act(action, win, screens, windows) {
            const list = windows || (win ? [Object.assign({ id: "w", screen: "A" }, win)] : [])
            return JSON.parse(tiles.act(JSON.stringify({ action: action, screens: screens || one, pointer: { x: 800, y: 500 }, active: win ? "w" : "", windows: list })))
        }
        // The middle of a tile's drawing, in the screen's pixels.
        function over(layout, tile) {
            const c = tiles.grid.cards[layout], t = tiles.layouts[layout].tiles[tile]
            return Qt.point(800 - tiles.grid.w / 2 + c.x + (t.x + t.w / 2) * c.w, c.y + (t.y + t.h / 2) * c.h)
        }
        function covers(tiles) { fuzzyCompare(tiles.reduce((sum, t) => sum + t.w * t.h, 0), 1, 0.001) }

        function init() {
            failOnWarning(/TypeError/)
            tiles.finished('{"cancelled":true}')
            tiles.saved = ""
            tiles.savedInUse = ""
            tiles.overlay = "ctrl"
            tiles.edges = true
            tiles.ctrl = false
            tiles.alt = false
            tiles.restoreSize = true
            tiles.zoom = 1
            tiles.screenSize = Qt.size(1600, 900)
            tiles.screenWidths = {}
            tiles.flashing = false
            drops.clear()
        }

        // --- Dragging

        function test_opens_only_near_the_island() {
            verify(begin())
            verify(!move(800, 300))
            verify(!tiles.choosing)
            verify(!move(300, 10), "the top edge far from it")
            verify(move(800, 40))
            verify(tiles.choosing)
            // Open, it reaches as far as the choices do.
            verify(move(800 - tiles.grid.w / 2 + 5, tiles.grid.h - 5))
            verify(!move(800, tiles.grid.h + 60))
            verify(!tiles.choosing)
        }
        function test_reach_is_a_setting() {
            tiles.reach = 200
            begin()
            verify(move(800, 180))
            tiles.reach = 40
        }
        function test_drop_on_a_tile_places_the_window() {
            begin()
            move(800, 20)
            const p = over(0, 1)
            move(p.x, p.y)
            compare(tiles.picked.layout, 0)
            compare(tiles.picked.tile, 1)
            const to = drop(p.x, p.y)
            compare(to, { x: 805, y: 20, w: 775, h: 820 })
            compare(drops.count, 1)
            verify(!tiles.dragging)
            verify(!tiles.choosing)
            // That layout is the one in use on this screen from now on.
            compare(JSON.parse(tiles.savedInUse), { A: "halves" })
        }
        function test_drop_outside_leaves_the_window() {
            begin()
            move(800, 20)
            move(800, 500)
            compare(drop(800, 500), null)
            compare(drops.count, 0)
        }
        function test_escape_leaves_the_window() {
            begin()
            const p = over(0, 0)
            move(800, 20)
            move(p.x, p.y)
            verify(tiles.target !== null)
            compare(tiles.finished(JSON.stringify({ x: p.x, y: p.y, cancelled: true })), "null")
            compare(tiles.savedInUse, "")
        }
        function test_zoom_and_device_pixels() {
            // A screen of 3200 device pixels the app sees as 1600, with the island at 150%.
            tiles.zoom = 1.5
            const big = [{ name: "A", x: 0, y: 0, w: 3200, h: 1800, area: { x: 0, y: 0, w: 3200, h: 1800 } }]
            begin(big, 1600, 900)
            move(1600, 40)
            verify(tiles.choosing)
            const c = tiles.grid.cards[0]
            const x = 1600 + (c.x + c.w * 0.25 - tiles.grid.w / 2) * 1.5 * 2, y = (c.y + c.h / 2) * 1.5 * 2
            move(x, y)
            compare(tiles.picked.layout, 0)
            compare(tiles.picked.tile, 0)
            // Gaps are doubled too.
            compare(drop(x, y), { x: 40, y: 40, w: 1550, h: 1720 })
        }
        function test_across_layouts_with_fewer_tiles() {
            const view = createTemporaryObject(choicesComponent, test.parent)
            begin()
            move(800, 20)
            for (const [layout, tile] of [[3, 3], [4, 0], [1, 2], [0, 1], [3, 2], [4, 0]]) {
                const p = over(layout, tile)
                move(p.x, p.y)
                compare(tiles.chosen, [tile])
                verify(tiles.target.w > 100)
            }
        }
        function test_alt_spans_tiles() {
            begin()
            move(800, 20)
            const a = over(1, 0), b = over(1, 1)
            move(a.x, a.y)
            tiles.alt = true
            move(b.x, b.y)
            compare(tiles.chosen, [0, 1])
            tiles.alt = false
            compare(tiles.chosen, [1])
            tiles.alt = true
            const c = over(1, 2)
            move(c.x, c.y)
            const to = drop(c.x, c.y)
            compare(to.x + to.w, 1580)
            compare(to.w, 1580 - 415)
        }
        function test_ctrl_shows_the_tiles_on_the_screen() {
            tiles.savedInUse = '{"A":"quarters"}'
            begin()
            move(300, 700)
            compare(tiles.target, null)
            tiles.ctrl = true
            verify(tiles.showingTiles)
            verify(move(300, 700))
            compare(tiles.chosen, [2])
            const to = drop(300, 700)
            compare(to.x, 20)
            verify(to.y > 400)
        }
        function test_overlay_always_and_never() {
            begin()
            move(300, 500)
            tiles.overlay = "always"
            verify(tiles.showingTiles)
            tiles.overlay = "never"
            tiles.ctrl = true
            verify(!tiles.showingTiles)
        }
        function test_screen_edges() {
            begin()
            move(0, 500)
            compare(tiles.chosen, [0])
            move(1599, 500)
            compare(tiles.chosen, [1])
            tiles.edges = false
            compare(tiles.chosen, [])
        }
        function test_each_screen_has_its_layout() {
            tiles.savedInUse = '{"B":"whole"}'
            begin(two)
            verify(!move(2100, 10), "the island isn't on that screen")
            tiles.ctrl = true
            move(2100, 400)
            compare(tiles.layouts[tiles.layoutIndex].id, "whole")
            compare(drop(2100, 400), { x: 1620, y: 20, w: 960, h: 760 })
        }
        function test_mirrored_screens_count_as_the_islands() {
            const mirrored = [{ name: "B", x: 0, y: 0, w: 1000, h: 800, area: { x: 0, y: 0, w: 1000, h: 800 } }].concat(one)
            begin(mirrored)
            move(800, 20)
            verify(tiles.choosing)
        }

        // --- Shortcuts

        function test_arrows_move_between_tiles() {
            tiles.savedInUse = '{"A":"centre"}'
            const left = act("left", { x: 100, y: 100, w: 300, h: 600 })
            compare(left.length, 1)
            compare(left[0].id, "w")
            compare(left[0].x, 20)
            const next = act("right", left[0])
            compare(next[0].x, 415)
            compare(act("right", next[0])[0].x, 1195)
            compare(act("up", next[0]), [])
            compare(act("left", left[0]), [])
        }
        function test_next_and_numbered_tiles() {
            tiles.savedInUse = '{"A":"centre"}'
            const third = act("tile:3", { x: 0, y: 0, w: 200, h: 200 })[0]
            compare(third.x, 1195)
            compare(act("next", third)[0].x, 20)
            compare(act("previous", act("next", third)[0])[0].x, 1195)
            compare(act("tile:9", third), [])
        }
        function test_no_window_no_move() { compare(act("left", null), []) }
        function test_layouts_by_shortcut() {
            compare(act("layout:next", null), [])
            compare(JSON.parse(tiles.savedInUse).A, "centre")
            verify(tiles.showingTiles, "its tiles show for a moment")
            compare(tiles.target, null)
            act("layout:previous", null)
            act("layout:previous", null)
            compare(JSON.parse(tiles.savedInUse).A, "whole")
            act("layout:2", null)
            compare(JSON.parse(tiles.savedInUse).A, "centre")
            act("layout:9", null)
            compare(JSON.parse(tiles.savedInUse).A, "centre")
            tryCompare(tiles, "flashing", false, 2000)
        }
        function test_arrange_all() {
            const wins = [{ id: "a", x: 900, y: 50, w: 600, h: 700, screen: "A" }, { id: "b", x: 850, y: 100, w: 600, h: 500, screen: "A" },
                          { id: "c", x: 1700, y: 10, w: 100, h: 100, screen: "B" }]
            const to = act("arrange", null, two, wins)
            compare(to.map(t => t.id), ["a", "b"])
            compare(to[0].x, 805)
            compare(to[1].x, 20)
        }

        // --- Layouts

        function test_reads_other_formats() {
            compare(T.parse(""), T.DEFAULTS)
            compare(T.parse("rubbish"), T.DEFAULTS)
            compare(T.read('[{"tiles":[{"x":"a"}]}]'), [])
            const kz = T.read('[{"name":"Layout 1","padding":15,"zones":[{"x":0,"y":0,"width":20,"height":100},{"x":20,"y":0,"width":80,"height":100}]}]')
            compare(kz, [{ id: "layout1", name: "Layout 1", tiles: [T.tile(0, 0, 0.2, 1), T.tile(0.2, 0, 0.8, 1)] }])
            compare(T.kzonesGap('[{"padding":15}]'), 15)
            compare(T.kzonesGap(""), -1)
            const shell = T.read('[{"id":"Layout 9","tiles":[{"x":0,"y":0,"width":0.22,"height":1,"groups":[1]},{"x":0.22,"y":0,"width":0.78,"height":1,"groups":[1]}]}]')
            compare(shell[0].name, "Layout 9")
            compare(shell[0].tiles[1], T.tile(0.22, 0, 0.78, 1))
            compare(T.read(T.write(T.DEFAULTS)), T.DEFAULTS)
        }
        function test_ids_stay_apart() {
            const l = T.withIds([{ id: "a", tiles: [] }, { id: "a", tiles: [] }, { id: "", tiles: [] }])
            compare(new Set(l.map(x => x.id)).size, 3)
        }
        function test_split_and_take_out() {
            let t = T.split([T.tile(0, 0, 1, 1)], 0, true, 0.3)
            compare(t, [T.tile(0, 0, 0.3, 1), T.tile(0.3, 0, 0.7, 1)])
            t = T.split(t, 1, false, 0.5)
            compare(t.length, 3)
            covers(t)
            // Both tiles beside it grow into its space.
            const less = T.remove(t, 0)
            compare(less, [T.tile(0, 0, 1, 0.5), T.tile(0, 0.5, 1, 0.5)])
            compare(T.remove(less, 1), [T.tile(0, 0, 1, 1)])
            const last = [T.tile(0, 0, 1, 1)]
            compare(T.remove(last, 0), last)
            compare(T.split(last, 0, true, 0.01), last)
        }
        function test_split_point_finds_the_middle() {
            const t = T.tile(0.2, 0, 0.6, 1)
            compare(T.splitPoint(t, true, 0.505, false), 0.5)
            compare(T.splitPoint(t, true, 0.505, true), 0.505)
            compare(T.splitPoint(t, true, 0, false), 0.25)
            compare(T.splitPoint(T.tile(0, 0, 0.08, 1), true, 0.04, false), -1)
        }
        function test_no_side_fits_stays() {
            // A windmill: no neighbour lines up with the middle one's sides.
            const mill = [T.tile(0, 0, 0.6, 0.4), T.tile(0.6, 0, 0.4, 0.6), T.tile(0.4, 0.6, 0.6, 0.4), T.tile(0, 0.4, 0.4, 0.6), T.tile(0.4, 0.4, 0.2, 0.2)]
            covers(mill)
            verify(T.remove(mill, 4) === mill)
        }
        function test_edges_move_what_they_touch() {
            const grid = T.DEFAULTS[3].tiles
            const lines = T.edges(grid)
            // Where four meet, each half of a line moves by itself.
            compare(lines.length, 4)
            const v = lines.find(e => e.vertical && e.from === 0)
            const next = T.dragEdge(grid, v, 0.613, false)
            covers(next)
            compare(next[0].w, 0.61)
            compare(next[2].w, 0.5)
            compare(T.dragEdge(grid, v, 0.601, false)[0].w, 0.6)
            // Never past the smallest a tile can be.
            compare(T.dragEdge(grid, v, 2, false)[1].w, 0.05)
            // An edge only one row has moves only that row.
            const uneven = T.split(T.split([T.tile(0, 0, 1, 1)], 0, false, 0.5), 0, true, 0.5)
            const short = T.edges(uneven).find(e => e.vertical)
            compare([short.from, short.to], [0, 0.5])
            const moved = T.dragEdge(uneven, short, 0.7, false)
            covers(moved)
            compare(moved[2].w, 1)
        }
        function test_list_changes() {
            let l = T.added(T.DEFAULTS, T.STARTS[0])
            compare(l[5].name, "New layout")
            l = T.added(l, T.STARTS[0])
            compare(l[6].name, "New layout 2")
            l = T.duplicated(T.DEFAULTS, 0)
            compare(l[1].name, "Halves 2")
            verify(l[1].id !== l[0].id)
            compare(T.moved(T.DEFAULTS, 0, 2).map(x => x.id), ["centre", "stack", "halves", "quarters", "whole"])
            compare(T.moved(T.DEFAULTS, 0, -1), T.DEFAULTS)
            compare(T.removed([T.DEFAULTS[0]], 0).length, 1)
        }
        function test_grid_fits() {
            for (let n = 1; n <= 14; ++n) {
                const g = T.grid(n, 132, 16 / 9, 860)
                compare(g.cards.length, n)
                verify(g.w <= 860)
                verify(g.cards.every(c => c.x >= T.PAD && c.x + c.w <= g.w - T.PAD + 0.01 && c.y + c.h <= g.h - T.PAD + 0.01))
            }
        }
        function test_many_layouts_go_down_in_rows() {
            const few = T.gridWithin(7, 132, 16 / 9, 860, 630)
            compare(few.cards[0].w, 132)
            verify(few.cards[6].y > few.cards[0].y, "a second row")
            verify(few.h > T.grid(5, 132, 16 / 9, 860).h, "taller")
            // Smaller drawings only when the rows would go off the screen.
            const many = T.gridWithin(60, 132, 16 / 9, 860, 630)
            verify(many.cards[0].w < 132)
            verify(many.h <= 630)
        }
        function test_room_for_the_top_bar_counts_as_gap() {
            const area = { x: 0, y: 50, w: 1600, h: 850, top: 0 }
            const whole = { x: 0, y: 0, w: 1, h: 1 }
            // A wide gap already keeps clear of the bar: the tile is where it was without one.
            compare(T.pixels(whole, T.workArea(area, 125), 0, 125), { x: 125, y: 125, w: 1350, h: 650 })
            // A narrow one or none starts below it.
            compare(T.pixels(whole, T.workArea(area, 8), 0, 8), { x: 8, y: 50, w: 1584, h: 842 })
            compare(T.pixels(whole, T.workArea(area, 0), 0, 0), { x: 0, y: 50, w: 1600, h: 850 })
            // A panel up there keeps its own room.
            compare(T.workArea({ x: 0, y: 50, w: 1600, h: 850, top: 30 }, 125).y, 30)
            compare(T.workArea({ x: 0, y: 30, w: 1600, h: 870, top: 30 }, 125).y, 30)
            compare(T.workArea({ x: 0, y: 30, w: 1600, h: 870 }, 125).y, 30)
        }

        function test_gaps_are_even() {
            const area = { x: 0, y: 0, w: 1921, h: 1080 }
            const p = T.DEFAULTS[1].tiles.map(t => T.pixels(t, area, 15, 15))
            compare(p[0].x, 15)
            compare(p[1].x - p[0].x - p[0].w, 15)
            compare(p[2].x - p[1].x - p[1].w, 15)
            compare(1921 - p[2].x - p[2].w, 15)
        }

        function test_wide_gap_around_the_screen() {
            const whole = T.tile(0, 0, 1, 1)
            compare(T.pixels(whole, { x: 0, y: 0, w: 3840, h: 2160 }, 15, 400), { x: 400, y: 400, w: 3040, h: 1360 })
            compare(T.pixels(whole, { x: 0, y: 0, w: 1280, h: 720 }, 15, 400), { x: 180, y: 180, w: 920, h: 360 })
            const page = createTemporaryObject(settingsComponent, test.parent)
            compare(findChild(page, "tiling-outerGap").to, 400)
        }

        // --- Editing by hand

        function test_editor_splits_where_clicked() {
            const e = createTemporaryObject(editorComponent, test.parent)
            mouseMove(e, 200, 100)
            mouseClick(e, 200, 100)
            compare(e.tiles, [T.tile(0, 0, 0.5, 1), T.tile(0.5, 0, 0.5, 1)])
            mouseClick(e, 300, 100, Qt.LeftButton, Qt.ControlModifier)
            compare(e.tiles.length, 3)
            compare(e.tiles[1], T.tile(0.5, 0, 0.5, 0.5))
            // The other way round once rows are the usual split.
            e.across = true
            mouseClick(e, 100, 50, Qt.LeftButton)
            compare(e.tiles[0], T.tile(0, 0, 0.5, 0.25))
        }
        function test_editor_right_click_takes_out() {
            const e = createTemporaryObject(editorComponent, test.parent, { tiles: T.DEFAULTS[1].tiles })
            mouseMove(e, 30, 100)
            mouseClick(e, 30, 100, Qt.RightButton)
            compare(e.tiles, [T.tile(0, 0, 0.75, 1), T.tile(0.75, 0, 0.25, 1)])
            verify(e.canUndo)
            e.undo()
            compare(e.tiles, T.DEFAULTS[1].tiles)
            verify(!e.canUndo)
        }
        function test_editor_drags_an_edge() {
            const e = createTemporaryObject(editorComponent, test.parent, { tiles: T.DEFAULTS[0].tiles })
            mouseMove(e, 200, 100)
            verify(e.line !== null)
            mousePress(e, 200, 100)
            mouseMove(e, 250, 100)
            mouseMove(e, 281, 100)
            mouseRelease(e, 281, 100)
            compare(e.tiles, [T.tile(0, 0, 0.7, 1), T.tile(0.7, 0, 0.3, 1)])
            // One step back, however many moves it took.
            e.undo()
            compare(e.tiles, T.DEFAULTS[0].tiles)
        }
        function test_settings_make_and_change_layouts() {
            fakePrefs.tiling.layouts = ""
            const page = createTemporaryObject(settingsComponent, test.parent)
            page.add(T.STARTS[0])
            compare(page.current, 5)
            compare(JSON.parse(fakePrefs.tiling.layouts).length, 6)
            const editor = findChild(page, "layoutEditor")
            editor.change(T.split(editor.tiles, 0, true, 0.4))
            compare(JSON.parse(fakePrefs.tiling.layouts)[5].tiles.length, 2)
            findChild(page, "layoutEarlier").clicked()
            compare(page.current, 4)
            compare(page.layout.name, "New layout")
            findChild(page, "copyLayout").clicked()
            compare(page.layout.name, "New layout 2")
            findChild(page, "deleteLayout").clicked()
            compare(page.layouts.length, 6)
            findChild(page, "bringBack").clicked()
            compare(page.layouts.length, 7)
        }
        function test_settings_add_kzones_layouts() {
            fakePrefs.tiling.layouts = T.write([T.DEFAULTS[0]])
            const page = createTemporaryObject(settingsComponent, test.parent, { kzones: '[{"name":"Mine","padding":15,"zones":[{"x":0,"y":0,"width":50,"height":100}]}]' })
            const button = findChild(page, "kzonesIn")
            verify(button.visible)
            button.clicked()
            compare(page.layouts.map(l => l.name), ["Halves", "Mine"], "the user's own stay")
            compare(fakePrefs.tiling.innerGap, 15)
            compare(fakePrefs.tiling.outerGap, 15)
            page.bringIn("nonsense", "the clipboard")
            compare(page.layouts.length, 2)
        }

        // --- On screen

        function test_choices_light_the_tile() {
            const view = createTemporaryObject(choicesComponent, test.parent)
            begin()
            move(800, 20)
            const p = over(1, 2)
            move(p.x, p.y)
            const card = findChild(view, "tileChoice1")
            verify(card)
            compare(card.current, true)
            const lit = findChild(card, "litTile")
            tryCompare(lit, "opacity", 1)
            verify(lit.x > card.width / 2)
            compare(findChild(findChild(view, "tileChoice0"), "litTile").opacity, 0)
        }
        function test_overlay_shows_the_place() {
            const o = createTemporaryObject(overlayComponent, test.parent)
            verify(!o.visible)
            begin()
            move(800, 20)
            const p = over(0, 1)
            move(p.x, p.y)
            verify(o.visible)
            const ghost = findChild(o.contentItem, "tileGhost")
            tryCompare(ghost, "x", 805)
            compare(ghost.width, 775)
            drop(p.x, p.y)
            tryCompare(o, "visible", false)
        }
        function test_overlay_fits_the_screen_the_window_is_dragged_to() {
            const o = createTemporaryObject(overlayComponent, test.parent)
            begin(two)
            tiles.ctrl = true
            move(400, 400)
            const slot = findChild(o.contentItem, "tileSlot0")
            compare(Qt.rect(slot.x, slot.y, slot.width, slot.height), Qt.rect(20, 20, 775, 820))
            move(2100, 400)
            compare(Qt.rect(slot.x, slot.y, slot.width, slot.height), Qt.rect(20, 20, 475, 760))
            drop(2100, 400)
        }
    }
}
