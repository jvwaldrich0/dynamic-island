// Loaded into KWin by the island (src/windowtiler.cpp) while window layouts are on. While a window is
// dragged only KWin gets the pointer, so this reports where it is, and puts the window where the
// island says when it's let go. It also has the keyboard shortcuts, which move windows the same way.
// Everything goes over D-Bus as JSON text; see qml/Tiling.qml for the other end.
const SERVICE = "io.github.jvwaldrich0.DynamicIsland.Tiling";
const PATH = "/Tiling";
const IFACE = "io.github.jvwaldrich0.DynamicIsland.Tiling";

// The window being dragged, and where it was when that began.
let dragged = null;
let began = null;
// A position on its way to the island, and whether the pointer has moved since. One at a time, so a
// fast mouse never queues up more than the island draws.
let sending = false;
let stale = false;
// The size each snapped window had before, and the place it was given: { w, h, place }.
const before = {};

function rect(g) {
    return { x: g.x, y: g.y, w: g.width, h: g.height };
}

function usable(w) {
    return w && w.normalWindow && w.moveable && w.resizeable && !w.fullScreen && !w.deleted;
}

// Where the work area would start if the island kept no room for its top bar: below the panels there.
function topWithoutIsland(o, area) {
    const g = o.geometry;
    let top = g.y;
    for (const w of workspace.windowList()) {
        const f = w.frameGeometry;
        if (w.dock && !w.hidden && w.resourceClass !== "dynamic-island" && f.width > f.height && f.y <= top + 1 && f.y + f.height > top
            && f.x < g.x + g.width && f.x + f.width > g.x)
            top = f.y + f.height;
    }
    return Math.min(area.y, top);
}

function screens() {
    return workspace.screens.map(o => {
        const area = rect(workspace.clientArea(KWin.MaximizeArea, o, workspace.currentDesktop));
        return Object.assign(rect(o.geometry), { name: o.name, area: Object.assign(area, { top: topWithoutIsland(o, area) }) });
    });
}

function pointer() {
    return { x: workspace.cursorPos.x, y: workspace.cursorPos.y };
}

function parsed(reply) {
    try {
        return JSON.parse(reply);
    } catch (e) {
        return null;
    }
}

function near(a, b, by) {
    return Math.abs(a - b) <= by;
}

// from is the size it had when its drag began, if it was dragged.
function place(w, to, from) {
    if (!usable(w))
        return;
    const id = String(w.internalId);
    // Moving on to another tile keeps the size from before the first one.
    const size = from || rect(w.frameGeometry);
    if (!before[id])
        before[id] = { w: size.w, h: size.h };
    before[id].place = to;
    // KWin may just have maximized or tiled it itself, at the edge it was let go on.
    w.setMaximize(false, false);
    w.tile = null;
    w.frameGeometry = { x: to.x, y: to.y, width: to.w, height: to.h };
}

function sendPointer() {
    if (!dragged)
        return;
    if (sending) {
        stale = true;
        return;
    }
    sending = true;
    stale = false;
    callDBus(SERVICE, PATH, IFACE, "moved", JSON.stringify(pointer()), taken => {
        sending = false;
        // KWin's own frame for its screen edges would show through the island's.
        if (taken && dragged)
            workspace.hideOutline();
        if (stale)
            sendPointer();
    });
}

function onStarted(w) {
    if (!w.move || !usable(w))
        return;
    const id = String(w.internalId);
    dragged = w;
    began = rect(w.frameGeometry);
    sending = false;
    stale = false;
    const old = before[id];
    callDBus(SERVICE, PATH, IFACE, "began", JSON.stringify({ screens: screens(), pointer: pointer() }), restore => {
        // A snapped window goes back to its own size as it's pulled out, unless it has been resized since.
        if (!old || !old.place || dragged !== w)
            return;
        if (restore && near(began.w, old.place.w, 40) && near(began.h, old.place.h, 40)) {
            const g = w.frameGeometry;
            const share = Math.max(0, Math.min(1, (workspace.cursorPos.x - g.x) / Math.max(1, g.width)));
            w.frameGeometry = { x: workspace.cursorPos.x - share * old.w, y: g.y, width: old.w, height: old.h };
            began.w = old.w;
            began.h = old.h;
        }
        delete before[id];
    });
}

function onFinished(w) {
    if (w !== dragged)
        return;
    const from = began;
    dragged = null;
    began = null;
    // Escape puts the window back where it was.
    const cancelled = w.frameGeometry.x === from.x && w.frameGeometry.y === from.y;
    callDBus(SERVICE, PATH, IFACE, "finished", JSON.stringify(Object.assign(pointer(), { cancelled: cancelled })), reply => {
        const to = parsed(reply);
        if (to)
            place(w, to, from);
    });
}

function watch(w) {
    if (!w || !w.normalWindow)
        return;
    w.interactiveMoveResizeStarted.connect(() => onStarted(w));
    w.interactiveMoveResizeStepped.connect(() => { if (w === dragged) sendPointer(); });
    w.interactiveMoveResizeFinished.connect(() => onFinished(w));
    w.closed.connect(() => {
        delete before[String(w.internalId)];
        if (w === dragged) {
            dragged = null;
            callDBus(SERVICE, PATH, IFACE, "finished", JSON.stringify({ cancelled: true }));
        }
    });
}

workspace.cursorPosChanged.connect(sendPointer);
workspace.windowAdded.connect(watch);
workspace.windowList().forEach(watch);

// A shortcut: the island gets the windows on screen and answers with [{ id, x, y, w, h }].
function ask(action) {
    const active = workspace.activeWindow;
    const windows = workspace.stackingOrder.filter(w => usable(w) && !w.minimized && w.resourceClass !== "dynamic-island"
        && (w.onAllDesktops || w.desktops.indexOf(workspace.currentDesktop) >= 0)).reverse();
    callDBus(SERVICE, PATH, IFACE, "act", JSON.stringify({
        action: action,
        screens: screens(),
        pointer: pointer(),
        active: usable(active) ? String(active.internalId) : "",
        windows: windows.map(w => Object.assign(rect(w.frameGeometry), { id: String(w.internalId), screen: w.output ? w.output.name : "" }))
    }), reply => {
        for (const to of parsed(reply) || []) {
            const w = windows.find(o => String(o.internalId) === to.id);
            if (w)
                place(w, to);
        }
    });
}

function shortcut(action, text, keys) {
    registerShortcut("Island layouts: " + text, "Island layouts: " + text, keys, () => ask(action));
}
shortcut("left", "move window to the tile on the left", "Ctrl+Alt+Left");
shortcut("right", "move window to the tile on the right", "Ctrl+Alt+Right");
shortcut("up", "move window to the tile above", "Ctrl+Alt+Up");
shortcut("down", "move window to the tile below", "Ctrl+Alt+Down");
shortcut("next", "move window to the next tile", "");
shortcut("previous", "move window to the previous tile", "");
shortcut("arrange", "put every window in a tile", "Meta+Shift+Space");
shortcut("layout:next", "next layout", "Ctrl+Alt+D");
shortcut("layout:previous", "previous layout", "Ctrl+Alt+Shift+D");
for (let i = 1; i <= 9; ++i) {
    shortcut("tile:" + i, "move window to tile " + i, "");
    shortcut("layout:" + i, "use layout " + i, "");
}
