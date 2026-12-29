import QtQuick

// The Jobs addon's popup: everything that runs.
Column {
    id: card
    // JobsModel.summary.
    property var jobs: ({ shown: [], count: 0, percent: 0 })
    property real maxHeight: 600
    signal cancelled(var job)

    Text {
        objectName: "jobsNone"
        visible: card.jobs.count === 0
        text: "Nothing is running"
        color: palette.placeholderText
        font.pixelSize: 12
    }
    Flickable {
        width: parent.width
        height: Math.min(list.height, card.maxHeight)
        contentHeight: list.height
        interactive: contentHeight > height
        clip: interactive
        visible: card.jobs.count > 0
        Column {
            id: list
            width: parent.width
            Repeater {
                // By count: a row stays under the pointer while its numbers change.
                model: card.jobs.count
                delegate: JobRow {
                    required property int index
                    width: list.width
                    job: card.jobs.shown[index] || ({})
                    alone: card.jobs.count === 1
                    onCancelled: card.cancelled(job)
                }
            }
        }
    }
}
