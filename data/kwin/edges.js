// Loaded into KWin by the island (src/edgewatcher.cpp) while a sidebar opens by pushing the pointer against
// its edge. It uses KWin's own screen edges: they wait a moment, do nothing while a window is dragged there
// or a full-screen one is in front, and are only where no other screen begins.
const SERVICE = "lu.waldrich.Island.Edges";
const PATH = "/Edges";
const IFACE = "lu.waldrich.Island.Edges";

// Just let go of at the edge, to tile it: the pointer is still there.
let dropped = 0;
function watch(w) {
    if (w && w.normalWindow)
        w.interactiveMoveResizeFinished.connect(() => { dropped = Date.now(); });
}
workspace.windowAdded.connect(watch);
workspace.windowList().forEach(watch);

// A dock or panel along that side, hidden or not: the edge is its own.
function hasDock(side, screen) {
    const s = screen.geometry;
    return workspace.windowList().some(w => {
        const g = w.frameGeometry;
        return w.dock && w.resourceClass !== "waldrich-island" && g.height > g.width && g.y < s.y + s.height && g.y + g.height > s.y
            && Math.abs(side === "left" ? g.x - s.x : g.x + g.width - s.x - s.width) <= 2;
    });
}

function push(side) {
    const screen = workspace.screenAt(workspace.cursorPos);
    if (!screen || Date.now() - dropped < 1000 || hasDock(side, screen))
        return;
    callDBus(SERVICE, PATH, IFACE, "push", side, Math.round(screen.geometry.x), Math.round(screen.geometry.y));
}

callDBus(SERVICE, PATH, IFACE, "wanted", sides => {
    for (const side of JSON.parse(sides))
        registerScreenEdge(side === "left" ? KWin.ElectricLeft : KWin.ElectricRight, () => push(side));
});
