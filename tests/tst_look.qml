import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/logic.js" as L

// The shared look of the Waldrich desktop, on the island.
Item {
    id: stage
    width: 1100
    height: 900

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-look-test-" + Date.now()
    property int count: 0
    function look(mode, accent, props) {
        return Object.assign({ mode: mode, applied: true, reducedMotion: false, highContrast: false,
                               colors: { accent: accent, onAccent: "#1d1d1f", link: accent } }, props)
    }

    Component { id: prefsComp; Prefs {} }
    Component { id: winComp; SettingsWindow { page: 0; visible: true; height: 1600 } }
    Component { id: islandComp; Island { x: 100; y: 0; systemControls: false } }
    Component { id: barsComp; Bars {} }
    Component { id: popupBarComp; AddonBar { width: 1000; height: 700 } }
    Component {
        id: oldStyleComp
        Settings {
            category: "style"
            property string accent
            property string theme
            property int opacity
        }
    }

    TestCase {
        id: tc
        name: "Look"
        when: windowShown

        function init() { failOnWarning(/ReferenceError|Binding loop/) }
        function cleanup() { Motion.asked = false }
        function make(props) {
            return createTemporaryObject(prefsComp, stage, Object.assign({ location: stage.file + "-" + ++stage.count }, props))
        }

        function test_follows_the_look_live() {
            const p = make()
            // Without one, its own settings as always.
            compare([p.accent, p.accentInk, p.theme], ["#0a84ff", "#ffffff", "dark"])
            p.look = look("light", "#d97757")
            compare([p.accent, p.accentInk, p.theme], ["#d97757", "#1d1d1f", "light"])
            p.look = look("dark", "#30d158")
            compare([p.accent, p.theme], ["#30d158", "dark"])
            // Nothing of it is saved as if it had been chosen here.
            compare([p.style.accent, p.style.theme], ["#0a84ff", "dark"])
            p.look = {}
            compare([p.accent, p.accentInk, p.theme], ["#0a84ff", "#ffffff", "dark"])
        }

        function test_choices_from_before_stay() {
            const location = stage.file + "-old"
            const old = oldStyleComp.createObject(stage, { location: location })
            old.accent = "#FF375F"
            old.theme = "system"
            old.opacity = 55
            old.sync()
            old.destroy()
            wait(50)
            const p = make({ location: location, look: look("light", "#d97757") })
            compare([p.accent, p.accentInk, p.theme], ["#FF375F", "#ffffff", "system"])
            compare(p.style.opacity, 55)
        }

        // Settings writes the defaults to the file by itself.
        function test_a_saved_default_is_not_a_choice() {
            const location = stage.file + "-default"
            const old = oldStyleComp.createObject(stage, { location: location })
            old.accent = "#0a84ff"
            old.theme = "dark"
            old.sync()
            old.destroy()
            wait(50)
            const p = make({ location: location, look: look("light", "#d97757") })
            compare([p.accent, p.theme], ["#d97757", "light"])
        }

        function test_choosing_over_the_look() {
            const location = stage.file + "-choice"
            const p = prefsComp.createObject(stage, { location: location, look: look("light", "#d97757") })
            // The defaults too, on purpose.
            p.chooseAccent("#0a84ff")
            p.chooseTheme("dark")
            compare([p.accent, p.accentInk, p.theme], ["#0a84ff", "#ffffff", "dark"])
            wait(700)
            p.destroy()
            const again = make({ location: location, look: look("light", "#d97757") })
            compare([again.accent, again.theme], ["#0a84ff", "dark"])
            again.chooseAccent("")
            compare([again.accent, again.theme], ["#d97757", "dark"])
            again.chooseTheme("")
            compare(again.theme, "light")
            again.chooseAccent("#ff375f")
            compare(again.accent, "#ff375f")
            again.reset()
            compare([again.accent, again.theme], ["#d97757", "light"])
        }

        function test_settings_offer_to_follow() {
            const p = make()
            const win = createTemporaryObject(winComp, stage, { prefs: p })
            waitForRendering(win.contentItem)
            const box = findChild(win.contentItem, "followAccent")
            const picker = findChild(win.contentItem, "themePicker")
            verify(!box.visible)
            compare([picker.count, picker.currentText], [3, "Dark"])
            p.look = look("light", "#d97757")
            tryCompare(box, "visible", true)
            verify(box.checked)
            compare([picker.count, picker.currentText], [4, "Follow Waldrich"])
            // Off keeps the colour it has.
            mouseClick(box)
            verify(!p.followsAccent)
            compare(p.accent, "#d97757")
            mouseClick(box)
            verify(p.followsAccent)
            picker.incrementCurrentIndex()
            picker.activated(picker.currentIndex)
            verify(!p.followsTheme)
            compare([p.theme, picker.currentText], ["dark", "Dark"])
            p.chooseTheme("")
            compare(picker.currentText, "Follow Waldrich")
            p.look = {}
            tryCompare(box, "visible", false)
            compare([picker.count, picker.currentText], [3, "Dark"])
        }

        function test_high_contrast() {
            for (const [light, custom] of [[false, ""], [true, ""], [false, "#1e1033"], [false, "#fff4dc"]]) {
                const c = L.themeColors(light, custom, true)
                for (const role of ["windowText", "text", "placeholderText"])
                    verify(L.contrastRatio(c[role], c.window) >= 7, role + " on " + c.window)
                verify(L.contrastRatio(c.dark, c.window) >= 3, "lines on " + c.window)
            }
            const island = createTemporaryObject(islandComp, stage)
            compare(island.palette.dark, Qt.color("#333333"))
            island.highContrast = true
            compare(island.palette.placeholderText, Qt.color("#e5e9f0"))
        }

        function test_reduced_motion_is_instant() {
            const island = createTemporaryObject(islandComp, stage)
            verify(!Motion.reduced)
            Motion.asked = true
            island.open = true
            compare([island.width, island.height], [island.size.w, island.size.h])
            island.open = false
            compare([island.width, island.height], [island.size.w, island.size.h])
            // What takes several steps gets to its end too, and back.
            island.detachAlerts = true
            island.showAlert({ kind: "notification", title: "Rina", body: "hi", icon: "", desktopEntry: "" }, 600)
            tryCompare(island, "lift", 1, 200)
            compare(island.stretch, 0)
            tryCompare(island, "mode", "idle")
            tryCompare(island, "lift", 0, 200)
        }

        function test_reduced_motion_folds_a_popup_away() {
            const bar = createTemporaryObject(popupBarComp, stage, { addons: [{ id: "date", on: true, side: "left", options: {} }] })
            const popup = findChild(bar, "addonPopup")
            Motion.asked = true
            mouseClick(findChild(bar, "addon-date"))
            tryCompare(popup, "visible", true, 200)
            compare(popup.grown, 1)
            bar.closePopup()
            tryCompare(popup, "visible", false, 200)
        }

        function test_reduced_motion_stops_loops() {
            const bars = createTemporaryObject(barsComp, stage, { running: true })
            const bar = findChild(bars, "bar0")
            tryVerify(() => bar.height > 5)
            Motion.asked = true
            const still = bar.height
            wait(150)
            compare(bar.height, still)
            // The sound itself still moves them.
            bars.level = 1
            verify(bar.height > 10)
        }
    }
}
