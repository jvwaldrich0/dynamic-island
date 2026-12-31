// Loaded into KWin by the island (src/fullscreenwatcher.cpp). Reports the screens a full-screen window
// covers, so the island knows when a game or film is over it, the windows switched to, and the screens
// whose top is filled with windows, for its top bar, and which screen is the main one. It also keeps
// the island above Plasma's panels.
const SERVICE = "lu.waldrich.Island";
const PATH = "/FullScreen";
const IFACE = "lu.waldrich.Island.FullScreen";

function reportPrimary() {
    const first = workspace.screenOrder ? workspace.screenOrder[0] : null;
    callDBus(SERVICE, PATH, IFACE, "reportPrimary", first ? first.name : "");
}
if (workspace.screenOrderChanged)
    workspace.screenOrderChanged.connect(reportPrimary);
reportPrimary();

function onActivated(w) {
    callDBus(SERVICE, PATH, IFACE, "reportActivated", w ? String(w.resourceClass) : "");
    reportCovered();
    reportTops();
}
workspace.windowActivated.connect(onActivated);

// The island and Plasma's panels share KWin's dock layer, where the last one shown sits on top.
// Panels created or shown after the island (at login, after unlocking, when Plasma restarts or a
// panel add-on reloads) would cover it until it's activated. Whenever a panel or the island
// restacks, a panel above the island in the same layer puts the island back on top. Raising the
// island restacks it again, but then nothing is above it, so this settles at once.
function keepIslandOnTop() {
    const order = workspace.stackingOrder;
    let at = -1;
    // A sidebar goes below the island too: a popup or the panel can reach over it. It's told by its place, since on
    // Wayland these windows have no names: it's at a side, and every other one is in the middle of its screen.
    const atSide = w => w.output && Math.abs(w.frameGeometry.x + w.frameGeometry.width / 2 - w.output.geometry.x - w.output.geometry.width / 2) > 2;
    const isIsland = w => w.resourceClass === "waldrich-island" && !atSide(w);
    for (let i = 0; i < order.length; ++i) {
        if (isIsland(order[i]))
            at = i;
    }
    if (at < 0)
        return;
    const island = order[at];
    for (let i = at + 1; i < order.length; ++i) {
        if (order[i].dock && !isIsland(order[i]) && order[i].layer === island.layer) {
            workspace.raiseWindow(island);
            return;
        }
    }
}

function watchStacking(w) {
    if (!w || !(w.dock || w.resourceClass === "waldrich-island"))
        return;
    w.stackingOrderChanged.connect(keepIslandOnTop);
    w.hiddenChanged.connect(keepIslandOnTop);
    keepIslandOnTop();
}

workspace.windowAdded.connect(watchStacking);
workspace.windowList().forEach(watchStacking);

// The screens where a maximized window, or a few side by side, reach along the whole top. The one in
// front needn't be one of them: a dialog over a maximized window changes nothing.
function covers(spans, from, to) {
    let at = from;
    for (const s of spans.sort((a, b) => a.from - b.from)) {
        if (s.from > at + 2)
            return false;
        at = Math.max(at, s.to);
    }
    return at >= to - 2;
}

function desktopOf(output) { return workspace.currentDesktopForScreen ? workspace.currentDesktopForScreen(output) : workspace.currentDesktop; }
function isShown(w, output, desktop) {
    return !w.deleted && !w.minimized && !w.hidden && w.output && w.output.name === output.name && (w.onAllDesktops || w.desktops.some(d => d.id === desktop.id))
        && (w.activities.length === 0 || w.activities.indexOf(workspace.currentActivity) >= 0);
}

// Whether the window on top there is full screen. It needn't be the active one: KWin, and the dock with
// it, leaves a film in front while something on another screen is used.
function isCovered(output) {
    const desktop = desktopOf(output);
    const order = workspace.stackingOrder;
    for (let i = order.length - 1; i >= 0; --i)
        if ((order[i].normalWindow || order[i].dialog || order[i].fullScreen) && isShown(order[i], output, desktop))
            return order[i].fullScreen;
    return false;
}

let covered = null;
function reportCovered() {
    const now = JSON.stringify(workspace.screens.filter(isCovered).map(o => o.name));
    if (now === covered)
        return;
    covered = now;
    callDBus(SERVICE, PATH, IFACE, "reportCovered", now);
}

function isFilled(output) {
    const desktop = desktopOf(output);
    const area = workspace.clientArea(KWin.MaximizeArea, output, desktop);
    const spans = [];
    for (const w of workspace.windowList()) {
        if (!w.normalWindow || w.fullScreen || !isShown(w, output, desktop))
            continue;
        if (w.maximizeMode === 3)
            return true;
        const g = w.frameGeometry;
        // One being dragged along the top isn't there to stay.
        if (!w.move && !w.resize && g.y >= area.y - 1 && g.y <= area.y + 1)
            spans.push({ from: g.x, to: g.x + g.width });
    }
    return covers(spans, area.x, area.x + area.width);
}

let filled = null;
function reportFilled() {
    const now = JSON.stringify(workspace.screens.filter(isFilled).map(o => o.name));
    if (now === filled)
        return;
    filled = now;
    callDBus(SERVICE, PATH, IFACE, "reportFilled", now);
}

// How far down each screen the panels and docks at its top keep free, the island included.
let tops = null;
function reportTops() {
    const now = JSON.stringify(workspace.screens.reduce((all, o) =>
        Object.assign(all, { [o.name]: Math.round(workspace.clientArea(KWin.MaximizeArea, o, desktopOf(o)).y - o.geometry.y) }), {}));
    if (now === tops)
        return;
    tops = now;
    callDBus(SERVICE, PATH, IFACE, "reportTops", now);
}

function report() {
    reportTops();
    reportFilled();
    reportCovered();
}

function watch(w) {
    if (!w || !(w.normalWindow || w.dialog || w.fullScreen))
        return;
    for (const change of ["maximizedChanged", "minimizedChanged", "hiddenChanged", "fullScreenChanged", "frameGeometryChanged", "outputChanged",
                          "desktopsChanged", "activitiesChanged", "interactiveMoveResizeStarted", "interactiveMoveResizeFinished"])
        w[change].connect(report);
    report();
}

function watchDock(w) {
    if (!w || !w.dock)
        return;
    w.frameGeometryChanged.connect(reportTops);
    w.hiddenChanged.connect(reportTops);
    reportTops();
}
workspace.windowAdded.connect(watchDock);
workspace.windowList().forEach(watchDock);
workspace.windowAdded.connect(watch);
workspace.windowRemoved.connect(report);
workspace.currentDesktopChanged.connect(report);
workspace.currentActivityChanged.connect(report);
workspace.screensChanged.connect(report);
workspace.windowList().forEach(watch);
onActivated(workspace.activeWindow);
report();
