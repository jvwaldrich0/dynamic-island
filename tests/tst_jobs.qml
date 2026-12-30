import QtQuick
import QtTest
import "../qml"

TestCase {
    id: tc
    name: "Jobs"

    property real t: 0

    Component {
        id: jobsComp
        JobsModel { now: () => tc.t }
    }

    SignalSpy { id: finishedSpy; signalName: "finished" }
    SignalSpy { id: failedSpy; signalName: "failed" }

    function make() {
        const m = createTemporaryObject(jobsComp, tc)
        finishedSpy.clear()
        failedSpy.clear()
        finishedSpy.target = m
        failedSpy.target = m
        return m
    }

    function init() { t = 0 }

    function test_short_job_is_silent() {
        const m = make()
        m.update(":1.131 /jobs/1", { title: "Copying", percent: 50 })
        t = 1500
        m.tick()
        compare(m.summary.count, 0)
        m.end(":1.131 /jobs/1", 0, "")
        compare(finishedSpy.count, 0)
        compare(failedSpy.count, 0)
    }

    function test_finished_job() {
        const m = make()
        m.update(":1.65 /jobs/1", { title: "Downloading", descriptionValue2: "/home/ana/Downloads/a.iso", percent: 40 })
        t = 3000
        m.tick()
        compare(m.summary.count, 1)
        m.end(":1.65 /jobs/1", 0, "")
        compare(finishedSpy.count, 1)
        const job = finishedSpy.signalArguments[0][0]
        compare(job.name, "a.iso")
        compare(job.title, "Downloading")
        compare(job.folder, "file:///home/ana/Downloads")
        compare(m.summary.count, 0)
    }

    function test_the_file_it_made() {
        const m = make()
        compare(m.fileOf({ title: "Downloading", descriptionValue2: "/home/ana/a.png" }), "/home/ana/a.png")
        compare(m.fileOf({ title: "Copying", descriptionValue2: "/home/ana/a.png", totalFiles: 1 }), "/home/ana/a.png")
        compare(m.fileOf({ title: "Copying", descriptionValue2: "/home/ana/a.png", totalFiles: 12 }), "")
        compare(m.fileOf({ title: "Extracting Files", descriptionValue2: "/home/ana/a.png" }), "")
        compare(m.fileOf({ title: "Downloading", descriptionValue2: "https://example.org/a.png" }), "")
        compare(m.fileOf({ title: "Downloading" }), "")
    }

    function test_failed_job() {
        const m = make()
        m.update(":1.131 /jobs/2", { title: "Copying", descriptionValue2: "/run/media/ana/Backup/Photos 2026" })
        t = 3000
        m.end(":1.131 /jobs/2", 129, "Not enough free space")
        compare(finishedSpy.count, 0)
        compare(failedSpy.count, 1)
        compare(failedSpy.signalArguments[0][0].name, "Photos 2026")
        compare(failedSpy.signalArguments[0][1], "Not enough free space")
    }

    // KDE reports a job the user cancelled with error code 1.
    function test_cancelled_job_is_silent() {
        const m = make()
        m.update(":1.131 /jobs/3", { title: "Copying", descriptionValue2: "/run/media/ana/Backup/a.bin" })
        t = 3000
        m.end(":1.131 /jobs/3", 1, "Cancelled")
        compare(finishedSpy.count, 0)
        compare(failedSpy.count, 0)
        compare(Object.keys(m.jobs).length, 0)
    }

    function test_folder_of() {
        const m = make()
        compare(m.folderOf({ destUrl: "file:///run/media/ana/Backup" }), "file:///run/media/ana/Backup")
        compare(m.folderOf({ title: "Downloading", descriptionValue2: "/home/ana/Downloads/a.iso" }), "file:///home/ana/Downloads")
        compare(m.folderOf({ title: "Extracting Files", descriptionValue2: "/home/ana/Github" }), "file:///home/ana/Github")
        compare(m.folderOf({ title: "Downloading", descriptionValue2: "/home/ana/My #1 50%/a.iso" }), "file:///home/ana/My%20%231%2050%25")
        compare(m.folderOf({ title: "Downloading", descriptionValue2: "https://x.org/a.iso" }), "")
    }

    function test_vanished_job_is_dropped() {
        const m = make()
        m.update(":1.131 /jobs/1", { title: "Copying" })
        m.update(":1.131 /jobs/2", { title: "Copying" })
        m.update(":1.65 /jobs/1", { title: "Downloading" })
        t = 3000
        m.dropSender(":1.131")
        m.tick()
        compare(m.summary.count, 1)
        compare(finishedSpy.count, 0)
        compare(failedSpy.count, 0)
    }

    // The alert opens what was made, not the original.
    function test_conversion_says_what_it_made() {
        const m = make()
        m.update(":1.7 /jobs/1", { title: "Convertendo", waldrichJob: "convert", descriptionValue1: "/home/ana/a.png" })
        m.update(":1.7 /jobs/1", { destUrl: "file:///home/ana/a%20b.webp" })
        t = 3000
        m.end(":1.7 /jobs/1", 0, "")
        const job = finishedSpy.signalArguments[0][0]
        compare(job.title, "Converting")
        compare(job.file, "file:///home/ana/a%20b.webp")
        compare(job.folder, "file:///home/ana/a%20b.webp")
    }

    // What a cancel needs to find its app again.
    function test_key_stays_with_the_job() {
        const m = make()
        m.update(":1.65 /jobs/1", { title: "Extracting Files", waldrichCancel: "/a/Job1" })
        m.update(":1.65 /jobs/1", { percent: 40 })
        t = 3000
        m.tick()
        compare(m.summary.shown[0].key, ":1.65 /jobs/1")
        compare(m.summary.shown[0].waldrichCancel, "/a/Job1")
    }

    function test_clear() {
        const m = make()
        m.update(":1.65 /jobs/1", { title: "Downloading" })
        t = 3000
        m.clear()
        m.tick()
        compare(m.summary.count, 0)
    }
}
