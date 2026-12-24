import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 360

    property real t: 0

    Component {
        id: comp
        Item {
            width: 860
            height: 360
            property alias tab: tab
            property alias model: model
            TimerModel { id: model; now: () => stage.t }
            TimerTab { id: tab; anchors.fill: parent; timer: model }
        }
    }

    TestCase {
        name: "TimerTab"
        when: windowShown

        function make() {
            stage.t = 0
            return createTemporaryObject(comp, stage)
        }

        function test_pomodoro_button_and_skip() {
            const h = make()
            mouseClick(findChild(h.tab, "pomodoroStart"))
            compare(h.model.pomodoro, true)
            compare(h.model.phase, "work")
            const label = findChild(h.tab, "pomodoroPhase")
            verify(label.visible)
            compare(label.text, "Focus · round 1")
            // Clicks closer together than the double-click time merge into one in tests.
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(h.tab, "pomodoroSkip"))
            compare(h.model.phase, "break")
            compare(label.text, "Break · round 1")
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(h.tab, "timerReset"))
            compare(h.model.pomodoro, false)
            compare(label.visible, false)
        }

        function test_preset_sets_without_starting() {
            const h = make()
            mouseClick(findChild(h.tab, "preset-10"))
            compare(h.tab.setMinutes, 10)
            compare(h.model.running, false)
        }

        function test_scroll_on_tape_changes_minutes() {
            const h = make()
            const tape = findChild(h.tab, "tape")
            const before = h.tab.setMinutes
            mouseWheel(tape, tape.width / 2, 20, 0, 120)
            compare(h.tab.setMinutes, before + 1)
            mouseWheel(tape, tape.width / 2, 20, 0, -240)
            compare(h.tab.setMinutes, before - 1)
        }

        function test_drag_tape_changes_minutes() {
            const h = make()
            const tape = findChild(h.tab, "tape")
            const before = h.tab.setMinutes
            mouseDrag(tape, tape.width / 2, 20, -128, 0)
            compare(h.tab.setMinutes, before + 2)
        }

        function test_minutes_stay_in_range() {
            const h = make()
            h.tab.setMinutes = 1
            const tape = findChild(h.tab, "tape")
            mouseWheel(tape, tape.width / 2, 20, 0, -120)
            compare(h.tab.setMinutes, 1)
        }

        function test_start_and_controls() {
            const h = make()
            mouseClick(findChild(h.tab, "preset-5"))
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.model.running, true)
            compare(h.model.remainingMs, 300000)
            // The running controls replace the presets on the next layout pass.
            waitForItemPolished(findChild(h.tab, "timerAdd1").parent)
            mouseClick(findChild(h.tab, "timerAdd1"))
            compare(h.model.remainingMs, 360000)
            mouseClick(findChild(h.tab, "timerToggle"))
            compare(h.model.paused, true)
            mouseClick(findChild(h.tab, "timerReset"))
            compare(h.model.running || h.model.paused, false)
        }

        Component {
            id: linkComp
            QtObject {
                property bool linked: true
                property int snoozeMinutes: 5
                property var timers: []
                property var rings: []
                property var log: []
                function act(method, id) { log.push(method) }
            }
        }

        function test_rings_and_several_timers() {
            const h = make()
            const link = createTemporaryObject(linkComp, stage)
            h.model.link = link
            link.timers = [1, 2, 3].map(i => ({ id: "t" + i, state: "running", label: i === 2 ? "Eggs" : "", total: i * 60000, left: 0, endMs: i * 60000 }))
            waitForItemPolished(findChild(h.tab, "timer-1").parent)
            compare(findChild(h.tab, "timer-1").text, "Eggs")
            verify(findChild(h.tab, "timer-0").selected)
            mouseClick(findChild(h.tab, "timer-1"))
            compare(h.model.shownId, "t2")
            link.rings = [{ id: "x", kind: "alarm", label: "Wake up", due: 0 }]
            const stop = findChild(h.tab, "ringStop")
            verify(stop.visible)
            verify(!findChild(h.tab, "timerToggle").visible)
            compare(findChild(h.tab, "ringTitle").text, "Wake up")
            compare(findChild(h.tab, "ringSnooze").text, "Snooze 5 min")
            waitForItemPolished(stop.parent)
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(stop)
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(h.tab, "ringSnooze"))
            compare(link.log, ["Stop", "Snooze"])
            link.rings = []
            verify(!stop.visible)
        }
    }
}
