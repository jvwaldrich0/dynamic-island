.pragma library
// Finding shortcuts by what they do, whose they are and their keys.

// The island's own that aren't global, and so can't be changed: { app, name, texts }.
const FIXED = [
    ["Island: the open panel", [["Switch to one of the tabs", "1", "9"], ["Go to the next tab", "Tab"], ["Play or pause", "Space"], ["Go 5 seconds back or ahead", "Left", "Right"], ["Close the panel", "Esc"]]],
    ["Island: the search", [["Open the picked one", "Return"], ["Go through what else it can do", "Tab"], ["Move through the results", "Up", "Down"], ["Close the search", "Esc"]]]
].reduce((all, [app, list]) => all.concat(list.map(([name, ...keys]) =>
    ({ id: "fixed\n" + app + "\n" + name, app: app, component: app, icon: "lu.waldrich.Island", name: name, keys: keys, texts: keys, defaults: "", changed: false, fixed: true }))), [])

const MODIFIERS = { meta: "meta", super: "meta", win: "meta", windows: "meta", ctrl: "ctrl", control: "ctrl", alt: "alt", shift: "shift" }
const NAMES = { escape: "esc", enter: "return", delete: "del", insert: "ins", pageup: "pgup", pagedown: "pgdown", spacebar: "space", printscreen: "print" }

function plain(text) { return text.normalize("NFKD").replace(/[\u0300-\u036f]/g, "").toLowerCase() }

// "Super + shift+ e" as { mods: "meta shift", key: "e" }; key is "" while only modifiers are there.
function parts(text) {
    // A plus at the end is the key itself, when another joins it.
    const joined = plain(text).replace(/\s*\+\s*/g, "+").trim().replace(/(^|\+)\+$/, "$1plus")
    const mods = []
    let key = ""
    for (const one of joined.split("+")) {
        if (MODIFIERS[one])
            mods.push(MODIFIERS[one])
        else if (one)
            key = NAMES[one.replace(/\s/g, "")] || one
    }
    return { mods: Array.from(new Set(mods)).sort().join(" "), key: key }
}
// How well keys fit the ones searched for: 0 the same, 1 so far, -1 not.
function fits(keys, want) {
    const have = parts(keys)
    if (have.mods === want.mods && have.key === want.key)
        return 0
    const all = have.mods.split(" ")
    return want.mods.split(" ").every(m => !m || all.includes(m)) && have.key.startsWith(want.key) && (want.key || want.mods) ? 1 : -1
}
function isKeys(query) { return /\S\s*\+/.test(query) || !!MODIFIERS[plain(query).trim()] || /^f\d{1,2}$/i.test(query.trim()) }

// The ones that fit, best apps first, as [{ header, icon }, { row }, ...].
function find(rows, query) {
    const text = plain(query).trim(), words = text.split(/\s+/).filter(w => w), want = isKeys(query) ? parts(query) : null
    const groups = []
    for (const row of rows) {
        let score = 0
        if (text) {
            const byKeys = want ? row.keys.map(k => fits(k, want)).filter(s => s >= 0) : []
            const all = plain(row.name + " " + row.app + " " + row.keys.join(" "))
            score = byKeys.length ? Math.min(...byKeys) : words.every(w => all.includes(w)) ? 2 : -1
        }
        if (score < 0)
            continue
        let group = groups.find(g => g.component === row.component)
        if (!group)
            groups.push(group = { component: row.component, app: row.app, icon: row.icon, best: 9, rows: [] })
        group.best = Math.min(group.best, score)
        group.rows.push({ score: score, row: row })
    }
    const out = []
    for (const group of groups.map((g, i) => [g, i]).sort((a, b) => a[0].best - b[0].best || a[1] - b[1]).map(g => g[0])) {
        out.push({ header: group.app, icon: group.icon })
        for (const one of group.rows.map((r, i) => [r, i]).sort((a, b) => a[0].score - b[0].score || a[1] - b[1]).map(r => r[0]))
            out.push({ row: one.row })
    }
    return out
}

// The next one that can be picked, stopping at the ends; the same one with none.
function next(list, from, dir, steps = 1) {
    let at = from
    for (let i = from + dir; i >= 0 && i < list.length && steps > 0; i += dir)
        if (list[i].row) {
            at = i
            --steps
        }
    return at
}
function first(list) { return list.findIndex(r => r.row) }

// What Tab goes through in a row: its keys, then adding, then the default. The row itself is -1.
function stops(row) {
    if (!row || row.fixed)
        return []
    return row.keys.map((k, i) => ({ what: "keys", index: i })).concat(row.keys.length ? [{ what: "add", index: -1 }] : [], row.changed ? [{ what: "reset", index: -1 }] : [])
}
