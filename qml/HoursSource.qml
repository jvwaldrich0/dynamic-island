import QtQuick
import "catholic.js" as C
import "logic.js" as L

// The Liturgy of the Hours at the times in Settings, shaped like PrayerSource.
QtObject {
    id: source

    required property var prefs
    property string language: "en"
    property var now: () => new Date()

    // Read here, so what binds to this object follows a changed time.
    readonly property var times: L.toList(prefs.catholic.hourTimes)
    readonly property var off: L.toList(prefs.catholic.hoursOff)

    function day(offset) {
        const n = now()
        return C.hoursOn(new Date(n.getFullYear(), n.getMonth(), n.getDate() + offset), times, off, language)
    }
    function next(nowMs) { return L.nextPrayer(day(0), day(1), nowMs) }
    function link(key) { return C.hourLink(key, language) }
}
