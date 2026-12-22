import QtQuick
import "market.js" as K

// The prices for the Market prices addon. It asks only while enabled, one request at a time, and no
// more often than each source allows (K.due); what it last heard is kept for a start without internet.
QtObject {
    id: source

    property bool enabled: false
    // [{ kind, symbol }], as in the addon's options.
    property var list: []
    property string currency: "USD"
    // The user's own keys: { brapi, twelve }.
    property var keys: ({})
    // The prices from the last run, as K.parse reads them; edited sends the text to keep.
    property string saved: ""
    signal edited(string text)

    readonly property var items: K.items(list)
    property var quotes: ({})
    // { at, of: { EUR: 0.93, … } }, to one US dollar.
    property var rates: ({ at: 0, of: {} })
    readonly property var rows: K.rows(items, quotes, rates.of, currency, keys, clock)
    property real clock: now()

    property var now: () => Date.now()
    // done(status, json); status 0 without an answer.
    property var fetch: function(url, headers, done) {
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            let json = null
            try { json = JSON.parse(xhr.responseText) } catch (e) {}
            done(xhr.status, json)
        }
        xhr.open("GET", url)
        for (const name in headers)
            xhr.setRequestHeader(name, headers[name])
        xhr.send()
    }

    Component.onCompleted: {
        const old = K.parse(saved)
        quotes = old.quotes
        rates = old.rates
        ready = true
        look()
    }
    property bool ready: false
    onEnabledChanged: look()
    onItemsChanged: look()
    onCurrencyChanged: look()
    onKeysChanged: {
        // What failed for want of a key can be tried again.
        const all = Object.assign({}, quotes)
        for (const id in all)
            if (all[id].error === "key" || all[id].error === "limit")
                all[id] = Object.assign({}, all[id], { fails: all[id].at > 0 ? 0 : 1, tried: 0, error: "" })
        quotes = all
        look()
    }

    // Asks for the next one that's due. Each answer, and the timer, looks again.
    property real askedAt: 0
    property int asked: 0
    property var logosAsked: []
    readonly property bool busy: askedAt > 0
    function look() {
        clock = now()
        if (!ready || !enabled || !items.length)
            return
        // One that never answers holds up the rest for a minute only.
        if (pause.running || (busy && clock - askedAt < 60000))
            return
        const number = ++asked
        askedAt = 0
        const wanted = items.find(i => K.request(i, keys, clock) && K.due(i, quotes[K.id(i)], clock, items))
        const plain = items.find(i => i.kind === "us" && quotes[K.id(i)] && quotes[K.id(i)].price > 0 && quotes[K.id(i)].logo === undefined
                                      && !logosAsked.includes(K.id(i)) && K.request(i, keys, clock))
        // The rates come right after the first price, so none stays in another currency for long.
        if (wantsRates()) {
            askedAt = clock
            fetch(K.RATES_URL, {}, (status, json) => {
                if (number !== asked)
                    return
                const good = status === 200 && json && json.rates
                // A failed one is tried again in half an hour, with the old rates until then.
                rates = { at: good ? now() : now() - 11.5 * 3600000, of: good ? json.rates : rates.of }
                done(1500)
            })
        } else if (wanted) {
            const ask = K.request(wanted, keys, clock)
            askedAt = clock
            fetch(ask.url, ask.headers, (status, json) => {
                if (number !== asked)
                    return
                const id = K.id(wanted)
                const at = now()
                const all = {}
                // Ones no longer followed are dropped.
                for (const i of items)
                    if (quotes[K.id(i)])
                        all[K.id(i)] = quotes[K.id(i)]
                if (items.some(i => K.id(i) === id))
                    all[id] = K.next(quotes[id], K.read(wanted, status, json, quotes[id], at), at)
                quotes = all
                done(wanted.kind === "us" ? 8000 : 1500)
            })
        } else if (plain) {
            // Each logo's address is asked for once and kept; without an answer, again on the next start.
            const ask = K.logoRequest(plain, keys)
            askedAt = clock
            fetch(ask.url, ask.headers, (status, json) => {
                if (number !== asked)
                    return
                const id = K.id(plain)
                logosAsked = logosAsked.concat([id])
                if (quotes[id] && status === 200 && json && json.code === undefined)
                    quotes = Object.assign({}, quotes, { [id]: Object.assign({}, quotes[id], { logo: K.readLogo(json) }) })
                done(8000)
            })
        }
    }
    // The bank sets them once a day.
    function wantsRates() {
        return clock - rates.at > 12 * 3600000 && items.some(i => quotes[K.id(i)] && quotes[K.id(i)].price > 0 && quotes[K.id(i)].currency !== currency)
    }
    // The next one waits a little, longer after Twelve Data, which takes 8 a minute.
    function done(waitMs) {
        askedAt = 0
        clock = now()
        edited(JSON.stringify({ quotes: quotes, rates: rates }))
        pause.interval = waitMs / hurry
        pause.restart()
    }
    // For the tests.
    property real hurry: 1
    property Timer pause: Timer {
        onTriggered: source.look()
    }
    property Timer timer: Timer {
        interval: 30000
        repeat: true
        running: source.enabled
        onTriggered: source.look()
    }
}
