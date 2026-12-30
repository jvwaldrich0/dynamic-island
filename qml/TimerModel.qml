import QtQuick

QtObject {
    id: timer

    property var now: () => Date.now()
    readonly property real remainingMs: remaining
    readonly property bool running: endMs > 0
    readonly property bool paused: pausedRemainingMs > 0
    signal finished()

    // ClockLink. With Waldrich Clock installed the timers are the ones there: this shows the picked one, or
    // the next to end, and the clock rings. One that was started here before that ends here.
    property var link: null
    property bool own: false
    readonly property bool linked: link !== null && link.linked && !own
    // The clock's, running or paused, and what rings.
    readonly property var timers: linked ? link.timers.filter(t => t.state !== "idle") : []
    readonly property var rings: link !== null && link.linked ? link.rings : []
    property string picked: ""
    property string shownId: ""
    property string label: ""
    onTimersChanged: follow()
    onLinkedChanged: follow()

    function follow() {
        if (!linked) {
            if (shownId)
                clear()
            return
        }
        const t = timers.find(t => t.id === picked)
            || timers.filter(t => t.state === "running").sort((a, b) => a.endMs - b.endMs)[0] || timers[0]
        if (!t) {
            clear()
            return
        }
        shownId = t.id
        label = t.label || ""
        pomodoro = !!t.pomodoro
        phase = pomodoro ? t.pomodoro.phase : ""
        round = pomodoro ? t.pomodoro.round : 0
        durationMs = t.total
        pausedRemainingMs = t.state === "paused" ? t.left : 0
        endMs = t.state === "running" ? t.endMs : 0
        tick()
    }
    function pick(id) {
        picked = id
        follow()
    }
    function snooze() { link.act("Snooze") }
    function stopRinging() { link.act("Stop") }

    // Pomodoro: focus and break phases follow each other on their own; every longEvery-th
    // break is a long one. phaseFinished replaces finished while it runs.
    property bool pomodoro: false
    property string phase: ""
    property int round: 0
    property int workMinutes: 25
    property int breakMinutes: 5
    property int longBreakMinutes: 15
    property int longEvery: 4
    signal phaseFinished(string ended, string next)

    // Remaining time comes from an end timestamp, so sleep or a closed panel can't skew it.
    property real endMs: 0
    property real pausedRemainingMs: 0
    property real remaining: 0
    // The full length including added minutes, for progress bars.
    property real durationMs: 0

    // A plain timer; leaves Pomodoro mode.
    function start(minutes) {
        if (linked) {
            link.start(minutes * 60000)
            return
        }
        pomodoro = false
        phase = ""
        round = 0
        begin(minutes)
    }

    function startPomodoro() {
        if (linked) {
            link.startPomodoro(workMinutes, breakMinutes, longBreakMinutes, longEvery)
            return
        }
        pomodoro = true
        round = 1
        phase = "work"
        begin(workMinutes)
    }

    // Ends the current phase now and moves to the next one.
    function skipPhase() {
        if (!pomodoro)
            return
        if (linked) {
            link.act("SkipPhase", shownId)
            return
        }
        const ended = phase
        advance()
        phaseFinished(ended, phase)
    }

    function advance() {
        if (phase === "work") {
            phase = round % longEvery === 0 ? "longBreak" : "break"
            begin(phase === "longBreak" ? longBreakMinutes : breakMinutes)
        } else {
            round++
            phase = "work"
            begin(workMinutes)
        }
    }

    function begin(minutes) {
        own = true
        pausedRemainingMs = 0
        endMs = now() + minutes * 60000
        durationMs = minutes * 60000
        tick()
    }

    function pause() {
        if (!running)
            return
        if (linked) {
            link.act("PauseTimer", shownId)
            return
        }
        tick()
        pausedRemainingMs = remaining
        endMs = 0
    }

    function resume() {
        if (!paused)
            return
        if (linked) {
            link.act("StartTimer", shownId)
            return
        }
        endMs = now() + pausedRemainingMs
        pausedRemainingMs = 0
        tick()
    }

    function addMinutes(minutes) {
        if (linked) {
            if (shownId)
                link.addTime(shownId, minutes * 60000)
            return
        }
        if (running)
            endMs += minutes * 60000
        else if (paused)
            pausedRemainingMs += minutes * 60000
        else
            return
        durationMs += minutes * 60000
        tick()
    }

    function reset() {
        if (linked)
            link.act("ResetTimer", shownId)
        else
            clear()
    }

    function clear() {
        shownId = ""
        label = ""
        pomodoro = false
        phase = ""
        round = 0
        durationMs = 0
        endMs = 0
        pausedRemainingMs = 0
        remaining = 0
        own = false
    }

    function tick() {
        if (!running)
            return
        remaining = Math.max(0, endMs - now())
        if (remaining === 0 && !linked) {
            endMs = 0
            if (pomodoro) {
                const ended = phase
                advance()
                phaseFinished(ended, phase)
            } else {
                clear()
                finished()
            }
        }
    }

    property Timer ticker: Timer {
        interval: 1000
        repeat: true
        running: timer.running
        onTriggered: timer.tick()
    }
}
