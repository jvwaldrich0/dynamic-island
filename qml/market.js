.pragma library
.import "logic.js" as L

// The Market prices addon: who is asked for what, how often, and what their answers mean. No
// interface here, and no requests: PriceSource.qml makes those.
//
// Where the prices come from, and why (checked in December 2026):
// - Crypto: Kraken's public market data. No key; about one request a second.
// - Gold and silver: gold-api.com. No key, free for any use; no history, so the day's change and
//   chart come from the readings kept here.
// - Stocks on B3: brapi.dev, with the user's own free key: 1000 requests a month, one stock in each,
//   prices renewed every 30 minutes.
// - Stocks on US exchanges: Twelve Data, with the user's own free key: 800 requests a day, 8 a minute.
// - News: Google News' search as RSS. No key; its terms allow personal, non-commercial feed readers.
// - Exchange rates: Frankfurter, the European Central Bank's daily rates. No key.
// Yahoo's terms don't allow programs to read its prices, and CoinGecko says its keyless service
// isn't for asking on a schedule.

// The kinds of things to follow. minutes is the shortest time between two readings; daily, the
// requests a day the source allows for all of a kind (1000 a month is 43 on each of 23 weekdays).
// session is when the exchange can be open, in minutes of the UTC day, summer time and late prices
// included.
const KINDS = {
    crypto: { label: "Crypto", hint: "BTC", minutes: 5 },
    metal: { label: "Metal", hint: "XAU", minutes: 10 },
    b3: { label: "Stock on B3", hint: "PETR4", minutes: 30, daily: 43, session: [780, 1290], key: "brapi", service: "brapi.dev", site: "https://brapi.dev/dashboard" },
    us: { label: "Stock on a US exchange", hint: "AAPL", minutes: 10, daily: 700, session: [810, 1275], key: "twelve", service: "Twelve Data", site: "https://twelvedata.com/register" }
}
// With more than this the free allowances aren't enough.
const MOST = 20
// The coins with an icon in data/coins, by symbol.
const COINS = {
    BTC: "Bitcoin", ETH: "Ethereum", XMR: "Monero", SOL: "Solana", DOGE: "Dogecoin", XRP: "XRP",
    LTC: "Litecoin", BCH: "Bitcoin Cash", ADA: "Cardano", DOT: "Polkadot", LINK: "Chainlink",
    MATIC: "Polygon", ATOM: "Cosmos", XLM: "Stellar", ETC: "Ethereum Classic", UNI: "Uniswap",
    AAVE: "Aave", ALGO: "Algorand", FIL: "Filecoin", XTZ: "Tezos", ZEC: "Zcash", DASH: "Dash",
    USDT: "Tether", USDC: "USD Coin", EURC: "Euro Coin", DAI: "Dai", PAXG: "PAX Gold", WBTC: "Wrapped Bitcoin",
    GRT: "The Graph", MANA: "Decentraland", SAND: "The Sandbox", COMP: "Compound", MKR: "Maker",
    SNX: "Synthetix", CRV: "Curve", YFI: "yearn.finance", ZRX: "0x", ENJ: "Enjin Coin",
    KNC: "Kyber", LRC: "Loopring", SC: "Siacoin", ICX: "ICON", QTUM: "Qtum", LSK: "Lisk",
    KSM: "Kusama", APE: "ApeCoin", BNB: "BNB", STORJ: "Storj", "1INCH": "1inch", BAL: "Balancer",
    REP: "Augur", WAVES: "Waves",
    AVAX: "Avalanche", TRX: "TRON", EOS: "EOS", BAT: "Basic Attention", NANO: "Nano", ICP: "Internet Computer"
}
const METALS = {
    XAU: { name: "Gold", sign: "Au", light: "#ffe9a3", mid: "#e0a92e", dark: "#b07d12", ink: "#5c3f00" },
    XAG: { name: "Silver", sign: "Ag", light: "#ffffff", mid: "#b4bcc6", dark: "#8a939e", ink: "#3c444d" },
    XPT: { name: "Platinum", sign: "Pt", light: "#f4fbff", mid: "#a3bccb", dark: "#7691a1", ink: "#2c4350" },
    XPD: { name: "Palladium", sign: "Pd", light: "#fdf3ee", mid: "#c9b0a4", dark: "#9c8073", ink: "#4c3830" }
}
const CURRENCIES = ["USD", "EUR", "GBP", "BRL", "AUD", "CAD", "CHF", "CNY", "INR", "JPY", "MXN"]
const SIGNS = { USD: "$", EUR: "€", GBP: "£", BRL: "R$", AUD: "A$", CAD: "C$", CHF: "CHF", CNY: "CN¥", INR: "₹", JPY: "¥", MXN: "MX$" }
const DAY = 86400000

function id(item) { return item.kind + ":" + item.symbol }
function name(item) { return (item.kind === "crypto" ? COINS[item.symbol] : item.kind === "metal" ? METALS[item.symbol].name : "") || item.symbol }
// The block has little room: metals by name, the rest by symbol.
function shortName(item) { return item.kind === "metal" ? name(item) : item.symbol }

function coin(symbol) { return COINS[symbol] ? "qrc:/data/coins/" + symbol.toLowerCase() + ".svg" : "" }
// brapi.dev has B3's logos by symbol; Twelve Data tells where each of its own is, once (LOGO_HOST).
function logo(item, quote) {
    return item.kind === "b3" ? "https://icons.brapi.dev/icons/" + encodeURIComponent(item.symbol) + ".svg" : item.kind === "us" && quote && quote.logo || ""
}
// The colour behind a letter: always the same one for the same symbol.
function badgeColor(symbol) {
    let sum = 0
    for (let i = 0; i < symbol.length; ++i)
        sum = (sum * 31 + symbol.charCodeAt(i)) % 360
    return Qt.hsla(sum / 360, 0.45, 0.45, 1)
}

// What someone typed as an item, or null when it can't be one.
function item(kind, text) {
    const symbol = String(text || "").trim().toUpperCase().replace(kind === "b3" ? /\.SA$/ : /^$/, "")
    if (!KINDS[kind] || !/^[A-Z0-9][A-Z0-9.\-]{0,11}$/.test(symbol))
        return null
    if (kind === "metal" && !METALS[symbol])
        return null
    return { kind: kind, symbol: symbol }
}
// The saved list, without broken or repeated entries.
function items(list) {
    const out = []
    for (const i of L.toList(list)) {
        const good = i && item(i.kind, i.symbol)
        if (good && !out.some(o => id(o) === id(good)))
            out.push(good)
    }
    return out.slice(0, MOST)
}

// --- When to ask ---

function interval(kind, all) {
    const k = KINDS[kind]
    if (!k.daily)
        return k.minutes * 60000
    // One of the day's readings is for the closing price.
    const readings = Math.max(1, Math.floor(k.daily / Math.max(1, all.filter(i => i.kind === kind).length)) - 1)
    return Math.max(k.minutes, Math.ceil((k.session[1] - k.session[0]) / readings)) * 60000
}
function weekday(ms) { return ![0, 6].includes(new Date(ms).getUTCDay()) }
function open(kind, nowMs) {
    const s = KINDS[kind].session
    if (!s)
        return true
    const minute = nowMs % DAY / 60000
    return weekday(nowMs) && minute >= s[0] && minute < s[1]
}
// When the exchange last closed.
function lastClose(kind, nowMs) {
    let end = nowMs - nowMs % DAY + KINDS[kind].session[1] * 60000
    while (end > nowMs || !weekday(end))
        end -= DAY
    return end
}
// Whether to ask again. quote is what's known: { at, tried, fails, error }, or nothing yet.
function due(item, quote, nowMs, all) {
    if (!quote)
        return true
    if (quote.fails > 0) {
        // The internet comes back; a wrong key, a wrong symbol or a used up allowance doesn't soon.
        const wait = quote.error === "offline" ? Math.min(60, 2 * Math.pow(2, quote.fails)) : quote.error === "key" || quote.error === "unknown" ? 1440 : 60
        return nowMs - quote.tried >= wait * 60000
    }
    if (open(item.kind, nowMs))
        return nowMs - quote.at >= interval(item.kind, all)
    // Once more after it closes, for the last price.
    return quote.at < lastClose(item.kind, nowMs)
}
// Whether a price is older than it should be, which the popup then says.
function stale(item, quote, nowMs, all) {
    if (!quote || !(quote.at > 0))
        return false
    if (!open(item.kind, nowMs))
        return quote.at < lastClose(item.kind, nowMs) - 2 * interval(item.kind, all)
    // An exchange that has just opened gets the time to be asked.
    const session = KINDS[item.kind].session
    const since = Math.max(quote.at, session ? nowMs - nowMs % DAY + session[0] * 60000 : 0)
    return quote.fails > 0 || nowMs - since > 2 * interval(item.kind, all)
}

// --- Asking ---

const RATES_URL = "https://api.frankfurter.dev/v1/latest?base=USD"
// { url, headers }, or null when it needs a key that isn't there. Only the symbol is sent, and the
// user's own key to the service it's from.
function request(item, keys, nowMs) {
    const key = KINDS[item.kind].key ? String(keys[KINDS[item.kind].key] || "").trim() : ""
    if (KINDS[item.kind].key && !key)
        return null
    if (item.kind === "crypto") {
        const symbol = { BTC: "XBT", DOGE: "XDG" }[item.symbol] || item.symbol
        return { url: "https://api.kraken.com/0/public/OHLC?pair=" + encodeURIComponent(symbol) + "USD&interval=30&since=" + Math.floor((nowMs - DAY) / 1000), headers: {} }
    }
    if (item.kind === "metal")
        return { url: "https://api.gold-api.com/price/" + encodeURIComponent(item.symbol), headers: {} }
    if (item.kind === "b3")
        return { url: "https://brapi.dev/api/quote/" + encodeURIComponent(item.symbol) + "?range=1d&interval=30m", headers: { Authorization: "Bearer " + key } }
    return { url: "https://api.twelvedata.com/time_series?symbol=" + encodeURIComponent(item.symbol) + "&interval=30min&outputsize=27&timezone=UTC", headers: { Authorization: "apikey " + key } }
}

const LOGO_HOST = "https://api.twelvedata.com/"
function logoRequest(item, keys) {
    return { url: LOGO_HOST + "logo?symbol=" + encodeURIComponent(item.symbol), headers: { Authorization: "apikey " + String(keys.twelve).trim() } }
}
// The address in the answer, "" for none.
function readLogo(json) { return json && typeof json.url === "string" && json.url.startsWith(LOGO_HOST) ? json.url : "" }

function number(x) {
    const n = typeof x === "string" && x.trim() !== "" ? Number(x) : x
    return typeof n === "number" && isFinite(n) && n > 0 ? n : NaN
}
function percent(now, before) { return before > 0 ? 100 * (now - before) / before : null }

// An answer as { price, currency, change, points, before }, or { error }. change is in percent, or
// null when unknown: over 24 hours for crypto, since the close before for the rest. points are
// [time, price]. status is the HTTP one, 0 for none; before is the last quote.
function read(item, status, json, before, nowMs) {
    if (status === 0)
        return { error: "offline" }
    const problem = code => ({ error: code === 401 || code === 403 ? "key" : code === 429 ? "limit" : code === 400 || code === 404 ? "unknown" : "failed" })
    if (!json || typeof json !== "object")
        return problem(status)
    try {
        const out = item.kind === "crypto" ? readKraken(json) : item.kind === "metal" ? readMetal(json, before, nowMs)
            : item.kind === "b3" ? readBrapi(json) : readTwelve(json, problem)
        if (out.error)
            return out
        return status === 200 && out.price > 0 ? out : problem(status)
    } catch (e) {
        return problem(status === 200 ? 500 : status)
    }
}
function readKraken(json) {
    if (json.error && json.error.length)
        return { error: /Unknown asset pair/.test(json.error[0]) ? "unknown" : /limit/i.test(json.error[0]) ? "limit" : "failed" }
    const rows = json.result[Object.keys(json.result).find(k => k !== "last")]
    const price = number(rows[rows.length - 1][4])
    return { price: price, currency: "USD", change: percent(price, number(rows[0][1])), points: rows.map(r => [r[0] * 1000, number(r[4])]) }
}
function readMetal(json, before, nowMs) {
    const price = number(json.price)
    const today = L.dayStart(nowMs)
    const old = before && before.points ? before.points.concat() : []
    // The last reading from before today, no older than a long weekend, is what the day is measured by.
    let close = before && before.before && before.before[0] > nowMs - 4 * DAY ? before.before : null
    for (const p of old)
        if (p[0] < today && p[0] > nowMs - 4 * DAY && (!close || p[0] > close[0]))
            close = p
    return { price: price, currency: json.currency || "USD", change: close ? percent(price, close[1]) : null,
             points: old.filter(p => p[0] >= today).concat([[nowMs, price]]), before: close }
}
// The rows of the last day there is.
function lastDay(points) {
    const day = p => Math.floor(p[0] / DAY)
    return points.filter(p => day(p) === day(points[points.length - 1]))
}
function readBrapi(json) {
    const r = json.results[0]
    const points = (r.historicalDataPrice || []).filter(p => number(p.close) > 0).map(p => [p.date * 1000, p.close])
    return { price: number(r.regularMarketPrice), currency: r.currency || "BRL",
             change: typeof r.regularMarketChangePercent === "number" ? r.regularMarketChangePercent : null, points: lastDay(points) }
}
function readTwelve(json, problem) {
    if (json.status === "error")
        return problem(json.code)
    const all = json.values.map(v => [Date.parse(v.datetime.replace(" ", "T") + "Z"), number(v.close)]).reverse()
    const points = lastDay(all)
    const price = points[points.length - 1][1]
    const close = all[all.length - points.length - 1]
    return { price: price, currency: json.meta.currency || "USD", change: close ? percent(price, close[1]) : null, points: points }
}

// The next quote to keep: a failed reading keeps the last prices and counts the failure.
function next(quote, answer, nowMs) {
    if (answer.error)
        return Object.assign({ at: 0, points: [], change: null }, quote, { tried: nowMs, fails: (quote ? quote.fails || 0 : 0) + 1, error: answer.error })
    return Object.assign({ before: null, logo: quote ? quote.logo : undefined }, answer, { at: nowMs, tried: nowMs, fails: 0, error: "" })
}

// What was saved: { quotes, rates }.
function parse(text) {
    let saved = null
    try { saved = JSON.parse(text) } catch (e) {}
    const good = x => x && typeof x === "object" && !Array.isArray(x)
    return { quotes: good(saved) && good(saved.quotes) ? saved.quotes : {}, rates: good(saved) && good(saved.rates) && good(saved.rates.of) ? saved.rates : { at: 0, of: {} } }
}

// --- Showing ---

// A price in the chosen currency, or in its own while the rates aren't known: { price, currency }.
function converted(price, from, to, rates) {
    const rate = c => c === "USD" ? 1 : rates[c]
    return from !== to && rate(from) > 0 && rate(to) > 0 ? { price: price / rate(from) * rate(to), currency: to } : { price: price, currency: from }
}
// The way the user's language writes an amount: "R$ 1.234,50", "$1,234.50" or "1.234,50 €". Without
// a language set there'd be no thousands separator, so English is used. brief is for the block,
// where cents in the thousands are only noise.
function money(value, brief) {
    if (!(value.price > 0))
        return "–"
    const locale = Qt.locale().name === "C" ? Qt.locale("en_US") : Qt.locale()
    // Less than one keeps four digits that matter: 0.1234, 0.00001234.
    const digits = value.price >= 1000 && brief ? 0 : value.price >= 1 ? 2 : Math.min(10, 3 - Math.floor(Math.log10(value.price)))
    const amount = Number(value.price).toLocaleString(locale, "f", digits)
    // Brazil has a $ of its own.
    const sign = value.currency === "USD" && locale.name === "pt_BR" ? "US$" : SIGNS[value.currency] || value.currency
    const before = /^\D*¤/.test(Number(1).toLocaleCurrencyString(locale, "¤"))
    const spaced = sign.length > 1 || /¤\s|\s¤/.test(Number(1).toLocaleCurrencyString(locale, "¤"))
    const space = spaced ? "\u00a0" : ""
    return before ? sign + space + amount : amount + "\u00a0" + sign
}
function changeText(change) {
    if (typeof change !== "number")
        return ""
    const text = Math.abs(change).toLocaleString(Qt.locale().name === "C" ? Qt.locale("en_US") : Qt.locale(), "f", 2)
    return (Number(Math.abs(change).toFixed(2)) === 0 ? "" : change > 0 ? "+" : "−") + text + "%"
}
function changeColor(change, plain) { return typeof change !== "number" || Math.abs(change) < 0.005 ? plain : change > 0 ? "#30d158" : "#ff6b6b" }
const PROBLEMS = { key: "The key isn't accepted", limit: "Too many requests for now", unknown: "Not found", offline: "No connection", failed: "No answer", nokey: "Needs a key, in Settings → Addons" }

// Everything the block and the popup show of the list: [{ id, kind, logo, name, short, price,
// brief, change, points, old, problem, note }].
function rows(all, quotes, rates, currency, keys, nowMs) {
    return all.map(i => {
        const q = quotes[id(i)]
        const there = !!q && q.price > 0
        const needsKey = KINDS[i.kind].key && !String(keys[KINDS[i.kind].key] || "").trim()
        const reason = needsKey ? PROBLEMS.nokey : q && q.fails > 0 ? PROBLEMS[q.error] || PROBLEMS.failed : ""
        const age = there && (needsKey || stale(i, q, nowMs, all)) ? "Price from " + L.agoText(q.at, nowMs) : ""
        const amount = there ? converted(q.price, q.currency, currency, rates) : { price: 0, currency: currency }
        return { id: id(i), kind: i.kind, logo: logo(i, q), name: name(i), short: shortName(i), symbol: i.symbol, price: money(amount), brief: money(amount, true),
                 change: there ? q.change : null, points: there ? q.points || [] : [], old: age !== "", problem: reason, note: [age, there && q.error !== "unknown" ? "" : reason].filter(t => t).join(". ") }
    })
}
// A chart's points in a box, from [time, price]; none for fewer than two.
function line(points, width, height) {
    if (points.length < 2)
        return []
    const prices = points.map(p => p[1])
    const low = Math.min(...prices), high = Math.max(...prices), start = points[0][0], span = points[points.length - 1][0] - start
    return points.map(p => Qt.point(span > 0 ? (p[0] - start) / span * width : 0, high > low ? height - (p[1] - low) / (high - low) * height : height / 2))
}

// --- News ---

const NEWS_HOST = "https://news.google.com/"
// Google News' editions; the language is also the one the words below are in.
const NEWS = {
    en: { label: "English", edition: "hl=en-US&gl=US&ceid=US:en", crypto: "crypto", metal: "price", metals: {} },
    pt: { label: "Portuguese (Brazil)", edition: "hl=pt-BR&gl=BR&ceid=BR:pt-419", crypto: "(cripto OR criptomoeda)", metal: "(onça OR metais OR cotação)",
          metals: { XAU: "ouro", XAG: "prata", XPT: "platina", XPD: "paládio" } }
}
// The week's news with the item in the title: a search of the whole text finds passing mentions.
// Each exchange's stocks are searched for in its own language, where their symbols are written about.
function newsUrl(item, language) {
    const n = NEWS[item.kind === "b3" ? "pt" : item.kind === "us" ? "en" : language]
    const titled = text => 'intitle:"' + text + '"'
    const words = item.kind === "metal" ? titled(n.metals[item.symbol] || name(item)) + " " + n.metal
        : item.kind === "crypto" ? "(" + [name(item), item.symbol].filter((t, i, all) => all.indexOf(t) === i).map(titled).join(" OR ") + ") " + n.crypto
        : titled(item.symbol)
    return NEWS_HOST + "rss/search?q=" + encodeURIComponent(words + " when:7d") + "&" + n.edition
}
// A feed as [{ title, source, link, at }], newest first; null when it isn't one.
function readNews(text) {
    if (!/<rss[\s>]/.test(text))
        return null
    const field = (entry, tag) => {
        const m = entry.match(new RegExp("<" + tag + "(?:\\s[^>]*)?>([\\s\\S]*?)</" + tag + ">"))
        return m ? L.unescapeXml(m[1]).trim() : ""
    }
    return (text.match(/<item>[\s\S]*?<\/item>/g) || []).map(entry => {
        const source = field(entry, "source"), title = field(entry, "title")
        // Google ends each title with the source's name.
        return { title: source && title.endsWith(" - " + source) ? title.slice(0, -source.length - 3) : title, source: source, link: field(entry, "link"), at: Date.parse(field(entry, "pubDate")) }
    }).filter(n => n.title && n.at > 0 && n.link.startsWith(NEWS_HOST)).sort((a, b) => b.at - a.at)
}
// The popup's news, newest first: about ten, shared out so one item in the headlines doesn't hide
// the rest. kept is { id: { at, list } }.
function newsRows(all, kept, nowMs) {
    const each = Math.max(1, Math.min(5, Math.floor(10 / Math.max(1, all.length))))
    const out = []
    for (const i of all) {
        const fresh = (kept[id(i)] ? kept[id(i)].list : []).filter(n => !out.some(o => o.title === n.title))
        out.push(...fresh.slice(0, each).map(n => Object.assign({ about: shortName(i) }, n)))
    }
    return out.sort((a, b) => b.at - a.at).map(n => ({ title: n.title, link: n.link, note: [n.about, n.source, L.agoText(n.at, nowMs)].filter(t => t).join(" · ") }))
}
