import QtQuick
import QtTest
import "../qml"
import "../qml/market.js" as K

TestCase {
    id: tc
    name: "Prices"

    // A Tuesday, at 15:00 UTC: both exchanges are open.
    readonly property real noon: Date.UTC(2026, 11, 22, 15, 0)
    readonly property real minute: 60000
    readonly property var btc: ({ kind: "crypto", symbol: "BTC" })
    readonly property var gold: ({ kind: "metal", symbol: "XAU" })
    readonly property var petr: ({ kind: "b3", symbol: "PETR4" })
    readonly property var aapl: ({ kind: "us", symbol: "AAPL" })

    function kraken(from, to) {
        return { error: [], result: { XXBTZUSD: [[noon / 1000 - 86400, from, "1", "1", from, "1", "1", 1], [noon / 1000, to, "1", "1", to, "1", "1", 1]], last: 1 } }
    }

    function test_what_can_be_followed() {
        compare(K.item("b3", " petr4.sa "), petr)
        compare(K.item("us", "brk.b"), { kind: "us", symbol: "BRK.B" })
        compare(K.item("metal", "xau"), gold)
        compare(K.item("metal", "IRON"), null)
        compare(K.item("us", "A/B?x=1"), null)
        compare(K.item("crypto", ""), null)
        compare(K.item("bonds", "X"), null)
        // A broken or repeated entry of the saved list is left out.
        compare(K.items([btc, null, { kind: "x" }, btc, gold]), [btc, gold])
        const many = []
        for (let i = 0; i < 30; ++i)
            many.push({ kind: "us", symbol: "S" + i })
        compare(K.items(many).length, K.MOST)
    }

    function test_only_the_symbol_and_the_own_key_are_sent() {
        verify(K.request(btc, {}, noon).url.startsWith("https://api.kraken.com/0/public/OHLC?pair=XBTUSD&"))
        compare(K.request(gold, { brapi: "b", twelve: "t" }, noon), { url: "https://api.gold-api.com/price/XAU", headers: {} })
        compare(K.request(petr, { twelve: "t" }, noon), null)
        const br = K.request(petr, { brapi: "b", twelve: "t" }, noon)
        compare(br.headers, { Authorization: "Bearer b" })
        const us = K.request(aapl, { brapi: "b", twelve: "t" }, noon)
        compare(us.headers, { Authorization: "apikey t" })
        verify(!us.url.includes("apikey"))
    }

    // The free allowances: 1000 a month on brapi.dev and 800 a day on Twelve Data.
    function test_never_more_than_the_source_allows_data() { return [1, 3, 5, 10, 20].map(n => ({ tag: String(n), n: n })) }
    function test_never_more_than_the_source_allows(d) {
        for (const kind of ["b3", "us"]) {
            const all = []
            for (let i = 0; i < d.n; ++i)
                all.push({ kind: kind, symbol: "S" + i })
            let quote = null, asked = 0
            const day = Date.UTC(2026, 11, 22)
            for (let t = day; t < day + 86400000; t += minute) {
                if (K.due(all[0], quote, t, all)) {
                    ++asked
                    quote = K.next(quote, { price: 1, currency: "USD", change: 0, points: [] }, t)
                }
            }
            verify(asked >= 2)
            // The first one of the day here is a leftover of the day before.
            verify((asked - 1) * d.n * (kind === "b3" ? 23 : 1) <= (kind === "b3" ? 1000 : 800), kind + " " + asked * d.n)
        }
    }
    function test_when_to_ask() {
        const at = (ms, more) => Object.assign({ at: ms, tried: ms, fails: 0, price: 1 }, more)
        verify(K.due(btc, undefined, noon, [btc]))
        verify(!K.due(btc, at(noon - 4 * minute), noon, [btc]))
        verify(K.due(btc, at(noon - 5 * minute), noon, [btc]))
        // Closed on Saturdays: once for Friday's close, then not until Monday.
        const saturday = Date.UTC(2026, 11, 19, 15, 0)
        verify(K.due(aapl, at(Date.UTC(2026, 11, 18, 21, 0)), saturday, [aapl]))
        verify(!K.due(aapl, at(Date.UTC(2026, 11, 18, 21, 20)), saturday, [aapl]))
        verify(!K.stale(aapl, at(Date.UTC(2026, 11, 18, 21, 20)), saturday, [aapl]))
        // Failures wait longer each time; a key that isn't accepted waits for another.
        verify(!K.due(btc, at(noon - 60 * minute, { fails: 1, error: "offline", tried: noon - 3 * minute }), noon, [btc]))
        verify(K.due(btc, at(noon - 60 * minute, { fails: 1, error: "offline", tried: noon - 4 * minute }), noon, [btc]))
        verify(!K.due(aapl, at(0, { fails: 1, error: "key", tried: noon - 600 * minute }), noon, [aapl]))
    }

    function test_answers() {
        const up = K.read(btc, 200, kraken("100", "110"), null, noon)
        compare([up.price, up.currency, up.change, up.points.length], [110, "USD", 10, 2])
        compare(K.read(btc, 200, { error: ["EQuery:Unknown asset pair"] }, null, noon), { error: "unknown" })
        compare(K.read(btc, 0, null, null, noon), { error: "offline" })
        compare(K.read(btc, 200, { result: {} }, null, noon), { error: "failed" })
        compare(K.read(petr, 401, { error: true }, null, noon), { error: "key" })
        const br = K.read(petr, 200, { results: [{ currency: "BRL", regularMarketPrice: 40.5, regularMarketChangePercent: -1.2,
            historicalDataPrice: [{ date: noon / 1000 - 86400, close: 41 }, { date: noon / 1000 - 1800, close: 40 }, { date: noon / 1000, close: 40.5 }] }] }, null, noon)
        compare([br.price, br.currency, br.change, br.points.length], [40.5, "BRL", -1.2, 2])
        const us = K.read(aapl, 200, { meta: { currency: "USD" }, values: [{ datetime: "2026-12-22 15:00:00", close: "202" }, { datetime: "2026-12-22 14:30:00", close: "201" },
            { datetime: "2026-12-21 20:30:00", close: "200" }] }, null, noon)
        compare([us.price, us.change, us.points.length], [202, 1, 2])
        compare(K.read(aapl, 200, { status: "error", code: 429 }, null, noon), { error: "limit" })
        compare(K.read(aapl, 200, { status: "error", code: 401 }, null, noon), { error: "key" })
    }
    // Its source tells only the price, so the day before comes from the readings kept here.
    function test_the_day_of_gold() {
        const read = (price, before, at) => K.next(before, K.read(gold, 200, { price: price }, before, at), at)
        let q = read(1000, null, noon)
        compare(q.change, null)
        q = read(1010, q, noon + 10 * minute)
        compare([q.change, q.points.length], [null, 2])
        q = read(1111, q, noon + 1440 * minute)
        compare([Math.round(q.change), q.points.length], [10, 1])
        q = read(1212, q, noon + 1450 * minute)
        compare([Math.round(q.change), q.points.length], [20, 2])
        // Too long ago to be the day before.
        compare(read(1500, q, noon + 30 * 1440 * minute).change, null)
    }

    function test_texts() {
        compare(K.converted(100, "USD", "BRL", { BRL: 5 }), { price: 500, currency: "BRL" })
        compare(K.converted(500, "BRL", "EUR", { BRL: 5, EUR: 0.5 }), { price: 50, currency: "EUR" })
        // Without the rates it stays in its own currency, and says so.
        compare(K.converted(500, "BRL", "EUR", {}), { price: 500, currency: "BRL" })
        // Tests run without a language, which is written as English.
        const usd = (price, brief) => K.money({ price: price, currency: "USD" }, brief)
        if (Qt.locale().name === "C" || Qt.locale().name.startsWith("en_US")) {
            compare(usd(45260.4), "$45,260.40")
            compare(usd(45260.4, true), "$45,260")
            compare(usd(341.8, true), "$341.80")
            compare(usd(0.12345), "$0.1235")
            compare(usd(0.0000123456), "$0.00001235")
            compare(K.money({ price: 256934.1, currency: "BRL" }), "R$\u00a0256,934.10")
        }
        compare(usd(0), "–")
        verify(K.changeText(1.5).startsWith("+1"))
        verify(K.changeText(-1.5).startsWith("−1"))
        verify(K.changeText(0.001).startsWith("0"))
        compare(K.changeText(null), "")
        compare(K.line([[0, 1], [10, 3]], 20, 10), [Qt.point(0, 10), Qt.point(20, 0)])
        compare(K.line([[0, 1]], 20, 10), [])
        compare(K.parse("junk"), { quotes: {}, rates: { at: 0, of: {} } })
        compare(K.parse('{"quotes":[1],"rates":3}'), { quotes: {}, rates: { at: 0, of: {} } })
    }
    function test_offline_says_how_old() {
        const quote = K.next(K.next(null, { price: 100, currency: "USD", change: 1, points: [] }, noon - 120 * minute), { error: "offline" }, noon)
        const row = K.rows([btc], { "crypto:BTC": quote }, {}, "USD", {}, noon)[0]
        verify(row.price.startsWith("$100"))
        compare([row.old, row.note, row.problem], [true, "Price from 2 h ago", "No connection"])
        compare(K.rows([petr], {}, {}, "USD", {}, noon)[0].note, K.PROBLEMS.nokey)
    }

    Component {
        id: maker
        PriceSource {
            property real clockNow: tc.noon
            property var urls: []
            property var answer: url => url.includes("frankfurter") ? [200, { rates: { BRL: 5 } }] : [200, tc.kraken("100", "110")]
            property var kept: []
            hurry: 1000
            now: () => clockNow
            fetch: (url, headers, done) => {
                urls = urls.concat([url])
                const a = answer(url)
                if (a)
                    Qt.callLater(() => done(a[0], a[1]))
            }
            onEdited: text => kept = kept.concat([text])
        }
    }
    function test_asks_only_while_on() {
        const s = createTemporaryObject(maker, tc, { list: [btc] })
        wait(30)
        compare(s.urls.length, 0)
        s.enabled = true
        tryVerify(() => s.kept.length === 1)
        verify(s.rows[0].price.startsWith("$110"))
        s.look()
        wait(30)
        compare(s.urls.length, 1)
        s.clockNow += 5 * minute
        s.look()
        compare(s.urls.length, 2)
        tryVerify(() => s.kept.length === 2)
        s.enabled = false
        s.clockNow += 60 * minute
        s.look()
        wait(30)
        compare(s.urls.length, 2)
    }
    function test_one_at_a_time_and_the_rates_soon() {
        const s = createTemporaryObject(maker, tc, { list: [btc, { kind: "crypto", symbol: "ETH" }], currency: "BRL", enabled: true })
        compare(s.urls.length, 1)
        tryVerify(() => s.kept.length === 3)
        verify(s.urls[1].includes("frankfurter"))
        verify(s.urls[2].includes("ETHUSD"))
        verify(s.rows[0].price.startsWith("R$\u00a0550"))
        wait(30)
        compare(s.urls.length, 3)
        // What was kept is enough for the next start, which asks nothing yet.
        const next = createTemporaryObject(maker, tc, { list: [btc], currency: "BRL", enabled: true, saved: s.kept[2] })
        wait(30)
        compare(next.urls.length, 0)
        verify(next.rows[0].price.startsWith("R$\u00a0550"))
    }
    function test_no_key_no_request() {
        const s = createTemporaryObject(maker, tc, { list: [petr], enabled: true })
        wait(30)
        compare(s.urls.length, 0)
        s.answer = () => [401, { error: true }]
        s.keys = { brapi: "wrong" }
        tryVerify(() => s.kept.length === 1)
        compare(s.rows[0].problem, K.PROBLEMS.key)
        // Another key is tried at once.
        s.answer = () => [200, { results: [{ currency: "BRL", regularMarketPrice: 40, regularMarketChangePercent: 1 }] }]
        wait(30)
        s.keys = { brapi: "right" }
        tryVerify(() => s.kept.length === 2)
        compare(s.rows[0].problem, "")
    }
    function test_icons() {
        verify(K.coin("BTC").endsWith("coins/btc.svg"))
        compare(K.coin("NOPE"), "")
        // Every coin in the list has its picture.
        for (const symbol in K.COINS) {
            picture.source = "../data/coins/" + symbol.toLowerCase() + ".svg"
            compare(picture.status, Image.Ready, symbol)
        }
        compare([K.name(btc), K.name(gold), K.name(petr)], ["Bitcoin", "Gold", "PETR4"])
        verify(K.logo(petr).endsWith("/PETR4.svg"))
        compare(K.logo(aapl, null), "")
        compare(K.readLogo({ url: "https://elsewhere.example/a.png" }), "")
        const s = createTemporaryObject(iconComp, tc, { kind: "metal", symbol: "XAU" })
        compare(findChild(s, "priceLetter").text, "Au")
        // Without a picture, its letter.
        s.kind = "us"
        s.symbol = "NVDA"
        compare(findChild(s, "priceLetter").text, "N")
        verify(!s.pictured)
    }
    Component { id: iconComp; PriceIcon {} }
    Image { id: picture; visible: false }
    function test_a_logo_is_looked_up_once() {
        const quote = { meta: { currency: "USD" }, values: [{ datetime: "2026-12-22 15:00:00", close: "202" }] }
        const s = createTemporaryObject(maker, tc, { list: [aapl], keys: { twelve: "k" }, enabled: true, hurry: 10000,
            answer: url => [200, url.includes("/logo?") ? { url: "https://api.twelvedata.com/logo/apple.com" } : quote] })
        tryVerify(() => s.kept.length === 2)
        compare(s.rows[0].logo, "https://api.twelvedata.com/logo/apple.com")
        s.clockNow += 15 * minute
        tryVerify(() => { s.look(); return s.kept.length === 3 })
        wait(30)
        // The address stays with the next reading.
        compare(s.urls.filter(u => u.includes("/logo?")).length, 1)
        compare(s.rows[0].logo, "https://api.twelvedata.com/logo/apple.com")
    }
    function test_no_answer_holds_up_the_rest_for_a_minute() {
        const s = createTemporaryObject(maker, tc, { list: [btc], enabled: true, answer: () => null })
        s.look()
        compare(s.urls.length, 1)
        s.clockNow += minute
        s.look()
        compare(s.urls.length, 2)
    }

    function feed(entries) {
        return '<?xml version="1.0"?><rss version="2.0"><channel><title>Google News</title><link>https://news.google.com/x</link>' + entries.map(e =>
            "<item><title>" + e[0] + " - Site &amp; Co</title><link>" + (e[2] || "https://news.google.com/rss/articles/" + e[1]) + "</link><pubDate>" + new Date(noon - e[1] * 3600000).toUTCString()
            + '</pubDate><source url="https://example.com">Site &amp; Co</source></item>').join("") + "</channel></rss>"
    }
    function test_what_news_are_searched() {
        const words = (item, language) => decodeURIComponent(K.newsUrl(item, language).match(/q=([^&]*)/)[1])
        compare(words(btc, "en"), '(intitle:"Bitcoin" OR intitle:"BTC") crypto when:7d')
        compare(words({ kind: "crypto", symbol: "XRP" }, "en"), '(intitle:"XRP") crypto when:7d')
        verify(words(gold, "pt").startsWith('intitle:"ouro" '))
        verify(words(gold, "en").startsWith('intitle:"Gold" '))
        // Each exchange's own language, whichever was chosen.
        verify(K.newsUrl(petr, "en").includes("hl=pt-BR"))
        verify(K.newsUrl(aapl, "pt").includes("hl=en-US"))
        verify(K.newsUrl(btc, "pt").startsWith("https://news.google.com/rss/search?"))
    }
    function test_reading_news() {
        const list = K.readNews(feed([["Old &lt;b&gt;", 5], ["New", 1], ["Elsewhere", 2, "file:///etc/passwd"]]))
        compare(list.map(n => n.title), ["New", "Old <b>"])
        compare([list[0].source, list[0].at], ["Site & Co", noon - 3600000])
        compare(K.readNews(feed([])), [])
        compare(K.readNews("<html>Before you continue</html>"), null)
        const of = (from, n) => ({ at: noon, list: Array.from({ length: n }, (x, i) => ({ title: from + i, source: "S", link: "l", at: noon - i * minute })) })
        const kept = { "crypto:BTC": of("a", 30), "metal:XAU": of("b", 1) }
        compare(K.newsRows([btc], kept, noon).length, 5)
        const rows = K.newsRows([btc, gold, petr, aapl, { kind: "us", symbol: "X" }], kept, noon)
        compare(rows.map(r => r.title), ["a0", "b0", "a1"])
        compare(rows[2].note, "BTC · S · 1 min ago")
        // The same one about two of them is there once.
        compare(K.newsRows([btc, gold], { "crypto:BTC": of("a", 2), "metal:XAU": of("a", 2) }, noon).length, 2)
    }
    Component {
        id: newsMaker
        NewsSource {
            property real clockNow: tc.noon
            property var urls: []
            property var answer: [200, tc.feed([["One", 1]])]
            now: () => clockNow
            fetch: (url, done) => {
                urls = urls.concat([url])
                const a = answer
                if (a)
                    Qt.callLater(() => done(a[0], a[1]))
            }
            Component.onCompleted: pause.interval = 1
        }
    }
    function test_news_only_when_looked_at() {
        const s = createTemporaryObject(newsMaker, tc, { items: [btc, gold], language: "en" })
        wait(30)
        compare(s.urls.length, 0)
        s.look()
        compare(s.note, "Looking for news…")
        tryVerify(() => s.kept["metal:XAU"] !== undefined)
        wait(30)
        compare([s.urls.length, s.rows.length, s.note], [2, 1, ""])
        s.clockNow += 14 * minute
        s.look()
        compare(s.urls.length, 2)
        s.clockNow += minute
        s.look()
        tryVerify(() => s.urls.length === 4)
        // Another language starts over; off asks nothing and shows nothing.
        s.language = "off"
        s.look()
        wait(30)
        compare([s.urls.length, s.rows.length, s.note], [4, 0, ""])
    }
    function test_news_that_fail_wait() {
        const s = createTemporaryObject(newsMaker, tc, { items: [btc, gold], language: "en", answer: [0, ""] })
        s.look()
        tryCompare(s, "note", K.PROBLEMS.offline)
        s.look()
        wait(30)
        compare(s.urls.length, 1)
        s.clockNow += minute
        s.answer = [429, ""]
        s.look()
        tryCompare(s, "note", K.PROBLEMS.limit)
        s.clockNow += 29 * minute
        s.look()
        compare(s.urls.length, 2)
        s.clockNow += minute
        s.answer = [200, feed([])]
        s.look()
        tryCompare(s, "note", "No news this week")
    }

    Component {
        id: ticker
        PriceTicker { height: 32; turnMs: 60 }
    }
    function test_takes_turns_without_moving() {
        const row = (short, price) => ({ id: short, kind: "crypto", symbol: short, logo: "", short: short, price: price, brief: price, change: 1, points: [], old: false, note: "" })
        const t = createTemporaryObject(ticker, tc, { options: { rotate: true, change: true }, rows: [row("BTC", "$110,000"), row("Gold", "$4")] })
        const wide = t.implicitWidth
        verify(wide > 0)
        compare(t.at, 0)
        tryCompare(t, "at", 1)
        compare(t.implicitWidth, wide)
        t.held = true
        wait(150)
        compare(t.at, 1)
        t.options = { rotate: false, change: true }
        compare([t.at, t.shown.length], [0, 1])
        t.rows = []
        verify(t.empty)
    }
}
