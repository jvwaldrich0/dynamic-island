import QtQuick
import "logic.js" as L

Item {
    id: tab

    property bool hour12: false

    property var timer
    property int setMinutes: 25
    // What rings in Waldrich Clock, and its timers when there are several.
    readonly property var rings: timer.rings || []
    readonly property var several: timer.timers && timer.timers.length > 1 ? timer.timers : []
    readonly property bool active: timer.running || timer.paused
    readonly property real leftMs: timer.paused ? timer.pausedRemainingMs : timer.remainingMs
    readonly property string clock: active ? L.countdownText(leftMs) : setMinutes + ":00"

    Column {
        visible: tab.rings.length > 0
        anchors.centerIn: parent
        spacing: 22
        Text {
            objectName: "ringTitle"
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, tab.width - 60)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: tab.rings.map(r => L.ringTitle(r, tab.hour12)).join(", ")
            color: palette.windowText
            font.pixelSize: 40
            font.weight: Font.Light
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Pill {
                objectName: "ringSnooze"
                text: L.snoozeLabel(tab.rings, tab.timer.link ? tab.timer.link.snoozeMinutes : 10)
                onClicked: tab.timer.snooze()
            }
            Pill {
                objectName: "ringStop"
                primary: true
                text: tab.rings.length > 1 ? "Stop all" : "Stop"
                onClicked: tab.timer.stopRinging()
            }
        }
    }

    Row {
        visible: tab.several.length > 0 && !tab.rings.length
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
        spacing: 6
        Repeater {
            // As many as fit; the one that ends first is on show anyway.
            model: tab.several.slice(0, 5)
            delegate: Pill {
                required property var modelData
                required property int index
                objectName: "timer-" + index
                readonly property string name: modelData.label || (modelData.pomodoro ? (modelData.pomodoro.phase === "work" ? "Focus" : "Break") + " " + modelData.pomodoro.round : Math.round(modelData.total / 60000) + " min")
                height: 26
                text: name.length > 14 ? name.slice(0, 13) + "…" : name
                toolTip: name
                selected: tab.timer.shownId === modelData.id
                onClicked: tab.timer.pick(modelData.id)
            }
        }
    }

    Column {
        visible: !tab.rings.length
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        spacing: 0

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property int split: tab.clock.lastIndexOf(":")
            Text {
                text: tab.clock.slice(0, parent.split)
                color: palette.windowText
                font.pixelSize: 84
                font.weight: Font.ExtraLight
                font.letterSpacing: -2
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.baseline: parent.children[0].baseline
                text: tab.clock.slice(parent.split)
                color: palette.placeholderText
                font.pixelSize: 40
                font.weight: Font.Light
                font.features: { "tnum": 1 }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: !tab.active ? "Drag the tape or scroll to set"
                : (tab.timer.label ? tab.timer.label + " · " : "") + (tab.timer.paused ? "Paused" : "Ends at " + L.clockTime(new Date(tab.timer.endMs), tab.hour12))
            textFormat: Text.PlainText
            color: palette.placeholderText
            font.pixelSize: 12
        }

        Item { width: 1; height: 22 }

        Tape {
            objectName: "tape"
            anchors.horizontalCenter: parent.horizontalCenter
            width: 640
            height: 56
            minutes: tab.active ? tab.leftMs / 60000 : tab.setMinutes
            interactive: !tab.active
            onPicked: m => tab.setMinutes = m
        }

        Item { width: 1; height: 18 }

        Row {
            visible: !tab.active
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Repeater {
                model: [1, 3, 5, 10, 15, 25, 45, 60]
                delegate: Pill {
                    required property int modelData
                    required property int index
                    objectName: "preset-" + modelData
                    height: 30
                    text: index === 7 ? modelData + " min" : String(modelData)
                    selected: tab.setMinutes === modelData
                    onClicked: tab.setMinutes = modelData
                }
            }
            Item { width: 4; height: 1 }
            Pill {
                objectName: "timerStart"
                text: "Start"
                primary: true
                onClicked: tab.timer.start(tab.setMinutes)
            }
            Pill {
                objectName: "pomodoroStart"
                height: 30
                text: "Pomodoro"
                toolTip: "25 minutes of focus, then a 5 minute break; every fourth break is 15 minutes"
                onClicked: tab.timer.startPomodoro()
            }
        }

        Text {
            objectName: "pomodoroPhase"
            visible: tab.active && tab.timer.pomodoro === true && !tab.several.length // no room, and the names below say it
            anchors.horizontalCenter: parent.horizontalCenter
            bottomPadding: 10
            text: !tab.timer.pomodoro ? "" : (tab.timer.phase === "work" ? "Focus" : tab.timer.phase === "longBreak" ? "Long break" : "Break") + " · round " + tab.timer.round
            color: tab.timer.phase === "work" ? "#ff6b5a" : "#30d158"
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }

        Row {
            visible: tab.active
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Pill {
                objectName: "timerReset"
                iconName: "edit-undo"
                toolTip: "Reset"
                onClicked: tab.timer.reset()
            }
            Pill {
                objectName: "timerToggle"
                primary: true
                iconName: tab.timer.running ? "media-playback-pause" : "media-playback-start"
                text: tab.timer.running ? "Pause" : "Resume"
                onClicked: tab.timer.running ? tab.timer.pause() : tab.timer.resume()
            }
            Pill {
                objectName: "timerAdd1"
                text: "+1 min"
                onClicked: tab.timer.addMinutes(1)
            }
            Pill {
                objectName: "timerAdd5"
                text: "+5 min"
                onClicked: tab.timer.addMinutes(5)
            }
            Pill {
                objectName: "pomodoroSkip"
                visible: tab.timer.pomodoro === true
                text: "Skip"
                toolTip: "End this phase and start the next"
                onClicked: tab.timer.skipPhase()
            }
        }
    }
}
