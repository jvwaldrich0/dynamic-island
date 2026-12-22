import QtQuick
import "catholic.js" as C

// Where the rosary is. It lives outside the panel, so closing the panel doesn't lose the bead.
QtObject {
    id: rosary

    property string language: "en"
    property var now: () => new Date()
    property int step: 0
    // The mysteries being prayed: picked by hand, or the day's. A rosary begun before midnight keeps its own.
    property string picked: ""
    property string started: ""
    property int today: now().getDay()
    readonly property string daySet: C.mysteriesFor(today)
    readonly property string set: picked || started || daySet
    readonly property int count: C.STEPS.length
    readonly property bool praying: step > 0
    readonly property bool atEnd: step === count - 1
    readonly property var current: C.rosaryStep(step, set, language)

    // The panel calls this when it opens, in case the day has changed.
    function refresh() { today = now().getDay() }
    function forward() {
        if (atEnd) {
            restart()
            return
        }
        if (step === 0) {
            refresh()
            started = set
        }
        ++step
    }
    function back() {
        if (step > 0)
            --step
        if (step === 0)
            started = ""
    }
    function pick(key) { picked = key }
    function restart() {
        step = 0
        started = ""
        picked = ""
        refresh()
    }
}
