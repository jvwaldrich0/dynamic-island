.pragma library
// The search's list and how the keys move through it.

// Sums and conversions: the title is what was asked for, not something to open.
const ANSWERS = ["calculator", "unitconverter"]
function isAnswer(result) { return ANSWERS.includes(result.runner) }

// Looking the words up on the web, which KRunner offers for anything. A shortcut typed on purpose
// ("gh:island") is a result like any other.
function onlyWeb(results, query) {
    return !/^\s*\w+:/.test(query) && results.every(r => r.runner === "krunner_webshortcuts")
}
// Apps and settings: opening these is what the search is for, so they go before Claude.
function opens(result) { return ["krunner_services", "krunner_systemsettings"].includes(result.runner) }
// So does anything whose name is what was typed; an app that only fits loosely doesn't (AppSearch.results).
function leads(result) { return result.near !== undefined ? result.near : opens(result) }
// Whether asking Claude is offered: for anything but a sum or a shortcut typed on purpose. With only
// the web found, not until the search is over, since most searches find more a moment later.
function offersAsk(query, results, over) {
    if (query.trim().length < 2 || /^\s*\w+:/.test(query) || results.some(isAnswer))
        return false
    return over || !onlyWeb(results, query)
}
// The list with it: what leads, then Claude, then all the rest.
function withAsk(results, ask, most, alone) {
    const list = rows(results.filter(leads).concat(results.filter(r => !leads(r))), most, alone)
    let at = list.map(r => !!r.result && leads(r.result)).lastIndexOf(true) + 1
    // Not between those of one kind.
    while (at > 0 && list[at] && list[at].result)
        ++at
    return list.slice(0, at).concat([{ result: ask }], list.slice(at))
}
function question(text) { return { key: "ask", runner: "ask", title: text.trim(), subtitle: "Ask Claude", category: "", icon: "", actions: [] } }

// Results by kind, in the order their first one came: [{ header }, { result }, ...]. One kind alone
// has no header and may be longer.
function rows(results, most, alone) {
    const kinds = []
    for (const r of results) {
        let kind = kinds.find(k => k.name === r.category)
        if (!kind)
            kinds.push(kind = { name: r.category, results: [] })
        kind.results.push(r)
    }
    const out = []
    for (const kind of kinds) {
        if (kinds.length > 1)
            out.push({ header: kind.name })
        for (const r of kind.results.slice(0, kinds.length > 1 ? most : alone))
            out.push({ result: r })
    }
    return out
}

// Why files may be missing, below results that are none of them what was typed.
function withNote(rows, note, results) { return note && rows.length && !results.some(leads) ? rows.concat([{ note: note }]) : rows }

function height(row) { return row.header !== undefined || row.note !== undefined ? 26 : isAnswer(row.result) || row.result.runner === "ask" ? 60 : 46 }

// The next row that can be picked, going round at the ends; -1 with none.
function next(rows, from, dir) {
    for (let step = 1; step <= rows.length; ++step) {
        const i = ((from + dir * step) % rows.length + rows.length) % rows.length
        if (rows[i].result)
            return i
    }
    return -1
}
function first(rows) { return next(rows, -1, 1) }
// Where a result is now, after the list changed.
function find(rows, key) { return rows.findIndex(r => r.result && r.result.key === key) }

// Tab goes through a row's actions before the next row. -1 is the row itself.
function nextStop(rows, at, action, dir) {
    if (at < 0)
        return { at: first(rows), action: -1 }
    const count = i => rows[i].result.actions.length
    const to = action + dir
    if (to >= -1 && to < count(at))
        return { at: at, action: to }
    const row = next(rows, at, dir)
    return { at: row, action: dir > 0 ? -1 : count(row) - 1 }
}

// The grid of apps: left and right go on to the next line, up and down stay in it. Below it, a list of `more`.
function gridMove(count, columns, at, dx, dy, more = 0) {
    const all = count + more
    if (all === 0)
        return -1
    if (dx !== 0)
        return (at + dx + all) % all
    if (at >= count && (at + dy >= count || count === 0))
        return Math.max(0, Math.min(all - 1, at + dy))
    if (at >= count)
        return Math.floor((count - 1) / columns) * columns
    const to = at + dy * columns
    return to >= count && more ? count : to < 0 || to >= count ? at : to
}
