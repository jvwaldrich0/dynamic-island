import QtQuick
import QtTest
import "../qml"

TestCase {
    id: tc
    name: "CoverArt"
    when: windowShown
    visible: true
    width: 100
    height: 100

    Component { id: coverComp; CoverArt { width: 80; height: 80; radius: 20 } }

    // Without the graphics card, shader effects draw nothing: the cover was a plain grey square.
    function test_cover_without_shaders() {
        const art = createTemporaryObject(coverComp, tc, { effects: false, source: Qt.resolvedUrl("cover.png") })
        tryVerify(() => {
            const image = grabImage(art)
            return image.red(40, 40) > 180 && image.green(40, 40) < 80
        }, 5000)
        // Rounded: the corner isn't the picture.
        verify(!(grabImage(art).red(1, 1) > 180 && grabImage(art).green(1, 1) < 80))
    }

    // The next song's cover replaces it.
    function test_cover_changes() {
        const art = createTemporaryObject(coverComp, tc, { effects: false })
        wait(50)
        art.source = Qt.resolvedUrl("cover.png")
        tryVerify(() => {
            const image = grabImage(art)
            return image.red(40, 40) > 180 && image.green(40, 40) < 80
        }, 5000)
    }
}
