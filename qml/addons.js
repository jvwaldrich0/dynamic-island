.pragma library
.import "logic.js" as L

// The addons: small blocks beside the island. Each has an id, the side it starts on and options of
// its own. A new one needs an entry here, a component in AddonChip.qml and, if it has options, a
// row in AddonsSettings.qml.
const CATALOG = [
    // It started with Claude alone, and keeps that id for the settings already saved.
    { id: "claude", name: "AI usage: Claude and Codex", side: "left", options: { limit: "session", remaining: false, hidden: [], order: [] } },
    { id: "date", name: "Date, time and weather", side: "left", options: { format: "short", clock: true, weather: true } },
    { id: "weather", name: "Weather", side: "right", options: { city: false } },
    { id: "system", name: "Processor, memory, heat and network", side: "right", options: { cpu: true, memory: true, heat: true, clock: false, disk: false, network: true, uptime: false } },
    { id: "gpu", name: "NVIDIA graphics", side: "right", options: { use: true, heat: true, memory: false, power: false, clock: false } },
    { id: "battery", name: "Battery", side: "right", options: { percent: true } },
    { id: "tray", name: "System tray", side: "right", options: { size: 18, passive: false, hidden: [] } },
    { id: "music", name: "Music and lyrics", side: "left", options: { cover: true, artist: true, lyrics: true, buttons: true, bars: false, width: 220 } },
    { id: "menu", name: "Global menu", side: "left", options: { icon: true, name: true, width: 420 } },
    // Empty texts take the system account's name and picture.
    { id: "profile", name: "Profile", side: "right", options: { photo: true, name: true, nick: false, shownName: "", nickname: "", note: "", picture: "" } },
    { id: "session", name: "Session: lock, log out, turn off", side: "right", options: { hidden: ["hibernate"], confirm: true } },
    // The panel's other tabs: an icon with a number beside it (info), and the tab itself in the popup.
    { id: "timer", name: "Timer", icon: "chronometer", side: "right", options: { info: true } },
    { id: "mixer", name: "Sound mixer", icon: "audio-volume-high-symbolic", side: "right", options: { info: true } },
    { id: "notifications", name: "Notifications", icon: "notifications", side: "right", options: { info: true } },
    { id: "todo", name: "To-Do", icon: "view-list-symbolic", side: "right", options: { info: true } },
    { id: "vault", name: "Passwords: Waldrich KeePass", icon: "password-copy-symbolic", side: "right", options: {} },
    { id: "clipboard", name: "Clipboard history", icon: "edit-paste-symbolic", side: "right", options: {} },
    { id: "notes", name: "Notes", icon: "document-edit-symbolic", side: "right", options: {} },
    { id: "shelf", name: "Shelf", icon: "folder-download-symbolic", side: "right", options: { info: true } },
    { id: "links", name: "Quick links", icon: "link-symbolic", side: "right", options: {} },
    // What the island shows on its pill too; there while something runs.
    { id: "jobs", name: "Downloads, copies and archives", icon: "download-symbolic", side: "right", options: {} },
    // There while something that failed wasn't looked at yet.
    { id: "failures", name: "Failed services: Waldrich Logs", icon: "script-error-symbolic", side: "right", options: {} },
    { id: "store", name: "Updates: Waldrich Store", icon: "system-software-update-symbolic", side: "right", options: {} },
    { id: "backup", name: "Last backup: Waldrich Backup", icon: "backup-symbolic", side: "right", options: {} },
    { id: "firewall", name: "Firewall: Waldrich Firewall", icon: "security-high-symbolic", side: "right", options: {} },
    { id: "games", name: "Games: Waldrich Games", icon: "input-gamepad-symbolic", side: "right", options: {} },
    { id: "disks", name: "Free space: Waldrich Cleaner", icon: "drive-harddisk-symbolic", side: "right", options: {} },
    // The island's own search box.
    { id: "search", name: "Search", icon: "search-symbolic", side: "right", options: {} },
    { id: "color", name: "Colour picker", icon: "color-picker-symbolic", side: "right", options: {} },
    { id: "rosary", name: "Rosary", icon: "qrc:/data/rosary.svg", side: "right", options: {} },
    { id: "updates", name: "Updates", icon: "system-software-update", side: "right", options: { info: true } },
    { id: "hours", name: "Liturgy of the Hours", side: "right", options: {} },
    { id: "desktops", name: "Virtual desktops", side: "left", options: { style: "dots" } },
    // device is the id of the one the block shows, or "" for whichever is in reach.
    { id: "phone", name: "KDE Connect", side: "right", options: { percent: true, device: "" } },
    // items are K.item's of market.js; news is a key of K.NEWS, or "off". Their keys are kept apart, in the prices group.
    { id: "prices", name: "Market prices", side: "right", options: { items: [{ kind: "crypto", symbol: "BTC" }], currency: "USD", news: "en", rotate: true, change: true, icon: true, name: true } },
    // always: also with nothing connected, to connect something from it.
    { id: "bluetooth", name: "Bluetooth", side: "right", options: { always: true, percent: true, name: false } },
    { id: "network", name: "Network: Wi-Fi, cable, VPN and proxy", side: "right", options: { name: false, vpn: true } },
    { id: "brightness", name: "Screen brightness", side: "right", options: { percent: true } },
    { id: "nightlight", name: "Night Light", side: "right", options: { percent: true } },
    // They open a sidebar (sidebar.js), and are there while it's turned on.
    { id: "sidebarLeft", name: "Left sidebar", icon: "sidebar-expand-left-symbolic", side: "left", options: {} },
    { id: "sidebarRight", name: "Right sidebar", icon: "sidebar-expand-right-symbolic", side: "right", options: {} }
]

// What a click opens below the block: { kind, w, h }, or null. The kinds are AddonPopup's own cards
// and, for the rest, the panel's tabs. w and h are 0 for a card as big as what's in it.
// pad and corner are for one with other than the usual space around it and corners.
const POPUPS = {
    date: { kind: "agenda", w: 550, h: 0 }, weather: { kind: "agenda", w: 550, h: 0 },
    system: { kind: "system", w: 824, h: 334 }, battery: { kind: "system", w: 824, h: 334 },
    gpu: { kind: "gpu", w: 300, h: 0 }, profile: { kind: "profile", w: 280, h: 0 }, session: { kind: "session", w: 230, h: 0 },
    music: { kind: "music", w: 824, h: 334, fixed: true }, timer: { kind: "timer", w: 620, h: 334, fixed: true }, mixer: { kind: "mixer", w: 824, h: 334 },
    notifications: { kind: "notifications", w: 520, h: 334 }, todo: { kind: "todo", w: 420, h: 334 }, vault: { kind: "vault", w: 420, h: 334 },
    clipboard: { kind: "clipboard", w: 620, h: 334 }, notes: { kind: "notes", w: 720, h: 334 }, shelf: { kind: "shelf", w: 520, h: 260 },
    links: { kind: "links", w: 520, h: 260 }, color: { kind: "color", w: 620, h: 300, fixed: true }, rosary: { kind: "rosary", w: 760, h: 334 },
    updates: { kind: "updates", w: 520, h: 334 }, menu: { kind: "menu", w: 0, h: 0, pad: 6, corner: 14 },
    hours: { kind: "hours", w: 220, h: 0 }, phone: { kind: "phone", w: 300, h: 0 },
    prices: { kind: "prices", w: 330, h: 0 }, bluetooth: { kind: "bluetooth", w: 280, h: 0 },
    network: { kind: "network", w: 640, h: 334 },
    jobs: { kind: "jobs", w: 320, h: 0 }, failures: { kind: "failures", w: 340, h: 0 }, disks: { kind: "disks", w: 300, h: 0 }, store: { kind: "store", w: 280, h: 0 }, backup: { kind: "backup", w: 280, h: 0 }, games: { kind: "games", w: 290, h: 0 }, firewall: { kind: "firewall", w: 300, h: 0 },
    brightness: { kind: "brightness", w: 300, h: 0 }, nightlight: { kind: "nightlight", w: 300, h: 0 }
}
function popup(id) { return POPUPS[id] || null }
// How much taller the tallest popup gets, for the window to have room for it.
function extraHeight(stretch) { return Math.round(334 * (stretch - 1)) }
// A tab's height in its popup: stretched, but never past the room there is below the blocks. A fixed
// one shows all it has already, and would only get empty space.
function popupHeight(plan, stretch, room) { return plan.fixed ? plan.h : Math.max(plan.h, Math.min(Math.round(plan.h * stretch), room)) }
const OWN_CARDS = ["agenda", "gpu", "profile", "session", "menu", "hours", "phone", "prices", "bluetooth", "jobs", "failures", "disks", "store", "backup", "games", "firewall", "brightness", "nightlight"]
// The disk that matters most: the one with the worst level, and of those the fullest. What is plugged in counts only when it runs short.
function fullestDisk(disks) {
    const left = disk => disk.free / Math.max(1, disk.size)
    return disks.filter(d => !d.readOnly && (d.level > 0 || !d.removable)).sort((a, b) => b.level - a.level || left(a) - left(b))[0] || null
}
// "3 packages\n1 Flatpak app", or nothing.
function waiting(state) {
    const some = (n, one, many) => n > 0 ? [n + " " + (n === 1 ? one : many)] : []
    return [...some(state.packages, "package of the system", "packages of the system"), ...some(state.apps, "Flatpak app", "Flatpak apps"),
            ...some(state.firmware, "device with new firmware", "devices with new firmware")].join("\n")
}
function diskColor(level) { return level > 1 ? "#ff453a" : "#ff9f0a" }
function isTab(kind) { return !OWN_CARDS.includes(kind) }

// The Session popup's choices, of the ones this computer has: { key, label, icon, asks }. asks is the
// question before the ones that close everything.
const ACTIONS = [
    { key: "lock", label: "Lock", icon: "system-lock-screen" },
    { key: "sleep", label: "Sleep", icon: "system-suspend" },
    { key: "hibernate", label: "Hibernate", icon: "system-suspend-hibernate" },
    { key: "switch", label: "Log in as someone else", icon: "system-switch-user" },
    { key: "logout", label: "Log out", icon: "system-log-out", asks: "Log out now?" },
    { key: "restart", label: "Restart", icon: "system-reboot", asks: "Restart now?" },
    { key: "shutdown", label: "Shut down", icon: "system-shutdown", asks: "Shut down now?" }
]
function sessionActions(can, options) {
    return ACTIONS.filter(a => can.includes(a.key) && !options.hidden.includes(a.key))
        .map(a => ({ key: a.key, label: a.label, icon: a.icon, asks: options.confirm && a.asks || "" }))
}

// --- Global menu ---

// What the block shows, of { id, text, enabled }: the app ("app"), then its menus, and "more" for the
// ones past the width chosen in Settings. measure gives a title's own width.
function menuTitles(app, options, measure) {
    if (!app)
        return []
    const size = t => measure(t) + 16
    const first = options.icon || options.name ? [{ id: "app", text: options.name ? app.name : "", enabled: true }] : []
    const menus = (app.menus || []).filter(m => !m.separator).map(m => ({ id: String(m.id), text: m.text, enabled: m.enabled }))
    // An app without menus still has its name, for what its window can do.
    if (!menus.length)
        return first.length ? first : [{ id: "app", text: app.name, enabled: true }]
    const more = { id: "more", text: "»", enabled: true }
    let used = first.reduce((sum, t) => sum + size(t) + (options.icon ? 16 : 0), 0)
    const widths = menus.map(size)
    const total = widths.reduce((a, b) => a + b, used)
    if (total <= options.width)
        return first.concat(menus)
    const out = []
    for (let i = 0; i < menus.length && used + widths[i] + size(more) <= options.width; ++i) {
        out.push(menus[i])
        used += widths[i]
    }
    return first.concat(out, [more])
}
// The menus behind "more", as entries that open.
function moreMenus(menus, titles) {
    return menus.filter(m => !m.separator && !titles.some(t => t.id === String(m.id))).map(m => Object.assign({}, m, { submenu: true }))
}
// The menu under the app's name: what can be done with its window.
function windowEntries(can) {
    const entry = (id, text) => ({ id: id, text: text, enabled: true, separator: false, submenu: false, toggle: "", on: false, icon: "", shortcut: "" })
    const top = can.fresh ? [entry("new", "New window")] : []
    const middle = [can.minimize && entry("minimize", "Minimise"), can.maximize && entry("maximize", can.maximized ? "Restore" : "Maximise"),
                    can.fullScreen && entry("fullscreen", "Full screen")].filter(e => e)
    const end = can.close ? [entry("close", "Close")] : []
    return [top, middle, end].filter(g => g.length).reduce((all, g) => all.length ? all.concat([{ id: -1, separator: true }], g) : g, [])
}

function share(part, whole) { return part >= 0 && whole > 0 ? Math.round(100 * part / whole) : -1 }

// Whether the panel has this tab now: some come and go with their own setting.
function tabThere(id, island) {
    if (!island)
        return false
    if (id === "rosary")
        return !!island.rosary
    if (id === "notifications")
        return !!island.history && island.history.settings.save === true
    if (id === "updates")
        return island.updates > 0
    if (id === "vault")
        return !!island.vault && island.vault.available
    return true
}
// The number beside a tab's icon, or "".
function tabInfo(id, island) {
    if (!island)
        return ""
    const count = n => n > 0 ? String(n) : ""
    if (id === "timer" && island.timer && island.timer.rings && island.timer.rings.length)
        return "Ringing"
    if (id === "timer")
        return island.timerActive ? L.formatTime((island.timer.paused ? island.timer.pausedRemainingMs : island.timer.remainingMs) * 1000) : ""
    if (id === "mixer") {
        const out = island.sound ? island.sound.defaultOutput : null
        return out ? (out.muted ? "Muted" : Math.round(out.volume / 655.36) + "%") : ""
    }
    if (id === "notifications")
        return count(island.newNotifications)
    if (id === "todo")
        return island.todos ? count(island.todos.items.filter(t => !t.done).length) : ""
    if (id === "shelf")
        return count(island.shelf.length)
    if (id === "updates")
        return count(island.updates)
    return ""
}

// The Profile addon's texts: the user's own, or the system account's.
function profile(options, session) {
    const s = session || { realName: "", userName: "", hostName: "", picture: "" }
    const nick = options.nickname.trim().replace(/^@/, "")
    return {
        name: options.shownName.trim() || s.realName, nick: nick ? "@" + nick : "", note: options.note.trim(),
        picture: options.picture || s.picture, account: s.userName && s.hostName ? s.userName + "@" + s.hostName : s.userName
    }
}

function entry(id) { return CATALOG.find(c => c.id === id) }
function name(id) { return entry(id).name }

// The saved list, in order: { id, on, side, options }. Addons this version doesn't know are left
// out, and ones the list doesn't have yet come at the end, switched off.
function parse(text) {
    let saved = []
    try { saved = JSON.parse(text) } catch (e) {}
    if (!Array.isArray(saved))
        saved = []
    const out = []
    for (const s of saved.concat(CATALOG.map(c => ({ id: c.id })))) {
        const c = s && entry(s.id)
        if (!c || out.some(o => o.id === s.id))
            continue
        out.push({ id: s.id, on: s.on === true, side: s.side === "left" || s.side === "right" ? s.side : c.side, joined: s.joined === true, options: withDefaults(s.options, c.options) })
    }
    return out
}

// The saved options, with the default for a missing one or one of another kind.
function withDefaults(saved, defaults) {
    const options = {}
    for (const key in defaults) {
        const own = saved ? saved[key] : undefined
        const same = typeof own === typeof defaults[key] && Array.isArray(own) === Array.isArray(defaults[key])
        options[key] = same && own !== null ? own : defaults[key]
    }
    return options
}

function change(list, id, what) { return list.map(a => a.id === id ? Object.assign({}, a, what) : a) }
function setOption(list, id, key, value) {
    return list.map(a => a.id === id ? Object.assign({}, a, { options: Object.assign({}, a.options, { [key]: value }) }) : a)
}
function onSide(list, side) { return list.filter(a => a.side === side) }

// A list with the item at a place swapped with the one that many steps from it.
function swapped(list, at, step) {
    const out = list.slice()
    if (at + step >= 0 && at + step < out.length)
        [out[at], out[at + step]] = [out[at + step], out[at]]
    return out
}

// --- Arranging them in Settings ---

// For the ones without an icon of their own in the catalog.
const ICONS = { claude: "speedometer", date: "view-calendar", weather: "weather-clear", system: "cpu", gpu: "show-gpu-effects", battery: "battery-full",
    tray: "view-list-icons", music: "emblem-music-symbolic", menu: "application-menu", profile: "user-identity", session: "system-shutdown",
    hours: "qrc:/data/cross.svg", desktops: "virtual-desktops", phone: "smartphone", prices: "office-chart-line", bluetooth: "network-bluetooth", network: "qrc:/data/network/wifi-4.svg",
    brightness: "brightness-high-symbolic", nightlight: "redshift-status-on" }
// Those with nothing to set but where they go.
function hasOptions(id) { return Object.keys(entry(id).options).length > 0 || ["hours", "rosary", "sidebarLeft", "sidebarRight"].includes(id) }
function cardIcon(id) { return entry(id).icon || ICONS[id] || "" }
function used(list, side) { return onSide(list, side).filter(a => a.on) }

// The list with an addon put at a place among the ones in use on a side, or out of use for no side.
// Somewhere new it starts with a block of its own.
function place(list, id, side, index) {
    const item = list.find(a => a.id === id)
    if (!side)
        return change(list, id, { on: false })
    if (item.on && item.side === side && used(list, side).indexOf(item) === index)
        return list
    const rest = list.filter(a => a.id !== id)
    const others = used(rest, side)
    const moved = Object.assign({}, item, { on: true, side: side, joined: false })
    const next = others[index]
    const at = next ? rest.indexOf(next) : others.length ? rest.indexOf(others[others.length - 1]) + 1 : rest.length
    return rest.slice(0, at).concat([moved], rest.slice(at))
}

// Where the cards go, for a width: a column for each side, and the ones not in use below in rows.
// room is left between the two, for the options.
// { cards: { id: { x, y, w } }, column (a column's width), middle (where they end), below (where the unused part starts), height }
const CARD = { h: 36, pitch: 44, head: 30, gap: 16 }
function arrange(list, width, room) {
    const column = (width - CARD.gap) / 2
    const cards = {}
    let most = 1
    for (const side of ["left", "right"]) {
        const those = used(list, side)
        most = Math.max(most, those.length)
        those.forEach((a, i) => cards[a.id] = { x: side === "left" ? 0 : column + CARD.gap, y: CARD.head + i * CARD.pitch, w: column })
    }
    const middle = CARD.head + most * CARD.pitch
    const below = middle + 12 + (room > 0 ? room + 12 : 0)
    const across = Math.max(1, Math.floor((width + 8) / 168))
    const w = (width - 8 * (across - 1)) / across
    const unused = list.filter(a => !a.on).sort((a, b) => name(a.id).localeCompare(name(b.id)))
    unused.forEach((a, i) => cards[a.id] = { x: (i % across) * (w + 8), y: below + CARD.head + Math.floor(i / across) * CARD.pitch, w: w })
    return { cards: cards, column: column, middle: middle, below: below, height: below + CARD.head + Math.max(1, Math.ceil(unused.length / across)) * CARD.pitch }
}
// Where a card dropped with its middle at x, y goes: { side ("" for out of use), index }.
function dropAt(list, id, layout, x, y) {
    if (y >= layout.below)
        return { side: "", index: 0 }
    const side = x < layout.column + CARD.gap / 2 ? "left" : "right"
    const others = used(list, side).filter(a => a.id !== id).length
    return { side: side, index: Math.max(0, Math.min(others, Math.round((y - CARD.head - CARD.h / 2) / CARD.pitch))) }
}

// The ids of the switched-on addons on a side, one list per block: all in one, or each on its own
// but for the ones joined to the one before.
function blocks(list, side, joined) {
    const merged = withDate(list, "weather")
    const out = []
    for (const a of onSide(list, side).filter(a => a.on && !(merged && a.id === "weather"))) {
        if (out.length && (joined || a.joined))
            out[out.length - 1].push(a.id)
        else
            out.push([a.id])
    }
    return out
}

// Whether the date's block shows the "clock" or the "weather" too. What it shows, the island and the
// weather's own block leave out.
function withDate(list, part) { return list.some(a => a.id === "date" && a.on && a.options[part] === true) }

function isOn(list, id) { return list.some(a => a.id === id && a.on) }

// The room a side has for its blocks, from the island (its curves and the distance to it left out)
// to the screen's edge, or the other way round.
function margins(o) {
    const outer = (o.place === "edges" ? o.gap : 0) + o.ear
    const inner = (o.place === "edges" ? 4 : o.gap) + 2 * o.ear
    return outer + inner
}
function room(o) { return (o.side === "left" ? o.islandX : o.screen - o.islandX - o.islandWidth) - margins(o) }
// What a side takes from the screen for the blocks that fit beside an island this wide in the middle:
// up to there the island can grow without folding any of them.
function taken(widths, spacing, o, islandWidth, fromRight) {
    const available = (o.screen - islandWidth) / 2 - margins(o)
    const used = available - fitting(widths, spacing, available, fromRight).spare
    return used > 0 ? used + margins(o) : 0
}
// Where a side's row of blocks starts, for its current width.
function rowX(o) {
    if (o.place === "edges")
        return o.side === "left" ? o.gap + o.ear : o.screen - o.gap - o.ear - o.width
    return o.side === "left" ? o.islandX - o.gap - 2 * o.ear - o.width : o.islandX + o.islandWidth + o.gap + 2 * o.ear
}
// Where each block starts in its row, and the row's width. Folded and empty blocks are 0 wide.
function starts(widths, spacing) {
    const xs = []
    let x = 0
    for (const w of widths) {
        xs.push(x)
        x += w > 0 ? w + spacing : 0
    }
    return { xs: xs, width: Math.max(0, x - spacing) }
}
// Which blocks fit, given their widths from left to right: the ones furthest from where the side
// starts (the island, or the screen's corner) go first. spare is what's left for one to open out.
function fitting(widths, spacing, available, fromRight) {
    const fits = widths.map(() => false)
    let used = 0
    const order = widths.map((_, i) => i)
    if (fromRight)
        order.reverse()
    for (const i of order) {
        // An empty block takes no room.
        const need = widths[i] ? widths[i] + (used > 0 ? spacing : 0) : 0
        if (used + need > available)
            break
        fits[i] = true
        used += need
    }
    return { fits: fits, spare: Math.max(0, available - used) }
}

// Electron apps all call their icon the same, so those go by their title.
function trayId(item) { return /^chrome_status_icon/.test(item.id) ? item.title || item.id : item.id || item.title }
function trayName(item) { return /^chrome_status_icon/.test(item.title || "") ? "Unnamed app" : item.title || item.id }
function trayShown(items, options) {
    return items.filter(i => (options.passive || i.status !== "Passive") && !options.hidden.includes(trayId(i)))
}

// --- AI usage ---

// Every account of every assistant, in the order chosen; new ones come last. An assistant is an
// object with { assistant, name, tint, available, accounts, refresh() }, like ClaudeUsage: one more
// only has to join the list in Main.qml. Each account is as its source gives it, plus the key it
// goes by in the options, its assistant's name and its colour.
function allAccounts(assistants, options) {
    const out = []
    for (const s of assistants)
        for (const a of s.accounts)
            out.push(Object.assign({}, a, { key: s.assistant === "claude" ? a.id : s.assistant + ":" + a.id, from: s.name, tint: s.tint }))
    const place = a => options.order.includes(a.key) ? options.order.indexOf(a.key) : options.order.length + out.indexOf(a)
    return out.slice().sort((a, b) => place(a) - place(b))
}
function usageAccounts(assistants, options) { return allAccounts(assistants, options).filter(a => !options.hidden.includes(a.key)) }
// What the block says before there are any.
function usageMissing(assistants) {
    const there = assistants.find(s => s.available)
    return there ? there.name : "No Claude widget"
}
// The limits the block shows for an account. Some Codex plans have neither a session nor a week, so
// theirs is the first they have.
function shownLimits(account, which) {
    const all = account.limits || []
    if (all.length && all.every(l => l.key === "window"))
        return all.slice(0, 1)
    return all.filter(l => which === "both" ? l.key === "session" || l.key === "weekly" : l.key === which)
}
function limitName(limit) {
    if (limit.key === "window") {
        const days = limit.minutes / 1440
        return days >= 28 && days <= 31 ? "Month" : days >= 1 ? Math.round(days) + " days" : Math.round(limit.minutes / 60) + " hours"
    }
    const name = limit.key === "session" ? "Session" : limit.key === "weekly" ? "Week" : limit.key === "extra" ? "Extra usage" : limit.model || limit.key
    // A model with both a session and a week of its own.
    return limit.key === "model" && limit.minutes >= 1440 ? name + ", week" : name
}
// How old a reading is, for the assistants that only tell when they're used.
function readText(seconds, nowMs) { return seconds > 0 ? "Last used " + L.agoText(seconds * 1000, nowMs) : "" }

// --- KDE Connect ---

const PHONE_ACTIONS = [{ key: "ring", label: "Ring" }, { key: "clipboard", label: "Send clipboard" }, { key: "file", label: "Send a file…" }]
function phoneIcon(type) {
    return ({ phone: "smartphone-symbolic", tablet: "tablet-symbolic", desktop: "computer-symbolic", laptop: "computer-laptop-symbolic", tv: "video-television-symbolic" })[type] || "smartphone-symbolic"
}
function phoneState(device) {
    return !device.reachable ? "Out of reach" : device.battery < 0 ? "" : device.battery + "%" + (device.charging ? ", charging" : "")
}
// The device the block shows, or null: the one chosen, else the first in reach, one with a battery if there is.
function phoneShown(devices, options) {
    const near = devices.filter(d => d.reachable)
    if (devices.some(d => d.id === options.device))
        return near.find(d => d.id === options.device) || null
    return near.find(d => d.battery >= 0) || near[0] || null
}
// Why the block isn't there, or "".
function phoneMissing(source, options) {
    if (!source || !source.enabled || phoneShown(source.devices, options))
        return ""
    if (!source.available)
        return "It needs KDE Connect, which isn't installed."
    const chosen = source.devices.find(d => d.id === options.device)
    return !source.devices.length ? "No device is paired. Pair one in System Settings → KDE Connect."
        : (chosen ? chosen.name + " isn't" : "None of your devices is") + " in reach. The block comes back when it is."
}

// --- Bluetooth ---

// What the block shows of BluetoothWatcher, or null for nothing: { icon, name, battery (-1 unknown),
// more (how many others are connected), dim }. It's the connected device with the least battery.
function bluetoothShown(source, options) {
    if (!source || !source.available)
        return null
    const near = source.paired.filter(d => d.connected)
    if (!source.powered || !near.length)
        return options.always ? { icon: source.powered ? "network-bluetooth" : "network-bluetooth-inactive", name: "", battery: -1, more: 0, dim: true } : null
    const told = near.filter(d => d.battery >= 0)
    const d = told.length ? told.reduce((a, b) => b.battery < a.battery ? b : a) : near[0]
    return { icon: d.icon, name: d.name, battery: d.battery, more: near.length - 1, dim: false }
}
function bluetoothState(device) {
    return device.busy ? (device.connected ? "Disconnecting…" : "Connecting…") : device.failed ? "Couldn't connect"
        : !device.connected ? "" : device.battery >= 0 ? device.battery + "%" : "Connected"
}
// A device the search found.
function nearbyState(device, hovered) {
    return device.busy ? (hovered ? "Cancel" : "Pairing…") : device.failed ? "Couldn't pair" : hovered ? "Pair" : ""
}
// What pairing needs from the user, from BluetoothWatcher's prompt.
function pairingText(prompt) {
    const name = prompt.name || "the device"
    switch (prompt.kind) {
    case "confirm": return "Does " + name + " show this same code?"
    case "show": return "Type this code on " + name + ", then press Enter there."
    case "passkey": return "Type the number " + name + " shows."
    case "pin": return "Type the PIN for " + name + ". It's often 0000 or 1234."
    }
    return ""
}

// --- Network ---

// Our own: icon themes give a coloured disc or another thing altogether for some of these at some sizes.
function networkIcon(name) { return "qrc:/data/network/" + name + ".svg" }
function signalIcon(strength) { return networkIcon("wifi-" + (strength >= 75 ? 4 : strength >= 50 ? 3 : strength >= 25 ? 2 : strength >= 0 ? 1 : 0)) }
// The network, port or VPN that's connected, or null.
function connected(list) { return list.find(n => n.connected) || null }
// What the block shows of NetworkControl, or null for nothing: { icon, name, vpn, dim }.
function networkShown(source) {
    if (!source || !source.available)
        return null
    const vpn = source.vpns.some(v => v.connected)
    if (source.way === "wired")
        return { icon: networkIcon("cable"), name: "Cable", vpn: vpn, dim: false }
    const net = source.way === "wifi" ? connected(source.wifi) : null
    if (net)
        return { icon: signalIcon(net.strength), name: net.name, vpn: vpn, dim: false }
    return { icon: networkIcon(source.hasWifi ? "wifi-off" : "cable-off"), name: "", vpn: vpn, dim: true }
}
// How many devices of the network weren't looked at yet, told by Waldrich Network. 0 without it.
function newDevices(source) { return source && source.neighbours ? source.neighbours.fresh.length : 0 }
// The panel's one button for it all: { icon, on, label, hint }. Without NetworkManager's word, only Wi-Fi on or off is known.
function networkButton(source, wifiOn) {
    const shown = networkShown(source)
    const wifi = wifiOn && (!shown || source.hasWifi)
    return {
        icon: !shown ? networkIcon(wifi ? "wifi-4" : "wifi-off") : shown.dim && wifi ? signalIcon(-1) : shown.icon,
        on: wifi || (shown !== null && !shown.dim),
        label: (shown ? "Network" : "Wi-Fi") + (shown && shown.name ? " · " + shown.name : ""),
        hint: shown && source.hasWifi ? " (right-click to turn Wi-Fi " + (wifi ? "off)" : "on)") : ""
    }
}
function speedText(speed) { return speed >= 1000 ? speed / 1000 + " Gb/s" : speed > 0 ? speed + " Mb/s" : "" }
// What a row of the Network tab says at its end.
function linkState(link, hovered) {
    return link.busy ? (link.connected ? "Disconnecting…" : "Connecting…") : link.failed && !hovered ? "Couldn't connect"
        : hovered ? (link.connected ? "Disconnect" : "Connect") : link.connected ? "Connected" : ""
}
function wifiState(net, hovered) {
    return linkState(net, hovered) || (net.strength < 0 ? "Out of reach" : net.known ? "Saved" : "")
}
function portState(port, hovered) {
    return !port.plugged && !port.connected ? "No cable" : linkState(port, hovered)
}
// The line under each of the tab's sections.
function networkSummary(section, source, proxy) {
    const internet = { limited: "No internet", portal: "Needs a sign-in" }[source.internet] || ""
    if (section === "wifi") {
        const net = connected(source.wifi)
        return !source.hasWifi ? "No adapter" : !source.wifiOn ? "Off" : !net ? "Not connected" : source.way === "wifi" && internet || net.name
    }
    if (section === "wired") {
        const port = connected(source.wired)
        return !source.wired.length ? "No port" : port ? source.way === "wired" && internet || speedText(port.speed) || "Connected"
            : source.wired.some(p => p.plugged) ? "Not connected" : "No cable"
    }
    if (section === "vpn") {
        const on = source.vpns.filter(v => v.connected)
        return on.length > 1 ? on.length + " connected" : on.length ? on[0].name : source.vpns.length ? "Off" : "None yet"
    }
    return !proxy ? "" : { manual: proxy.http || proxy.socks || "On", auto: "Automatic", system: "From the environment" }[proxy.mode] || "Off"
}

// --- Screens ---

// Every screen's brightness, in the order they're listed.
function brightnessText(displays) { return displays.filter(d => d.percent >= 0).map(d => d.percent + "%").join(" · ") }
// Why there's a screen missing from the list, or "".
function screensMissing(source) {
    if (!source)
        return ""
    if (source.needsTool)
        return "To change an external screen's brightness here, install ddcutil."
    return source.displays.length ? "" : "No screen here lets its brightness be changed."
}
function nightState(night, hour12) {
    if (!night || !night.on)
        return "Off"
    if (night.paused)
        return "Paused"
    const at = night.nextChange > 0 ? L.clockTime(new Date(night.nextChange), hour12) : ""
    if (night.tinting)
        return at ? "On until " + at : "On"
    return at ? "Starts at " + at : "On"
}

// Black or white, whichever reads better on a colour.
function textOn(color) { return L.wantsDarkText(color) ? "#000000" : "#ffffff" }

// A limit whose window has reset since the last reading has no number.
function hasPercent(limit) { return typeof limit.percent === "number" }
function percentText(limit, remaining) {
    if (!hasPercent(limit))
        return "–"
    const used = Math.round(limit.percent)
    return (remaining ? Math.max(0, 100 - used) : used) + "%"
}
// Orange from 80% used and red from 95%.
function usageColor(percent, plain) { return percent >= 95 ? "#ff453a" : percent >= 80 ? "#ff9f0a" : plain }
function resetText(seconds, nowMs) {
    if (!seconds)
        return ""
    const min = Math.max(1, Math.ceil((seconds * 1000 - nowMs) / 60000))
    if (min < 60)
        return "resets in " + min + " min"
    const h = Math.floor(min / 60)
    return h < 24 ? "resets in " + h + " h" + (min % 60 ? " " + min % 60 + " min" : "") : "resets in " + Math.floor(h / 24) + " d" + (h % 24 ? " " + h % 24 + " h" : "")
}
// What tells the accounts apart in their rings: the first letter, or a number when letters repeat.
function marks(accounts) {
    if (accounts.length < 2)
        return accounts.map(() => "")
    const letters = accounts.map(a => (a.name || "?").trim().charAt(0).toUpperCase())
    return new Set(letters).size === letters.length ? letters : letters.map((_, i) => String(i + 1))
}
