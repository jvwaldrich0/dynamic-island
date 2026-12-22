import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/catholic.js" as C

TestCase {
    id: tc
    name: "Catholic"

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-catholic-test-" + Date.now() + ".conf"
    Component { id: prefsComp; Prefs {} }
    Component { id: hoursComp; HoursSource {} }
    Component { id: rosaryComp; RosaryModel {} }

    function clock(ms) { return Qt.formatTime(new Date(ms), "HH:mm") }

    function test_language() {
        compare(C.language("en", "pt_BR", "BR"), "en")
        compare(C.language("pt", "en_US", "US"), "pt")
        compare(C.language("auto", "pt_BR", "US"), "pt")
        compare(C.language("auto", "C", "br"), "pt")
        compare(C.language("auto", "C", undefined), "en")
    }

    function test_parse_time_data() {
        return [{ tag: "07:05", mins: 425 }, { tag: "7:05", mins: 425 }, { tag: "23:59", mins: 1439 }, { tag: "00:00", mins: 0 },
                { tag: "24:00", mins: -1 }, { tag: "12:60", mins: -1 }, { tag: "noon", mins: -1 }, { tag: "", mins: -1 }]
    }
    function test_parse_time(data) { compare(C.parseTime(data.tag), data.mins) }

    function test_hours_of_the_day() {
        const day = new Date(2026, 0, 15)
        compare(C.hoursOn(day, [], [], "pt").map(h => h.name + " " + clock(h.ms)),
                ["Ofício das Leituras 06:00", "Laudes 07:00", "Terça 09:00", "Sexta 12:00", "Noa 15:00", "Vésperas 18:00", "Completas 21:00"])
        // A broken time falls back; moving one past another keeps the list in order; hours left out don't show.
        const t = C.hoursOn(day, ["22:30", "x", "09:00", "12:00", "15:00", "18:15", "21:00"], ["terce", "sext", "none"], "en")
        compare(t.map(h => h.name + " " + clock(h.ms)), ["Lauds 07:00", "Vespers 18:15", "Compline 21:00", "Office of Readings 22:30"])
    }

    function test_hour_links() {
        compare(C.hourLink("vespers", "en"), "https://universalis.com/vespers.htm")
        compare(C.hourLink("vespers", "pt"), "https://liturgiadashoras.online/")
    }

    function test_mysteries_by_weekday() {
        compare([0, 1, 2, 3, 4, 5, 6].map(C.mysteriesFor),
                ["glorious", "joyful", "sorrowful", "glorious", "luminous", "sorrowful", "joyful"])
    }

    function test_rosary_order() {
        const count = p => C.STEPS.filter(s => s.prayer === p).length
        compare(C.STEPS.length, 7 + 5 * 13 + 2)
        compare([count("hail"), count("father"), count("glory"), count("fatima"), count("creed"), count("salve")], [53, 6, 6, 5, 1, 1])
        compare(C.STEPS.slice(0, 9).map(s => s.prayer), ["cross", "creed", "father", "hail", "hail", "hail", "glory", "father", "hail"])
        for (let d = 0; d < 5; ++d)
            compare(C.STEPS.filter(s => s.decade === d && s.prayer === "hail").length, 10)
    }

    function test_every_text_in_both_languages() {
        for (const lang of ["en", "pt"]) {
            compare(C.HOUR_NAMES[lang].length, 7)
            for (const s of C.STEPS)
                verify(C.PRAYERS[lang][s.prayer][1].length > 20, lang + " " + s.prayer)
            for (const set of C.SET_KEYS)
                compare(C.MYSTERIES[lang][set].list.length, 5)
        }
    }

    function test_rosary_step() {
        const s = C.rosaryStep(7 + 13 + 3, "sorrowful", "pt")
        compare(s.mystery, "2. A Flagelação de Jesus")
        compare(s.title, "Ave-Maria")
        compare([s.n, s.of], [3, 10])
        compare(C.rosaryStep(0, "joyful", "en").mystery, "")
        compare(C.rosaryStep(9999, "joyful", "en").index, C.STEPS.length - 1)
    }

    function test_beads() {
        compare(C.beadsDone(0, 0), 0)
        compare(C.beadsDone(7, 0), 0)
        compare(C.beadsDone(7 + 3, 0), 3)
        compare(C.beadsDone(7 + 11, 0), 10)
        compare(C.beadsDone(7 + 13, 0), 10)
        compare(C.beadsDone(7 + 13, 1), 0)
        compare(C.beadsDone(C.STEPS.length - 1, 4), 10)
    }

    function test_hours_follow_settings() {
        const prefs = createTemporaryObject(prefsComp, tc, { location: tc.file })
        const s = createTemporaryObject(hoursComp, tc, { prefs: prefs, language: "en", now: () => new Date(2026, 0, 15, 19, 0) })
        compare(s.day(0).map(h => h.key), ["readings", "lauds", "sext", "vespers", "compline"])
        prefs.catholic.hourTimes = ["06:00", "07:00", "09:00", "12:00", "15:00", "18:00", "22:15"]
        compare(clock(s.next(s.now().getTime()).ms), "22:15")
        // After the last one, tomorrow's first; one hour alone is a list of one.
        prefs.catholic.hoursOff = ["readings", "terce", "sext", "none", "vespers", "compline"]
        const next = s.next(s.now().getTime())
        compare(next.key, "lauds")
        compare(new Date(next.ms).getDate(), 16)
        prefs.catholic.hoursOff = C.HOUR_KEYS
        compare(s.day(0), [])
        compare(s.next(0), null)
    }

    function test_rosary_model() {
        let today = new Date(2026, 0, 15, 23, 50) // a Thursday
        const r = createTemporaryObject(rosaryComp, tc, { now: () => today })
        compare(r.set, "luminous")
        r.back()
        compare(r.step, 0)
        r.forward()
        // Past midnight, the rosary keeps the mysteries it began with.
        today = new Date(2026, 0, 16, 0, 5)
        r.refresh()
        compare(r.daySet, "sorrowful")
        compare(r.set, "luminous")
        r.pick("joyful")
        compare(r.set, "joyful")
        r.step = r.count - 1
        verify(r.atEnd)
        r.forward()
        compare(r.step, 0)
        compare(r.set, "sorrowful")
    }
}
