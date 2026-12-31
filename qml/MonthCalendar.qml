import QtQuick
import "logic.js" as L

Column {
    id: cal

    readonly property color accent: palette.accent
    property var calendar: null
    // The holiday calendar (another CalendarSource), and whether observances count too.
    property var holidays: null
    property bool observances: true
    // Day key -> "public" or "observance".
    property var holidayDays: ({})
    property int year: new Date().getFullYear()
    property int month0: new Date().getMonth()
    readonly property var cells: L.monthGrid(year, month0)
    property var eventDays: ({})
    // The day clicked to see its events ({y, m, d}), or null; a second click lets it go.
    property var selected: null
    signal dayPicked(var day)
    function pick(cell) {
        if (selected && selected.y === cell.y && selected.m === cell.m && selected.d === cell.d)
            selected = null
        else
            selected = { y: cell.y, m: cell.m, d: cell.d }
        dayPicked(selected ? new Date(selected.y, selected.m, selected.d) : null)
    }

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July",
                                       "August", "September", "October", "November", "December"]

    function key(y, m, d) { return y + "-" + m + "-" + d }

    // With the keyboard: the arrows walk over the days, Page Up and Down over the months.
    property date at: new Date()
    activeFocusOnTab: true
    Accessible.role: Accessible.Table
    Accessible.name: monthNames[month0] + " " + year + (activeFocus ? ", " + Qt.formatDate(at, "dddd d MMMM") : "")
    Keys.onPressed: event => {
        if (L.isPress(event)) {
            pick({ y: at.getFullYear(), m: at.getMonth(), d: at.getDate() })
            return
        }
        const days = ({ [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 })[event.key] || 0
        const months = event.key === Qt.Key_PageUp ? -1 : event.key === Qt.Key_PageDown ? 1 : 0
        if (!days && !months)
            return
        event.accepted = true
        // The 31st goes to the last day of a shorter month.
        const last = new Date(at.getFullYear(), at.getMonth() + months + 1, 0).getDate()
        at = months ? new Date(at.getFullYear(), at.getMonth() + months, Math.min(at.getDate(), last)) : new Date(at.getFullYear(), at.getMonth(), at.getDate() + days)
        year = at.getFullYear()
        month0 = at.getMonth()
    }

    function shift(delta) {
        const d = new Date(year, month0 + delta, 1)
        year = d.getFullYear()
        month0 = d.getMonth()
    }

    function loadDots() {
        const days = {}
        if (calendar) {
            const first = cells[0]
            const last = cells[cells.length - 1]
            for (const ev of calendar.occurrences(new Date(first.y, first.m, first.d), new Date(last.y, last.m, last.d))) {
                const s = new Date(ev.start)
                days[key(s.getFullYear(), s.getMonth(), s.getDate())] = true
            }
        }
        eventDays = days
        const hol = {}
        if (holidays) {
            const first = cells[0]
            const last = cells[cells.length - 1]
            for (const ev of L.holidayEvents(holidays.occurrences(new Date(first.y, first.m, first.d), new Date(last.y, last.m, last.d)), observances)) {
                const s = new Date(ev.start)
                const k = key(s.getFullYear(), s.getMonth(), s.getDate())
                if (hol[k] !== "public")
                    hol[k] = ev.publicHoliday ? "public" : "observance"
            }
        }
        holidayDays = hol
    }
    onHolidaysChanged: loadDots()
    onObservancesChanged: loadDots()
    Connections {
        target: cal.holidays
        function onChanged() { cal.loadDots() }
    }

    onCellsChanged: loadDots()
    onCalendarChanged: loadDots()
    Connections {
        target: cal.calendar
        function onChanged() { cal.loadDots() }
    }

    spacing: 8

    Item {
        width: parent.width
        height: 26
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: cal.monthNames[cal.month0] + " " + cal.year
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Row {
            anchors.right: parent.right
            spacing: 2
            ControlButton { iconName: "go-previous"; toolTip: "Previous month"; iconSize: 12; onClicked: cal.shift(-1) }
            ControlButton { iconName: "go-next"; toolTip: "Next month"; iconSize: 12; onClicked: cal.shift(1) }
        }
    }

    Grid {
        columns: 7
        // A 6-week month packs tighter so it takes no more room than a 5-week one.
        readonly property bool sixWeeks: cal.cells.length > 35
        rowSpacing: sixWeeks ? 0 : 4
        readonly property real cellW: cal.width / 7

        Repeater {
            model: ["S", "M", "T", "W", "T", "F", "S"]
            delegate: Text {
                required property string modelData
                width: parent.cellW
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                color: palette.mid
                font.pixelSize: 10
            }
        }

        Repeater {
            model: cal.cells
            delegate: Item {
                required property var modelData
                readonly property var today: new Date()
                readonly property bool isToday: modelData.y === today.getFullYear() && modelData.m === today.getMonth() && modelData.d === today.getDate()
                width: parent.cellW
                height: parent.sixWeeks ? 23 : 24

                MouseArea {
                    objectName: "day-" + modelData.y + "-" + (modelData.m + 1) + "-" + modelData.d
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cal.pick(modelData)
                }
                // The picked day's ring.
                Rectangle {
                    readonly property bool picked: cal.selected !== null && cal.selected.y === modelData.y && cal.selected.m === modelData.m && cal.selected.d === modelData.d
                    objectName: picked ? "pickedDay" : ""
                    visible: picked
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    radius: 12
                    color: "transparent"
                    border.color: cal.accent
                    border.width: 1.5
                }
                Rectangle {
                    objectName: visible ? "dayWithKeyboard" : ""
                    visible: cal.activeFocus && modelData.y === cal.at.getFullYear() && modelData.m === cal.at.getMonth() && modelData.d === cal.at.getDate()
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: 14
                    color: "transparent"
                    border.color: palette.windowText
                    border.width: 1.5
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    radius: 11
                    color: cal.accent
                    visible: isToday
                }
                Text {
                    anchors.centerIn: parent
                    text: modelData.d
                    readonly property string holiday: cal.holidayDays[cal.key(modelData.y, modelData.m, modelData.d)] || ""
                    // Public holidays in orange; on the accent circle the same as any day, in either theme.
                    color: isToday ? palette.highlightedText : holiday === "public" ? (modelData.inMonth ? "#ff9f0a" : Qt.darker("#ff9f0a", 1.6))
                         : modelData.inMonth ? palette.windowText : palette.mid
                    font.pixelSize: 12
                    font.weight: isToday ? Font.Bold : Font.Normal
                }
                Rectangle {
                    visible: !isToday && cal.eventDays[cal.key(modelData.y, modelData.m, modelData.d)] === true
                    anchors.horizontalCenter: parent.horizontalCenter
                    // Side by side with a festival's dot.
                    anchors.horizontalCenterOffset: festivalDot.visible ? -3 : 0
                    anchors.bottom: parent.bottom
                    width: 3
                    height: 3
                    radius: 1.5
                    color: cal.accent
                }
                // An observance (festival, religious day): an orange dot.
                Rectangle {
                    id: festivalDot
                    objectName: visible ? "festivalDot" : ""
                    visible: !isToday && cal.holidayDays[cal.key(modelData.y, modelData.m, modelData.d)] === "observance"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.horizontalCenterOffset: cal.eventDays[cal.key(modelData.y, modelData.m, modelData.d)] === true ? 3 : 0
                    anchors.bottom: parent.bottom
                    width: 3
                    height: 3
                    radius: 1.5
                    color: "#ff9f0a"
                }
            }
        }
    }
}
