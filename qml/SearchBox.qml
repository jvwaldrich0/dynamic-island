import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "search.js" as S

// The island as a search box: the apps used most, and what was used last in them, until something is typed; then what AppSearch finds.
FocusScope {
    id: box
    property var search: null
    // The tallest it may get; past that the list scrolls.
    property real mostHeight: 430
    signal closeRequested()
    // Something was chosen: a result or something recent by its key and action, or an app from the grid.
    signal runRequested(string key, int action)
    signal launchRequested(string key)
    // Whether Claude can be asked what the search can't find, and a question for it.
    property bool asks: false
    property string claudeIcon: ""
    signal askRequested(string question, bool spoken)

    // VoiceInput: what's said goes to Claude and never into the search.
    property var voice: null
    readonly property string hearing: voice ? voice.state : ""
    // What was heard, on show for a moment before it's sent.
    property string said: ""
    // Why nothing was heard.
    property string voiceProblem: ""
    readonly property bool speaking: hearing !== "" || said !== "" || voiceProblem !== ""
    // Begins to listen; while it does, stops waiting for a pause.
    function listen() {
        if (hearing === "listening")
            return voice.finish()
        if (hearing || said)
            return
        input.text = ""
        voiceProblem = !asks ? "Turn on \"Ask Claude from the search\" in Settings → Behaviour first"
                     : !voice || !voice.available() ? "Speaking needs Whisper in ~/.local/share/whisper" : ""
        if (!voiceProblem)
            voice.start(apps.map(app => app.title))
    }
    function quiet() {
        sendSoon.stop()
        said = ""
        voiceProblem = ""
        if (hearing)
            voice.cancel()
    }
    function sendSaid() {
        sendSoon.stop()
        askRequested(said, true)
    }
    Timer { id: sendSoon; interval: 700; onTriggered: box.sendSaid() }
    Connections {
        target: box.voice
        ignoreUnknownSignals: true
        function onHeard(text) {
            if (!text) {
                box.voiceProblem = "Didn't hear anything"
                return
            }
            box.said = text
            input.text = text
            sendSoon.restart()
        }
        function onFailed(problem) { box.voiceProblem = problem }
    }

    readonly property bool typed: input.text.trim() !== ""
    readonly property var apps: search ? search.frequent : []
    readonly property real gridHeight: Math.ceil(apps.length / columns) * cellHeight
    // As many as fit below the apps without scrolling.
    readonly property var recent: (search && search.recent || []).slice(0, Math.max(0, Math.floor((mostHeight - head - 12 - gridHeight - S.height({ header: "" })) / 46)))
    readonly property var recentRows: recent.length ? [{ header: "Recent" }].concat(recent.map(r => ({ result: r }))) : []
    readonly property var rows: {
        if (!typed || !search || speaking)
            return []
        const over = search.query === input.text && !search.querying
        const found = asks && S.offersAsk(input.text, search.results, over) ? S.withAsk(search.results, S.question(input.text), 5, 8) : S.rows(search.results, 5, 8)
        return over && !found.some(r => r.result && r.result.runner === "ask") ? S.withNote(found, note, search.results) : found
    }
    // Why files may be missing, for a query long enough to look for them.
    readonly property string note: search && search.note && input.text.trim().length > 1 ? search.note : ""
    // No app or setting so far, which would go before Claude and the rest.
    readonly property bool undecided: asks && typed && search !== null && search.querying && !search.results.some(S.opens)
    // The picked row, or app and then recent one while nothing is typed, and which of the row's actions (-1 for itself).
    property int at: typed ? -1 : 0
    property int action: -1
    // Moved there by hand: it stays on that result while more come in.
    property bool moved: false
    readonly property var picked: typed && rows[at] ? rows[at].result || null : null
    // Only once it has looked for what's typed now.
    readonly property bool nothing: typed && !speaking && rows.length === 0 && search !== null && search.query === input.text && !search.querying

    readonly property int columns: 6
    readonly property int head: 58
    readonly property real listHeight: (typed ? rows : recentRows).reduce((sum, r) => sum + S.height(r), 0)
    readonly property real wanted: speaking || nothing || (!typed && apps.length + recent.length === 0) ? 48
                                 : typed ? listHeight : gridHeight + listHeight
    readonly property int cellHeight: 92
    // Keeps its height until the first results are in, instead of folding up for a moment.
    property real lastWanted: 0
    readonly property bool waiting: typed && rows.length === 0 && !nothing && !speaking
    onWantedChanged: if (!typed || rows.length > 0 || nothing || speaking) lastWanted = wanted
    Component.onCompleted: {
        lastWanted = wanted
        input.forceActiveFocus()
    }
    readonly property real fitHeight: Math.min(mostHeight, head + (waiting ? lastWanted : wanted) + 12)
    // Done growing out of the pill.
    property bool settled: false
    Timer { interval: 450; running: true; onTriggered: box.settled = true }

    onRowsChanged: {
        const kept = moved && lastKey ? S.find(rows, lastKey) : -1
        if (kept < 0) {
            moved = false
            action = -1
        }
        at = typed ? (kept >= 0 ? kept : S.first(rows)) : 0
        if (typed)
            list.positionViewAtIndex(moved ? Math.max(0, at) : 0, moved ? ListView.Contain : ListView.Beginning)
    }
    // What `at` points to by name, as the rows change under it.
    property string lastKey: ""
    onPickedChanged: if (picked) lastKey = picked.key

    function pick(row, withAction, byHand) {
        at = row
        action = withAction
        if (byHand)
            moved = true
        if (typed)
            // With the first row its heading comes into view too.
            list.positionViewAtIndex(row === S.first(rows) ? 0 : row, ListView.Contain)
    }
    function step(dx, dy) {
        if (!typed)
            pick(S.gridMove(apps.length, columns, at, dx, dy, recent.length), -1, true)
        else if (rows.length)
            pick(S.next(rows, at, dx || dy), -1, true)
    }
    function tab(dir) {
        if (!typed) {
            step(dir, 0)
        } else if (rows.length) {
            const stop = S.nextStop(rows, at, action, dir)
            pick(stop.at, stop.action, true)
        }
    }

    // Enter right after the last letter waits for that letter's results; what shows is from before it.
    property bool eager: false
    // How often it has gone on waiting: the apps are quick, and not to be waited for as long as files.
    property int waits: 0
    function accept() {
        if (speaking) {
            if (said)
                sendSaid()
            else if (hearing)
                voice.finish()
            return
        }
        if (typed && !moved && search.querying) {
            eager = true
            waits = 0
            patience.restart()
            return
        }
        runPicked()
    }
    Timer { id: patience; interval: 400; onTriggered: box.finishEager() }
    Connections {
        target: box.search
        ignoreUnknownSignals: true
        // Later, so the list has heard of it too.
        function onQueryingChanged() { if (!box.search.querying) Qt.callLater(box.finishEager) }
        function onQueryRequested(query) {
            input.text = query
            input.cursorPosition = query.length
        }
    }
    function finishEager() {
        if (!eager)
            return
        // Nothing yet from the slow ones: go on waiting.
        if (search.querying && (!picked || (undecided && waits++ < 3)))
            return patience.restart()
        eager = false
        runPicked()
    }
    function runPicked() {
        if (!typed) {
            if (apps[at])
                launchRequested(apps[at].key)
            else if (recent[at - apps.length])
                runRequested(recent[at - apps.length].key, -1)
            return
        }
        if (!picked)
            return
        if (picked.runner === "ask")
            askRequested(picked.title, false)
        // These only fill in the search box.
        else if (picked.runner === "helprunner")
            search.run(picked.key, action)
        else
            // Enter on a sum copies the answer.
            runRequested(picked.key, action < 0 && S.isAnswer(picked) && picked.actions.length ? 0 : action)
    }

    // The pointer picks only when it moves, not when a list appears or scrolls under it.
    property point pointer: Qt.point(-1, -1)
    function pointed(item, x, y) {
        const p = item.mapToGlobal(x, y) // the box itself moves while it grows
        const really = pointer.x >= 0 && (Math.abs(p.x - pointer.x) > 1 || Math.abs(p.y - pointer.y) > 1)
        pointer = p
        return really
    }

    Item {
        id: header
        width: parent.width
        height: box.head
        // Grows with the voice.
        Rectangle {
            visible: box.hearing === "listening"
            anchors.centerIn: glass
            width: 26 + 18 * (box.voice ? box.voice.level || 0 : 0)
            height: width
            radius: width / 2
            color: Qt.alpha(palette.accent, 0.25)
            Behavior on width { NumberAnimation { duration: Motion.ms(100) } }
        }
        Kirigami.Icon {
            id: glass
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            objectName: "searchGlass"
            source: box.speaking ? "audio-input-microphone-symbolic" : "search-symbolic"
            fallback: box.speaking ? "audio-input-microphone" : "search"
            color: box.hearing ? palette.accent : palette.placeholderText
            isMask: true
        }
        TextInput {
            id: input
            objectName: "searchInput"
            anchors.left: glass.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 22
            anchors.verticalCenter: parent.verticalCenter
            focus: true
            clip: true
            color: palette.windowText
            selectionColor: palette.accent
            selectedTextColor: palette.highlightedText
            font.pixelSize: 20
            onTextChanged: {
                // Typing over it takes the keyboard's side.
                if (box.said && text === box.said)
                    return
                if (box.speaking)
                    box.quiet()
                box.moved = false
                box.eager = false
                box.action = -1
                if (box.search)
                    box.search.query = text
            }
            Text {
                visible: !input.text && !input.preeditText
                text: box.hearing === "listening" ? "Listening…" : box.hearing ? "Writing it down…" : "Search apps, files, settings and commands"
                color: palette.placeholderText
                font: input.font
            }
            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier
                event.accepted = true
                if (event.key === Qt.Key_Escape)
                    box.closeRequested()
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    box.accept()
                else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N))
                    box.step(0, 1)
                else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P))
                    box.step(0, -1)
                else if (event.key === Qt.Key_Tab)
                    box.tab(1)
                else if (event.key === Qt.Key_Backtab)
                    box.tab(-1)
                // The arrows move in the text once there is some.
                else if (!input.text && event.key === Qt.Key_Right)
                    box.step(1, 0)
                else if (!input.text && event.key === Qt.Key_Left)
                    box.step(-1, 0)
                else
                    event.accepted = false
            }
        }
        Rectangle {
            x: 16
            width: parent.width - 32
            height: 1
            anchors.bottom: parent.bottom
            color: Qt.alpha(palette.windowText, 0.1)
        }
    }

    Text {
        objectName: "searchNothing"
        visible: box.speaking || box.nothing || (!box.typed && box.apps.length + box.recent.length === 0)
        anchors.horizontalCenter: parent.horizontalCenter
        y: box.head + 18
        text: box.voiceProblem ? box.voiceProblem : box.said ? "Asking Claude…"
              : box.hearing === "listening" ? "Pause or press Enter to send, Esc to cancel" : box.speaking ? ""
              : box.nothing ? (box.note ? "Nothing found. " + box.note : "Nothing found") : "Start typing to search"
        color: palette.placeholderText
        font.pixelSize: 13
    }

    // The apps used most.
    Grid {
        id: grid
        objectName: "searchApps"
        visible: !box.typed && !box.speaking
        x: 12
        y: box.head + 6
        columns: box.columns
        Repeater {
            model: box.typed ? 0 : box.apps.length
            Item {
                id: cell
                required property int index
                objectName: "searchApp" + index
                readonly property var app: box.apps[index] || { key: "", title: "", icon: "" }
                readonly property bool current: box.at === index
                width: (box.width - 24) / box.columns
                height: box.cellHeight

                // One after the other, as the island opens around them.
                property real arrived: 0
                opacity: arrived
                transform: Translate { y: -10 * (1 - cell.arrived) }
                SequentialAnimation {
                    running: true
                    PauseAnimation { duration: Motion.ms(70 + 14 * cell.index) }
                    NumberAnimation { target: cell; property: "arrived"; to: 1; duration: Motion.ms(220); easing.type: Easing.OutCubic }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 14
                    color: Qt.alpha(palette.windowText, cell.current ? 0.12 : 0)
                    Behavior on color { ColorAnimation { duration: Motion.ms(120) } }
                }
                Kirigami.Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 13
                    width: 42
                    height: 42
                    source: cell.app.icon
                    // Only for one-colour icons, which would follow Plasma's theme and not the island's.
                    color: palette.windowText
                    fallback: "application-x-executable"
                    scale: cell.current ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutBack } }
                }
                Text {
                    x: 8
                    y: 62
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    text: cell.app.title
                    textFormat: Text.PlainText
                    color: palette.windowText
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: mouse => { if (box.pointed(this, mouse.x, mouse.y)) box.pick(cell.index, -1, true) }
                    onClicked: {
                        box.pick(cell.index, -1, true)
                        box.runPicked()
                    }
                }
            }
        }
    }

    ListView {
        id: list
        objectName: "searchList"
        visible: (box.typed || box.recent.length > 0) && !box.speaking
        x: 10
        y: box.head + 4 + (box.typed ? 0 : box.gridHeight)
        // The first of its rows that `at` counts: below the apps the heading isn't one.
        readonly property int offset: box.typed ? 0 : box.apps.length - 1
        width: parent.width - 20
        height: Math.max(0, box.fitHeight - y - 8)
        clip: true
        model: box.typed ? box.rows : box.recentRows
        boundsBehavior: Flickable.StopAtBounds
        interactive: box.listHeight > height
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: list.interactive ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }

        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property var result: modelData.result || null
            readonly property bool current: result !== null && box.at === index + list.offset
            readonly property bool answer: result !== null && S.isAnswer(result)
            readonly property bool ask: result !== null && result.runner === "ask"
            objectName: result ? "searchRow" + index : modelData.note ? "searchNote" : "searchHeader" + index
            width: list.width
            height: S.height(modelData)

            Text {
                visible: row.result === null
                x: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                text: row.modelData.header || row.modelData.note || ""
                color: palette.mid
                font.pixelSize: 12
            }
            Rectangle {
                visible: row.result !== null
                anchors.fill: parent
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                radius: 12
                color: row.ask ? Qt.alpha(palette.accent, row.current ? 0.3 : 0.12) : Qt.alpha(palette.windowText, row.current ? 0.12 : 0)
            }
            Sparkle {
                visible: row.ask
                icon: box.claudeIcon
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                height: 26
                // Once, as it's offered.
                NumberAnimation on scale { running: row.ask; from: 0.3; to: 1; duration: Motion.ms(420); easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                NumberAnimation on rotation { running: row.ask; from: -90; to: 0; duration: Motion.ms(420); easing.type: Easing.OutCubic }
            }
            MouseArea {
                anchors.fill: parent
                enabled: row.result !== null
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: mouse => { if (box.pointed(this, mouse.x, mouse.y)) box.pick(row.index + list.offset, -1, true) }
                onClicked: {
                    box.pick(row.index + list.offset, -1, true)
                    box.runPicked()
                }
            }
            Kirigami.Icon {
                id: icon
                visible: row.result !== null && !row.ask
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                source: row.result ? row.result.icon : ""
                color: palette.windowText
                fallback: "application-x-executable"
            }
            Column {
                visible: row.result !== null
                anchors.left: icon.right
                anchors.leftMargin: 12
                anchors.right: ends.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    objectName: "searchTitle"
                    width: parent.width
                    text: row.result ? row.result.title : ""
                    textFormat: Text.PlainText
                    color: palette.windowText
                    font.pixelSize: row.answer ? 22 : 14
                    font.weight: row.answer ? Font.DemiBold : Font.Medium
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: row.result ? row.result.subtitle : ""
                    textFormat: Text.PlainText
                    color: palette.placeholderText
                    font.pixelSize: 12
                    maximumLineCount: 1
                    elide: Text.ElideMiddle
                }
            }
            // What else can be done with the picked one, and what Enter does.
            Row {
                id: ends
                visible: row.current
                width: visible ? implicitWidth : 0
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Repeater {
                    model: row.current ? row.result.actions : []
                    Rectangle {
                        id: button
                        required property var modelData
                        required property int index
                        objectName: "searchAction" + index
                        readonly property bool on: box.action === index || buttonArea.containsMouse
                        width: 30
                        height: 30
                        radius: 9
                        color: box.action === index ? palette.accent : Qt.alpha(palette.windowText, buttonArea.containsMouse ? 0.16 : 0)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: button.modelData.icon
                            color: box.action === button.index ? palette.highlightedText : palette.windowText
                            isMask: true
                        }
                        QQC.ToolTip.visible: on
                        QQC.ToolTip.text: button.modelData.text
                        QQC.ToolTip.delay: 300
                        MouseArea {
                            id: buttonArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                box.pick(row.index, button.index, true)
                                box.runPicked()
                            }
                        }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: 6
                    text: row.answer ? "Copy ↵" : row.ask ? "Ask ↵" : "↵"
                    color: palette.placeholderText
                    font.pixelSize: 13
                }
            }
        }
    }
}
