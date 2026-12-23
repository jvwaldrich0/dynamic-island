.pragma library

// Window layouts: the shapes windows snap into. A layout is { id, name, tiles }, a tile
// { x, y, w, h } in fractions of the screen's work area, so one layout fits every screen.

const SMALLEST = 0.05
// Two edges this close are the same edge; saved fractions are rounded to 4 decimals.
const SAME = 0.002

function tile(x, y, w, h) { return { x: x, y: y, w: w, h: h } }

const DEFAULTS = [
    { id: "halves", name: "Halves", tiles: [tile(0, 0, 0.5, 1), tile(0.5, 0, 0.5, 1)] },
    { id: "centre", name: "Wide centre", tiles: [tile(0, 0, 0.25, 1), tile(0.25, 0, 0.5, 1), tile(0.75, 0, 0.25, 1)] },
    { id: "stack", name: "Main and stack", tiles: [tile(0, 0, 0.65, 1), tile(0.65, 0, 0.35, 0.5), tile(0.65, 0.5, 0.35, 0.5)] },
    { id: "quarters", name: "Quarters", tiles: [tile(0, 0, 0.5, 0.5), tile(0.5, 0, 0.5, 0.5), tile(0, 0.5, 0.5, 0.5), tile(0.5, 0.5, 0.5, 0.5)] },
    { id: "whole", name: "Whole screen", tiles: [tile(0, 0, 1, 1)] }
]

// What a new layout can start from.
const STARTS = [
    { name: "Empty", tiles: [tile(0, 0, 1, 1)] },
    { name: "Two columns", tiles: DEFAULTS[0].tiles },
    { name: "Three columns", tiles: [tile(0, 0, 0.3333, 1), tile(0.3333, 0, 0.3334, 1), tile(0.6667, 0, 0.3333, 1)] },
    { name: "Two rows", tiles: [tile(0, 0, 1, 0.5), tile(0, 0.5, 1, 0.5)] },
    { name: "Grid", tiles: DEFAULTS[3].tiles },
    { name: "Main and stack", tiles: DEFAULTS[2].tiles }
]

function round(v) { return Math.round(v * 10000) / 10000 }
function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

// A tile from any of the formats read, or null when it isn't one.
function cleanTile(t, scale) {
    if (!t || typeof t !== "object")
        return null
    const x = Number(t.x) * scale, y = Number(t.y) * scale
    const w = Number(t.w !== undefined ? t.w : t.width) * scale, h = Number(t.h !== undefined ? t.h : t.height) * scale
    if (![x, y, w, h].every(isFinite))
        return null
    const left = clamp(x, 0, 1), top = clamp(y, 0, 1)
    const c = tile(round(left), round(top), round(clamp(x + w, 0, 1) - left), round(clamp(y + h, 0, 1) - top))
    return c.w >= 0.01 && c.h >= 0.01 ? c : null
}

// Layouts from JSON text: this app's own, Tiling Shell's export (tiles with width and height as
// fractions) or KZones' setting (zones in percent). [] when there is nothing usable in it.
function read(text) {
    let list = []
    try { list = JSON.parse(text) } catch (e) { return [] }
    if (list && !Array.isArray(list))
        list = Array.isArray(list.layouts) ? list.layouts : [list]
    const out = []
    for (const l of list || []) {
        const raw = l && (Array.isArray(l.tiles) ? l.tiles : l.zones)
        if (!Array.isArray(raw))
            continue
        const tiles = raw.map(t => cleanTile(t, Array.isArray(l.tiles) ? 1 : 0.01)).filter(t => t !== null)
        if (tiles.length)
            out.push({ id: typeof l.id === "string" ? l.id : "", name: String(l.name || l.id || ""), tiles: tiles })
    }
    return withIds(out)
}

// Every layout with an id of its own and a name.
function withIds(list) {
    const used = {}
    return list.map((l, i) => {
        let id = l.id, n = i + 1
        while (!id || used[id])
            id = "layout" + n++
        used[id] = true
        return { id: id, name: l.name || "Layout " + (i + 1), tiles: l.tiles }
    })
}

// The saved list; the defaults until the user has one.
function parse(text) {
    const list = text ? read(text) : []
    return list.length ? list : DEFAULTS
}
function write(list) { return JSON.stringify(list) }

// The gap around KZones' zones, which it keeps per layout: the first one's, or -1.
function kzonesGap(text) {
    try {
        const gap = Number(JSON.parse(text)[0].padding)
        return isFinite(gap) ? gap : -1
    } catch (e) { return -1 }
}

// --- Editing. Each returns a new list, or the same one when the change isn't possible.

function added(list, start) { return withIds(list.concat([{ id: "", name: freeName(list, start.name === "Empty" ? "New layout" : start.name), tiles: start.tiles }])) }
function freeName(list, name) {
    let out = name, n = 2
    while (list.some(l => l.name === out))
        out = name + " " + n++
    return out
}
function duplicated(list, i) {
    const copy = { id: "", name: freeName(list, list[i].name), tiles: list[i].tiles }
    return withIds(list.slice(0, i + 1).concat([copy], list.slice(i + 1)))
}
// The last one stays: there is always something to snap to.
function removed(list, i) { return list.length > 1 ? list.filter((l, n) => n !== i) : list }
function moved(list, from, to) {
    if (from === to || to < 0 || to >= list.length)
        return list
    const out = list.slice()
    out.splice(to, 0, out.splice(from, 1)[0])
    return out
}
function changed(list, i, props) { return list.map((l, n) => n === i ? Object.assign({}, l, props) : l) }

// Where a split at the pointer lands: on a half, third or quarter of the tile or a whole 5% of the
// screen when it's near one, unless free.
function splitPoint(t, vertical, at, free) {
    const start = vertical ? t.x : t.y, size = vertical ? t.w : t.h
    if (size < 2 * SMALLEST - SAME)
        return -1
    let v = clamp(at, start + SMALLEST, start + size - SMALLEST)
    if (!free) {
        const stops = [0.5, 1 / 3, 2 / 3, 0.25, 0.75].map(f => start + size * f)
        const near = stops.find(s => Math.abs(s - v) < 0.012)
        const step = Math.round(v * 20) / 20
        v = near !== undefined ? near : clamp(step, start + SMALLEST, start + size - SMALLEST)
    }
    return round(v)
}
// vertical: a vertical line, so two tiles side by side.
function split(tiles, i, vertical, at) {
    const t = tiles[i]
    const inside = vertical ? at - t.x : at - t.y
    const size = vertical ? t.w : t.h
    if (!(inside >= SMALLEST - SAME && size - inside >= SMALLEST - SAME))
        return tiles
    const a = vertical ? tile(t.x, t.y, round(inside), t.h) : tile(t.x, t.y, t.w, round(inside))
    const b = vertical ? tile(round(at), t.y, round(t.w - inside), t.h) : tile(t.x, round(at), t.w, round(t.h - inside))
    return tiles.slice(0, i).concat([a, b], tiles.slice(i + 1))
}

function right(t) { return t.x + t.w }
function bottom(t) { return t.y + t.h }
function same(a, b) { return Math.abs(a - b) <= SAME }

// Takes a tile out and lets the ones along one of its sides grow into the space. Only a side its
// neighbours fill exactly will do; when none is, the tile stays.
function remove(tiles, i) {
    const t = tiles[i]
    const sides = [
        { touch: o => same(right(o), t.x), across: true, grow: o => tile(o.x, o.y, round(right(t) - o.x), o.h) },
        { touch: o => same(o.x, right(t)), across: true, grow: o => tile(t.x, o.y, round(right(o) - t.x), o.h) },
        { touch: o => same(bottom(o), t.y), across: false, grow: o => tile(o.x, o.y, o.w, round(bottom(t) - o.y)) },
        { touch: o => same(o.y, bottom(t)), across: false, grow: o => tile(o.x, t.y, o.w, round(bottom(o) - t.y)) }
    ]
    // The fewest neighbours first: that is most often the split being undone.
    const ways = sides.map(s => {
        const near = tiles.filter((o, n) => n !== i && s.touch(o) && (s.across ? o.y >= t.y - SAME && bottom(o) <= bottom(t) + SAME : o.x >= t.x - SAME && right(o) <= right(t) + SAME))
        const filled = near.reduce((sum, o) => sum + (s.across ? o.h : o.w), 0)
        return { near: near, grow: s.grow, fits: near.length > 0 && Math.abs(filled - (s.across ? t.h : t.w)) <= SAME * near.length }
    }).filter(w => w.fits).sort((a, b) => a.near.length - b.near.length)
    if (!ways.length)
        return tiles
    return tiles.filter((o, n) => n !== i).map(o => ways[0].near.includes(o) ? ways[0].grow(o) : o)
}

// The lines between tiles that can be dragged: { vertical, at, from, to, before, after }, with the
// indexes of the tiles on either side. Tiles further along the same line that aren't connected to
// these make a line of their own, so they stay put.
function edges(tiles) {
    const out = []
    for (const vertical of [true, false]) {
        const start = t => vertical ? t.x : t.y, end = t => vertical ? right(t) : bottom(t)
        const from = t => vertical ? t.y : t.x, to = t => vertical ? bottom(t) : right(t)
        const left = tiles.map((t, i) => i)
        while (left.length) {
            const first = left.shift()
            const at = end(tiles[first])
            const before = [first], after = []
            let grew = true
            const meets = (list, i) => list.some(n => from(tiles[n]) < to(tiles[i]) - SAME && to(tiles[n]) > from(tiles[i]) + SAME)
            while (grew) {
                grew = false
                tiles.forEach((t, i) => {
                    if (same(start(t), at) && !after.includes(i) && meets(before, i)) {
                        after.push(i)
                        grew = true
                    } else if (same(end(t), at) && !before.includes(i) && meets(after, i)) {
                        before.push(i)
                        left.splice(left.indexOf(i), 1)
                        grew = true
                    }
                })
            }
            if (after.length) {
                const all = before.concat(after)
                out.push({ vertical: vertical, at: at, from: Math.min(...all.map(i => from(tiles[i]))), to: Math.max(...all.map(i => to(tiles[i]))), before: before, after: after })
            }
        }
    }
    return out
}
// Moves a line from edges() to `at`, in steps of 1% (whole 5% when near one) unless free.
function dragEdge(tiles, edge, at, free) {
    const start = t => edge.vertical ? t.x : t.y, end = t => edge.vertical ? right(t) : bottom(t)
    const lo = Math.max(...edge.before.map(i => start(tiles[i]))) + SMALLEST
    const hi = Math.min(...edge.after.map(i => end(tiles[i]))) - SMALLEST
    if (lo > hi)
        return tiles
    let v = at
    if (!free) {
        const five = Math.round(v * 20) / 20
        // Line up with another edge, or a whole 5%.
        const others = tiles.map(start).filter(s => !same(s, edge.at) && s > SAME)
        const near = others.concat([five, 1 / 3, 2 / 3]).find(s => Math.abs(s - v) < 0.008)
        v = near !== undefined ? near : Math.round(v * 100) / 100
    }
    v = clamp(v, lo, hi)
    return tiles.map((t, i) => {
        if (edge.before.includes(i))
            return edge.vertical ? tile(t.x, t.y, round(v - t.x), t.h) : tile(t.x, t.y, t.w, round(v - t.y))
        if (edge.after.includes(i))
            return edge.vertical ? tile(round(v), t.y, round(right(t) - v), t.h) : tile(t.x, round(v), t.w, round(bottom(t) - v))
        return t
    })
}
// The same line after its tiles changed.
function edgeAgain(tiles, edge) { return edges(tiles).find(e => e.vertical === edge.vertical && e.before.includes(edge.before[0]) && e.after.includes(edge.after[0])) || edge }

// --- On a screen.

// The work area with the room for the island's top bar counted into the gap around the screen, not on
// top of it: a gap wider than the bar leaves the tiles where they'd be without one. area.top is where
// the work area would start without the bar.
function workArea(area, outer) {
    if (area.top === undefined || area.top >= area.y)
        return area
    const y = Math.max(area.top, area.y - outer)
    return { x: area.x, y: y, w: area.w, h: area.h + area.y - y }
}

// Pixels of a tile in an area, with `wanted` pixels kept free around the screen's edge and `inner`
// between tiles. Neighbours share the rounding, so the gap is the same everywhere.
function pixels(t, area, inner, wanted) {
    // A wide gap still leaves windows half of a small screen.
    const outer = Math.min(wanted, Math.floor(Math.min(area.w, area.h) / 4))
    const edge = (v, size) => Math.round(outer + v * (size - 2 * outer))
    const pad = (v, near) => v <= SAME || v >= 1 - SAME ? 0 : near ? Math.floor(inner / 2) : Math.ceil(inner / 2)
    const x0 = edge(t.x, area.w) + pad(t.x, true), x1 = edge(right(t), area.w) - pad(right(t), false)
    const y0 = edge(t.y, area.h) + pad(t.y, true), y1 = edge(bottom(t), area.h) - pad(bottom(t), false)
    return { x: area.x + x0, y: area.y + y0, w: Math.max(1, x1 - x0), h: Math.max(1, y1 - y0) }
}

// The tile under a point given in fractions, or the nearest one. The smallest wins where they overlap.
function at(tiles, fx, fy) {
    let best = -1, bestFar = Infinity, bestSize = Infinity
    tiles.forEach((t, i) => {
        const dx = Math.max(t.x - fx, 0, fx - right(t)), dy = Math.max(t.y - fy, 0, fy - bottom(t))
        const far = dx * dx + dy * dy, size = t.w * t.h
        if (far < bestFar - 1e-9 || (Math.abs(far - bestFar) <= 1e-9 && size < bestSize)) {
            best = i
            bestFar = far
            bestSize = size
        }
    })
    return best
}

// The box around some tiles. While the pointer goes from one layout to the next, the list can still
// be the last one's for a moment, with numbers this one doesn't have.
function bounds(tiles, all) {
    const list = all.filter(i => i < tiles.length)
    if (!list.length)
        return tile(0, 0, 0, 0)
    const x = Math.min(...list.map(i => tiles[i].x)), y = Math.min(...list.map(i => tiles[i].y))
    return tile(x, y, round(Math.max(...list.map(i => right(tiles[i]))) - x), round(Math.max(...list.map(i => bottom(tiles[i]))) - y))
}
// The tiles a window spans from one to another: every one touched by the box around them, until the
// box holds only whole tiles.
function span(tiles, a, b) {
    let list = a === b ? [a] : [a, b]
    if (a === b)
        return list
    for (;;) {
        const box = bounds(tiles, list)
        const more = tiles.map((t, i) => i).filter(i => list.includes(i)
            || (tiles[i].x < right(box) - SAME && right(tiles[i]) > box.x + SAME && tiles[i].y < bottom(box) - SAME && bottom(tiles[i]) > box.y + SAME))
        if (more.length === list.length)
            return more
        list = more
    }
}

// How much of the two rectangles is shared, 0..1.
function overlap(a, b) {
    const w = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x), h = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y)
    if (w <= 0 || h <= 0)
        return 0
    return w * h / (a.w * a.h + b.w * b.h - w * h)
}
function distance(a, b) { return Math.hypot(a.x + a.w / 2 - b.x - b.w / 2, a.y + a.h / 2 - b.y - b.h / 2) }
// Of these rectangles, the one a window fits best: the most in common, else the nearest.
function closest(rects, win) {
    let best = -1
    rects.forEach((r, i) => {
        if (best < 0)
            best = i
        else {
            const d = overlap(r, win) - overlap(rects[best], win)
            if (d > 1e-6 || (Math.abs(d) <= 1e-6 && distance(r, win) < distance(rects[best], win)))
                best = i
        }
    })
    return best
}
// The tile a window sits in, or -1 when it isn't in one.
function holding(rects, win) {
    const i = closest(rects, win)
    return i >= 0 && overlap(rects[i], win) > 0.75 ? i : -1
}
// The next tile from a window in a direction ("left", "right", "up", "down"), -1 when there is none.
// A window that isn't in a tile goes into the one it fits best first.
function towards(rects, win, direction) {
    const here = holding(rects, win)
    if (here < 0)
        return closest(rects, win)
    const from = rects[here]
    const along = direction === "left" || direction === "right"
    const sign = direction === "right" || direction === "down" ? 1 : -1
    let best = -1, bestCost = Infinity
    rects.forEach((r, i) => {
        if (i === here)
            return
        const ahead = sign * (along ? r.x + r.w / 2 - from.x - from.w / 2 : r.y + r.h / 2 - from.y - from.h / 2)
        const shared = along ? Math.min(r.y + r.h, from.y + from.h) - Math.max(r.y, from.y) : Math.min(r.x + r.w, from.x + from.w) - Math.max(r.x, from.x)
        if (ahead <= 1 || shared <= 1)
            return
        // The nearest one, and of those beside each other the one level with this window's middle.
        const aside = along ? Math.abs(r.y + r.h / 2 - win.y - win.h / 2) : Math.abs(r.x + r.w / 2 - win.x - win.w / 2)
        if (ahead + aside / 100 < bestCost) {
            best = i
            bestCost = ahead + aside / 100
        }
    })
    return best
}
// A tile for every window, top one first: the free tile it fits best, or any once all are taken.
function arrange(rects, windows) {
    const free = rects.map((r, i) => i)
    return windows.map(w => {
        const from = free.length ? free : rects.map((r, i) => i)
        const i = from[closest(from.map(n => rects[n]), w)]
        if (free.length)
            free.splice(free.indexOf(i), 1)
        return i
    })
}

// --- The choices in the island.

const PAD = 16
const SPACE = 12
// How the small layouts sit in the island: { w, h, cards: [{ x, y, w, h }] }. thumb is one's width,
// aspect the screen's width over its height, most the widest the island may get.
function grid(count, thumb, aspect, most) {
    const h = Math.round(thumb / clamp(aspect, 0.5, 3))
    const fit = Math.max(1, Math.floor((most - 2 * PAD + SPACE) / (thumb + SPACE)))
    // Rows of about the same length look better than a full one and a leftover.
    const rows = Math.ceil(count / fit)
    const columns = Math.ceil(count / rows)
    const cards = []
    for (let i = 0; i < count; ++i) {
        const row = Math.floor(i / columns)
        const inRow = Math.min(columns, count - row * columns)
        const indent = (columns - inRow) * (thumb + SPACE) / 2
        cards.push({ x: PAD + indent + (i % columns) * (thumb + SPACE), y: PAD + row * (h + SPACE), w: thumb, h: h })
    }
    return { w: 2 * PAD + columns * (thumb + SPACE) - SPACE, h: 2 * PAD + rows * (h + SPACE) - SPACE, cards: cards }
}
// The same, going down in rows when they don't fit side by side; the drawings only get smaller when
// the rows would be taller than `high`.
function gridWithin(count, thumb, aspect, most, high) {
    let g = grid(count, thumb, aspect, most)
    for (let t = thumb; g.h > high && t > 60; )
        g = grid(count, t -= 6, aspect, most)
    return g
}
// The layout and tile under a point in that grid, { layout: -1, tile: -1 } between them. Half the
// space around a card counts as part of it.
function pick(grid, layouts, x, y) {
    for (let i = 0; i < grid.cards.length && i < layouts.length; ++i) {
        const c = grid.cards[i]
        if (x < c.x - SPACE / 2 || x > c.x + c.w + SPACE / 2 || y < c.y - SPACE / 2 || y > c.y + c.h + SPACE / 2)
            continue
        return { layout: i, tile: at(layouts[i].tiles, (x - c.x) / c.w, (y - c.y) / c.h) }
    }
    return { layout: -1, tile: -1 }
}
