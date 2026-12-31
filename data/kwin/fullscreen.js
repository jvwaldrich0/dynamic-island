// Loaded into KWin by the island (src/fullscreenwatcher.cpp). Reports the active window's
// screen and full-screen state, so the island knows when a game or film covers it, and the screens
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

let watched = null;

function outputOf(w) {
    return w && w.output ? w.output.name : "";
}

function reportFullScreen() {
    if (watched)
        callDBus(SERVICE, PATH, IFACE, "reportFullScreen", outputOf(watched), !!watched.fullScreen);
}

// A full-screen game that closes may leave no window active, so its closing clears the state.
function onClosed() {
    watched = null;
    callDBus(SERVICE, PATH, IFACE, "reportFullScreen", "", false);
}

function onActivated(w) {
    if (watched) {
        watched.fullScreenChanged.disconnect(reportFullScreen);
        watched.outputChanged.disconnect(reportFullScreen);
        watched.closed.disconnect(onClosed);
    }
    watched = w;
    if (w) {
        w.fullScreenChanged.connect(reportFullScreen);
        w.outputChanged.connect(reportFullScreen);
        w.closed.connect(onClosed);
    }
    callDBus(SERVICE, PATH, IFACE, "reportActivated", outputOf(w), !!(w && w.fullScreen), w ? String(w.resourceClass) : "");
}

workspace.windowActivated.connect(onActivated);
onActivated(workspace.activeWindow);

// The island and Plasma's panels share KWin's dock layer, where the last one shown sits on top.
// Panels created or shown after the island (at login, after unlocking, when Plasma restarts or a
// panel add-on reloads) would cover it until it's activated. Whenever a panel or the island
// restacks, a panel above the island in the same layer puts the island back on top. Raising the
// island restacks it again, but then nothing is above it, so this settles at once.
function keepIslandOnTop() {
    const order = workspace.stackingOrder;
    let at = -1;
    for (let i = 0; i < order.length; ++i) {
        if (order[i].resourceClass === "waldrich-island")
            at = i;
    }
    if (at < 0)
        return;
    const island = order[at];
    for (let i = at + 1; i < order.length; ++i) {
        if (order[i].dock && order[i].resourceClass !== "waldrich-island" && order[i].layer === island.layer) {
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

function isFilled(output) {
    const desktop = workspace.currentDesktopForScreen ? workspace.currentDesktopForScreen(output) : workspace.currentDesktop;
    const area = workspace.clientArea(KWin.MaximizeArea, output, desktop);
    const spans = [];
    for (const w of workspace.windowList()) {
        if (!w.normalWindow || w.deleted || w.minimized || w.hidden || w.fullScreen || !w.output || w.output.name !== output.name
            || !(w.onAllDesktops || w.desktops.some(d => d.id === desktop.id))
            || w.activities.length > 0 && w.activities.indexOf(workspace.currentActivity) < 0)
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

function watchFilling(w) {
    if (!w || !w.normalWindow)
        return;
    for (const change of ["maximizedChanged", "minimizedChanged", "hiddenChanged", "fullScreenChanged", "frameGeometryChanged", "outputChanged",
                          "desktopsChanged", "activitiesChanged", "interactiveMoveResizeStarted", "interactiveMoveResizeFinished"])
        w[change].connect(reportFilled);
    reportFilled();
}

workspace.windowAdded.connect(watchFilling);
workspace.windowRemoved.connect(reportFilled);
workspace.currentDesktopChanged.connect(reportFilled);
workspace.currentActivityChanged.connect(reportFilled);
workspace.screensChanged.connect(reportFilled);
workspace.windowList().forEach(watchFilling);
reportFilled();
