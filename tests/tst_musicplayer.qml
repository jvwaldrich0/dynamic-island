import QtQuick
import QtTest
import "../qml"
import "../qml/logic.js" as L

Rectangle {
    id: stage
    width: 860
    height: 330
    color: "#ff0000"

    Component {
        id: playerComp
        MusicPlayer {
            anchors.fill: parent
            clock: LivePosition {}
            palette.window: "#000000"
        }
    }

    // In place of SongFinder.
    component Finder: QtObject {
        property bool microphone: false
        property string missing: ""
        property string state: ""
        property real progress: 0
        property string title: ""
        property string artist: ""
        property string link: ""
        property string problem: ""
        property var calls: []
        function start() { calls = calls.concat(["start"]); if (!missing) state = "listening" }
        function stop() { calls = calls.concat(["stop"]); state = "" }
        function clear() { calls = calls.concat(["clear"]); title = artist = link = problem = "" }
    }
    Component { id: finderComp; Finder {} }
    SignalSpy { id: spy }

    TestCase {
        name: "MusicPlayer"
        when: windowShown

        // The island can be see-through, so the tab must not paint a background of its own.
        function test_backdrop_leaves_the_edges_see_through() {
            const player = { playbackStatus: L.Status.Playing, track: "Evaluasi", artist: "Hindia", album: "", identity: "Brave",
                canRaise: false, canSeek: true, canGoNext: true, canGoPrevious: true, volume: 0.5, position: 0, length: 241000000 }
            const cover = "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'><rect width='8' height='8' fill='blue'/></svg>"
            const music = createTemporaryObject(playerComp, stage, { player: player, artUrl: cover })
            tryVerify(() => findChild(music, "musicBackdrop").visible)
            waitForRendering(music)
            const shot = grabImage(stage)
            for (const [x, y] of [[1, 1], [858, 1], [1, 328], [858, 328], [430, 1], [1, 165]])
                compare(shot.pixel(x, y), Qt.color("#ff0000"), x + "," + y)
        }

        function test_whats_playing_only_when_turned_on() {
            const music = createTemporaryObject(playerComp, stage)
            verify(!findChild(music, "songCard").visible)
            const finder = createTemporaryObject(finderComp, stage)
            music.finder = finder
            const button = findChild(music, "songFind")
            verify(button.visible)
            compare(button.text, "What's playing?")
            // Beside a song it's only the icon, and in the tab's corner.
            music.player = { playbackStatus: L.Status.Playing, track: "Evaluasi", artist: "Hindia", album: "", identity: "Brave", canRaise: false, canSeek: true,
                canGoNext: true, canGoPrevious: true, volume: 0.5, position: 0, length: 241000000 }
            compare(button.text, "")
            compare(finder.calls, [])
            // The answer never lies over the song's name.
            const about = findChild(music, "aboutSong"), card = findChild(music, "songCard"), before = about.width
            finder.title = "Paper Lanterns"
            verify(about.mapToItem(music, about.width, 0).x < card.x)
            finder.clear()
            compare(about.width, before)
        }
        function test_asking_and_the_answer() {
            const music = createTemporaryObject(playerComp, stage), finder = createTemporaryObject(finderComp, stage)
            music.finder = finder
            waitForRendering(music)
            mouseClick(findChild(music, "songFind"))
            compare(finder.calls, ["start"])
            compare(findChild(music, "songTitle").text, "Listening to this computer…")
            finder.progress = 0.5
            waitForRendering(music)
            verify(findChild(music, "songProgress").width > 50)
            mouseClick(findChild(music, "songStop"))
            compare(finder.calls[1], "stop")
            // The answer is only ever text.
            finder.title = "Paper <b>Lanterns</b>"
            finder.artist = "The Quiet & Hours"
            compare(findChild(music, "songTitle").textFormat, Text.PlainText)
            compare(findChild(music, "songTitle").text, "Paper <b>Lanterns</b>")
            verify(!findChild(music, "songPage").visible)
            finder.link = "https://www.shazam.com/track/1"
            waitForRendering(music)
            spy.target = music
            spy.signalName = "linkRequested"
            spy.clear()
            wait(50)
            compare(spy.count, 0)
            mouseClick(findChild(music, "songPage"))
            compare(spy.signalArguments[0][0], "https://www.shazam.com/track/1")
            mouseClick(findChild(music, "songSearch"))
            compare(spy.signalArguments[1][0], "https://duckduckgo.com/?q=Paper%20%3Cb%3ELanterns%3C%2Fb%3E%20The%20Quiet%20%26%20Hours")
            spy.signalName = "copyRequested"
            spy.clear()
            mouseClick(findChild(music, "songCopy"))
            compare(spy.signalArguments[0][0], "Paper <b>Lanterns</b> – The Quiet & Hours")
            mouseClick(findChild(music, "songClose"))
            compare(finder.title, "")
            verify(findChild(music, "songFind").visible)
        }
        function test_it_listens_only_while_its_seen() {
            const music = createTemporaryObject(playerComp, stage), finder = createTemporaryObject(finderComp, stage)
            music.finder = finder
            finder.start()
            music.visible = false
            compare(finder.state, "")
            music.visible = true
            finder.start()
            music.destroy()
            tryCompare(finder, "state", "")
        }
        function test_what_is_missing_is_said_when_asked() {
            const music = createTemporaryObject(playerComp, stage), finder = createTemporaryObject(finderComp, stage, { missing: "It needs SongRec." })
            music.finder = finder
            waitForRendering(music)
            verify(findChild(music, "songFind").visible)
            mouseClick(findChild(music, "songFind"))
            compare(findChild(music, "songArtist").text, "It needs SongRec.")
        }
    }
}
