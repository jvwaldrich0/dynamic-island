.pragma library
// What the answers' window shows of a conversation with ClaudeChat.

// "claude-sonnet-5-6" as people say it: "Sonnet 5.6".
function modelName(id) {
    const m = /^claude-([a-z]+)-(\d+(?:-\d+)*?)(?:-\d{8})?$/.exec(id || "")
    return m ? m[1][0].toUpperCase() + m[1].slice(1) + " " + m[2].replace(/-/g, ".") : "Claude"
}

function stageText(stage) {
    return stage === "searching" ? "Searching the web…" : stage === "writing" ? "Writing…" : stage === "running" ? "Running a command…"
         : stage === "asking" ? "Waiting for you" : stage === "thinking" ? "Thinking…" : ""
}

function problemText(problem) {
    return problem === "signin" ? "Claude Code isn't signed in. Run \"claude\" in a terminal and sign in, then try again." : problem
}

// Markdown that can only become text and links. An answer may repeat what a web page told it, and a
// picture or HTML in it would be fetched from that page just by being shown. An invisible space
// after the first character is enough for neither to be one.
function safe(text) {
    return text.replace(/!\[/g, "!\u200b[").replace(/<(?=[a-z\/!?])/gi, "<\u200b")
               // Headings the size of a page's are too much here.
               .replace(/^#{1,6}(?=\s)/gm, "####")
}
// The only links worth opening from an answer.
function opens(link) { return /^https?:\/\//i.test(link) }

// Paragraphs one by one, since Qt draws Markdown without a gap between them. A list stays whole.
function paragraphs(text) {
    const out = []
    for (const part of text.split(/\n\s*\n/)) {
        const item = /^(\s+|[-*+]\s|\d+[.)]\s)/
        if (out.length && item.test(part) && item.test(out[out.length - 1]))
            out[out.length - 1] += "\n\n" + part
        else if (part.trim())
            out.push(part.replace(/\s+$/, ""))
    }
    return out
}

// A command exactly as it would run. Characters that hide or turn text around show as a mark, so
// it can't look like another one.
function plainCommand(text) { return text.replace(/[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u00ad\u061c\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]/g, "\ufffd") }
function commandState(state, busy) {
    return state === "refused" || (state === "asks" && !busy) ? "Not run" : state === "asks" ? "Run this?" : state === "failed" ? "Failed" : state === "done" ? "Done" : busy ? "Running…" : "Stopped"
}
// The last lines of what a command said.
function tail(output, most) {
    const lines = output.split("\n")
    return lines.length > most ? "… " + (lines.length - most) + " more lines\n" + lines.slice(-most).join("\n") : output
}

// Makes a ListModel hold these rows, touching only what changed, so nothing on screen is made again.
function sync(model, rows) {
    rows.forEach((row, i) => {
        if (i === model.count)
            model.append(row)
        else if (Object.keys(row).some(key => model.get(i)[key] !== row[key]))
            model.set(i, row)
    })
    if (model.count > rows.length)
        model.remove(rows.length, model.count - rows.length)
}

// An answer in parts, so code gets a box of its own: [{ code: false, text }, { code: true, text, language }].
// The last one may still be open, as it's being written.
function blocks(text) {
    const out = []
    let lines = []
    let fence = null
    const flush = () => {
        const body = lines.join("\n")
        if (fence)
            out.push({ code: true, text: body, language: fence.language })
        else
            out.push(...paragraphs(body).map(p => ({ code: false, text: p })))
        lines = []
    }
    for (const line of (text || "").split("\n")) {
        const mark = /^\s{0,3}(`{3,}|~{3,})\s*([^\s`]*)[^`]*$/.exec(line)
        if (!fence && mark) {
            flush()
            fence = { mark: mark[1], language: mark[2] }
        } else if (fence && mark && !mark[2] && mark[1][0] === fence.mark[0] && mark[1].length >= fence.mark.length) {
            flush()
            fence = null
        } else {
            lines.push(line)
        }
    }
    flush()
    return out
}

// What was said before, for a Claude Code that has been started again. The last few are enough.
function earlier(turns) {
    const said = turns.filter(t => t.answer).slice(-8)
    return said.length ? "Our conversation so far:\n\n" + said.map(t => "Me: " + t.question + "\n\nYou: " + t.answer).join("\n\n") + "\n\nMy next question:\n\n" : ""
}

// Between two rectangles: t is 0 at a and 1 at b, and may go a little past.
function between(a, b, t) {
    const mix = (from, to) => from + (to - from) * t
    return Qt.rect(mix(a.x, b.x), mix(a.y, b.y), Math.max(1, mix(a.width, b.width)), Math.max(1, mix(a.height, b.height)))
}
// Where the card may be dragged: all of its width on the screen, and enough below its top to read.
function kept(x, y, width, screen, least) {
    return Qt.point(Math.max(8, Math.min(x, screen.width - width - 8)), Math.max(8, Math.min(y, screen.height - least - 8)))
}
