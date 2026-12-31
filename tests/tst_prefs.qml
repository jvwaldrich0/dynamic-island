import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "Prefs"

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-prefs-test-" + Date.now() + ".conf"

    Component {
        id: prefsComp
        Prefs { location: tc.file }
    }

    function test_values_survive_restart() {
        const a = createTemporaryObject(prefsComp, tc)
        a.shape.height = 36
        a.calendar.icsUrls = ["https://a.example/x.ics", "https://b.example/y.ics"]
        a.quickButtons.hidden = ["lock"]
        // Settings writes changes to the file after a short delay.
        wait(700)
        const b = createTemporaryObject(prefsComp, tc)
        compare(b.shape.height, 36)
        compare(L.toList(b.calendar.icsUrls), ["https://a.example/x.ics", "https://b.example/y.ics"])
        compare(L.toList(b.quickButtons.hidden), ["lock"])
    }

    function test_full_screen_defaults() {
        const p = createTemporaryObject(prefsComp, tc, { location: tc.file + "-fs" })
        verify(p.fullScreen.levels)
        verify(p.fullScreen.jobs)
        verify(p.fullScreen.privacy)
        verify(p.fullScreen.devices)
        verify(p.fullScreen.power)
        verify(!p.fullScreen.allNotifications)
        compare(L.toList(p.fullScreen.urgent), [])
    }

    Component {
        id: oldShapeComp
        Settings {
            category: "shape"
            property int height
            property int idleWidth
            property int compactWidth
            property int radius
            property int ears
        }
    }

    // Sizes saved by a version without alwaysTime stay as they were, in the file too.
    function test_new_key_keeps_saved_sizes() {
        const location = tc.file + "-old-shape"
        const saved = { height: 33, idleWidth: 113, compactWidth: 420, radius: 13, ears: 7 }
        const old = oldShapeComp.createObject(tc, { location: location })
        for (const key in saved)
            old[key] = saved[key]
        old.sync()
        old.destroy()
        wait(50)
        const p = prefsComp.createObject(tc, { location: location })
        compare(p.shape.alwaysTime, true)
        for (const key in saved)
            compare(p.shape[key], saved[key])
        // The next start is what shows what was written.
        p.destroy()
        wait(700)
        const again = createTemporaryObject(prefsComp, tc, { location: location })
        for (const key in saved)
            compare(again.shape[key], saved[key], key)
    }

    Component {
        id: oldPanelComp
        Settings {
            category: "panel"
            property string extraTool
            property bool time
            property bool date
            property bool hour12
        }
    }

    // The tab picked before they could be pinned, and the clock, stay as they were, in the file too.
    function test_new_key_keeps_the_picked_tab() {
        const location = tc.file + "-old-panel"
        const saved = { extraTool: "color", time: false, date: false, hour12: true }
        const old = oldPanelComp.createObject(tc, { location: location })
        for (const key in saved)
            old[key] = saved[key]
        old.sync()
        old.destroy()
        wait(50)
        prefsComp.createObject(tc, { location: location }).destroy()
        wait(700)
        const again = createTemporaryObject(prefsComp, tc, { location: location })
        for (const key in saved)
            compare(again.panel[key], saved[key], key)
        compare(again.panel.pinned, "")
        compare(L.tabsOff(again.panel.tabsOff), [])
    }

    function test_tabs_off_are_kept() {
        for (const list of [["notes"], ["notes", "shelf"], []]) {
            const location = tc.file + "-tabs-off" + list.length
            const first = prefsComp.createObject(tc, { location: location })
            first.panel.tabsOff = list
            wait(700)
            first.destroy()
            wait(50)
            compare(L.tabsOff(createTemporaryObject(prefsComp, tc, { location: location }).panel.tabsOff), list)
        }
    }

    // Prayer times were removed; their settings can still be in the file.
    function test_a_file_with_the_old_prayer_group_loads() {
        const location = tc.file + "-old-prayer"
        const old = oldPrayerComp.createObject(tc, { location: location })
        old.enabled = true
        old.lastPlace = '{"lat":1,"lon":2,"country":"ID"}'
        old.sync()
        old.destroy()
        const catholic = oldCatholicComp.createObject(tc, { location: location })
        catholic.hours = true
        catholic.sync()
        catholic.destroy()
        wait(50)
        failOnWarning(/.?/)
        const p = createTemporaryObject(prefsComp, tc, { location: location })
        verify(p.prayer === undefined)
        verify(p.catholic.hours)
        compare(p.weather.lastCountry, "")
        p.reset()
        verify(!p.catholic.hours)
    }
    Component { id: oldPrayerComp; Settings { category: "prayer"; property bool enabled: false; property string lastPlace: "" } }
    Component { id: oldCatholicComp; Settings { category: "catholic"; property bool hours: false } }

    function test_reset_keeps_the_last_country() {
        const p = createTemporaryObject(prefsComp, tc, { location: tc.file + "-country" })
        p.weather.lastCountry = "BR"
        p.reset()
        compare(p.weather.lastCountry, "BR")
    }

    function test_island_and_addon_heights_are_independent() {
        const p = createTemporaryObject(prefsComp, tc, { location: tc.file + "-heights" })
        compare(p.addonHeight, 32)
        // A setup from before the addons had their own: both as the island was.
        p.shape.height = 44
        compare(p.addonHeight, 44)
        p.setIslandHeight(60)
        compare(p.shape.height, 60)
        compare(p.addonHeight, 44)
        p.shape.addonHeight = 24
        compare(p.shape.height, 60)
        compare(p.addonHeight, 24)
        p.reset()
        compare(p.addonHeight, 32)
        p.shape.addonHeight = 50
        compare(p.shape.height, 32)
    }

    function test_resetting_the_sizes_leaves_the_rest() {
        const p = createTemporaryObject(prefsComp, tc, { location: tc.file + "-sizes" })
        compare([p.shape.openWidth, p.shape.openHeight], [860, 420])
        verify(!p.ownSizes)
        p.setIslandHeight(50)
        p.shape.addonHeight = 28
        p.shape.idleWidth = 300
        p.shape.openWidth = 1000
        p.shape.openHeight = 600
        p.shape.radius = 4
        p.style.look = "rect"
        verify(p.ownSizes)
        p.resetSizes()
        verify(!p.ownSizes)
        compare([p.shape.height, p.shape.idleWidth, p.shape.openWidth, p.shape.openHeight], [32, 180, 860, 420])
        compare([p.shape.addonHeight, p.shape.radius, p.style.look], [28, 4, "rect"])
    }

    function test_reset_keeps_calendars() {
        const p = createTemporaryObject(prefsComp, tc)
        p.calendar.icsUrls = ["https://a.example/x.ics"]
        p.shape.idleWidth = 220
        p.behaviour.openOnHover = true
        p.reset()
        compare(p.shape.idleWidth, 180)
        compare(p.behaviour.openOnHover, false)
        compare(L.toList(p.calendar.icsUrls), ["https://a.example/x.ics"])
    }
}
