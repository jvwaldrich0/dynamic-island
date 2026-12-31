.pragma library
.import "addons.js" as A
.import "logic.js" as L

// The sidebars: a stack of parts at the left and at the right side of the screen. Each part has an id and
// options of its own. A new one needs an entry here, a component in SidebarPanel.qml and, if it has
// options, a row in SidebarsSettings.qml. sides is for one that only goes on some: ["left"].
const PARTS = [
    { id: "quick", name: "Quick buttons", icon: "view-app-grid-symbolic", options: { hidden: [] } },
    { id: "notifications", name: "Notifications", icon: "notifications", options: { height: 320 } },
    { id: "calendar", name: "Calendar", icon: "view-calendar", options: { next: true } },
    { id: "todo", name: "To-Do", icon: "view-task", options: { height: 360 } },
    { id: "timer", name: "Timer", icon: "chronometer", options: {} },
    // The provider is the translator's too (ProviderSetup.qml). provider is a key of C.PROVIDERS (chat.js), "" until one is chosen. keys says which keys are in the wallet.
    { id: "assistant", name: "Assistant", icon: "dialog-messages", sides: ["left"], setUp: true,
      options: { height: 420, provider: "", ollamaAddress: "http://localhost:11434", ollamaModel: "", anthropicModel: "", openaiAddress: "", openaiModel: "", keys: [] } },
    // from is "" for whatever it is, and to for the system's language (translate.js).
    { id: "translate", name: "Translator", icon: "translate", sides: ["left"], setUp: true, options: { from: "", to: "" } },
    { id: "dictation", name: "Dictation", icon: "audio-input-microphone-symbolic", sides: ["left"], options: {} },
    // languages are Tesseract's codes, none for the usual ones.
    { id: "image", name: "Text from an image", icon: "document-scan", sides: ["left"], options: { languages: [] } }
]
// The ones that are on until something is chosen.
const FIRST = { left: ["calendar", "todo"], right: ["quick", "notifications", "calendar", "todo", "timer"] }
const SIDES = ["left", "right"]
// The addon that opens a side: its block beside the island.
const ADDONS = { left: "sidebarLeft", right: "sidebarRight" }

function entry(id, parts) { return (parts || PARTS).find(p => p.id === id) }

// The saved list of a side, in order: { id, on, options }. Like the addons', without the ones this version
// doesn't know, and with new ones at the end, switched off.
function parse(text, side, parts) {
    let saved = null
    try { saved = JSON.parse(text) } catch (e) {}
    const chosen = Array.isArray(saved)
    const here = (parts || PARTS).filter(p => !p.sides || p.sides.includes(side))
    const out = []
    for (const s of (chosen ? saved : []).concat(here.map(p => ({ id: p.id, on: !chosen && FIRST[side].includes(p.id) })))) {
        const p = s && here.find(e => e.id === s.id)
        if (p && !out.some(o => o.id === p.id))
            out.push({ id: p.id, on: s.on === true, options: A.withDefaults(s.options, p.options) })
    }
    return out
}

function setOption(list, id, key, value) { return A.setOption(list, id, key, value) }
// Whether a part shows on a side that's turned on, for what is only there for it.
function partOn(prefs, side, id) { return prefs.sidebars[side] && parse(prefs.sidebars[side + "Parts"], side).some(p => p.id === id && p.on) }

// The list with a part at another place.
function moved(list, id, index) {
    const rest = list.filter(p => p.id !== id)
    const at = Math.max(0, Math.min(rest.length, index))
    return rest.slice(0, at).concat(list.filter(p => p.id === id), rest.slice(at))
}

// The cards in Settings: where each starts, one below the other, with room below the open one for its options.
const CARD = { h: 40, pitch: 46 }
function arrange(list, open, room) {
    const tops = {}
    let y = 0
    for (const p of list) {
        tops[p.id] = y
        y += CARD.pitch + (p.id === open ? room : 0)
    }
    return { tops: tops, height: Math.max(0, y - (CARD.pitch - CARD.h)) }
}
// The place of a card dropped with its middle at y, with no options open.
function dropAt(list, y) { return Math.max(0, Math.min(list.length - 1, Math.round((y - CARD.h / 2) / CARD.pitch))) }

// The addon list with the block of a side shown or not, and which sides a changed list newly has blocks for.
function withBlock(addons, side, on) { return A.change(addons, ADDONS[side], { on: on }) }
function newBlocks(before, after) { return SIDES.filter(s => A.isOn(after, ADDONS[s]) && !A.isOn(before, ADDONS[s])) }

// --- Its place ---

// The space above and below it, and what its window has beyond it for the spring to swing out.
const GAP = 8
const SWING = 28
// How far it is from the side of the screen.
function edgeGap(look) { return look === "pill" ? L.FLOAT_GAP : 0 }
// The outline in its window, for how far it is out: 0 beyond the edge, 1 open, and past that on the way.
// In the notch and rect looks it stays joined to the edge, and swings by getting wider.
function outline(o) {
    const reach = (o.width + edgeGap(o.look)) * o.grown
    const w = Math.max(0, o.look === "pill" ? o.width : reach)
    return { x: o.side === "left" ? reach - w : o.room - reach, y: o.top, w: w, h: o.height }
}
