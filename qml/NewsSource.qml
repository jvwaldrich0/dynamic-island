import QtQuick
import "market.js" as K

// The news about the followed prices. It asks only when the popup opens (look), one item at a time,
// and not again for a quarter of an hour.
QtObject {
    id: source

    // As K.items gives them.
    property var items: []
    // A key of K.NEWS, or "off".
    property string language: "off"
    readonly property bool on: K.NEWS[language] !== undefined

    // { id: { at, list } }, with K.readNews's lists.
    property var kept: ({})
    readonly property var rows: on ? K.newsRows(items, kept, clock) : []
    // Said when there are none.
    readonly property string note: !on || rows.length ? "" : busy || pause.running ? "Looking for news…" : problem || "No news this week"
    property string problem: ""
    property real clock: now()

    property var now: () => Date.now()
    // done(status, text); status 0 without an answer.
    property var fetch: function(url, done) {
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE)
                done(xhr.status, xhr.responseText)
        }
        xhr.open("GET", url)
        xhr.send()
    }

    onLanguageChanged: {
        ++asked
        askedAt = 0
        kept = {}
    }

    property real askedAt: 0
    property int asked: 0
    readonly property bool busy: askedAt > 0
    // After a failure nothing is asked until then.
    property real heldUntil: 0
    function look() {
        clock = now()
        // One that never answers holds up the rest for a minute only.
        if (!on || pause.running || clock < heldUntil || (busy && clock - askedAt < 60000))
            return
        const number = ++asked
        askedAt = 0
        const wanted = items.find(i => !kept[K.id(i)] || clock - kept[K.id(i)].at >= 15 * 60000)
        if (!wanted)
            return
        askedAt = clock
        fetch(K.newsUrl(wanted, language), (status, text) => {
            if (number !== asked)
                return
            askedAt = 0
            clock = now()
            const list = status === 200 ? K.readNews(text) : null
            problem = list ? "" : status === 0 ? K.PROBLEMS.offline : status === 429 || status === 503 ? K.PROBLEMS.limit : K.PROBLEMS.failed
            if (!list) {
                heldUntil = clock + (status === 0 ? 1 : 30) * 60000
                return
            }
            kept = Object.assign({}, kept, { [K.id(wanted)]: { at: clock, list: list } })
            pause.restart()
        })
    }
    property Timer pause: Timer {
        interval: 300
        onTriggered: source.look()
    }
}
