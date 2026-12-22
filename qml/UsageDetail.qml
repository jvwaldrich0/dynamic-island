import QtQuick
import "addons.js" as A

// Every limit of every account, under the AI usage block while it's pointed at.
Column {
    id: detail
    property var accounts: []
    property bool remaining: false
    property real now: Date.now()
    spacing: 14

    Repeater {
        model: detail.accounts
        delegate: Column {
            id: account
            required property var modelData
            width: detail.width
            spacing: 8
            Item {
                width: parent.width
                height: title.implicitHeight
                Text {
                    id: title
                    width: parent.width - plan.implicitWidth - 8
                    text: account.modelData.name || account.modelData.from || ""
                    elide: Text.ElideRight
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Text {
                    id: plan
                    anchors.right: parent.right
                    text: account.modelData.plan || ""
                    color: palette.placeholderText
                    font.pixelSize: 11
                }
            }
            Text {
                visible: account.modelData.status !== "ok"
                width: parent.width
                wrapMode: Text.WordWrap
                text: account.modelData.status === "expired" ? "Sign in to " + (account.modelData.from === "Claude" ? "Claude Code" : account.modelData.from) + " again" : "No new reading; these may be old"
                color: "#ff9f0a"
                font.pixelSize: 11
            }
            Text {
                objectName: "usageRead"
                visible: text !== ""
                text: A.readText(account.modelData.readAt || 0, detail.now)
                color: palette.placeholderText
                font.pixelSize: 11
            }
            Repeater {
                model: account.modelData.limits || []
                delegate: Column {
                    id: limit
                    required property var modelData
                    width: detail.width
                    spacing: 4
                    Item {
                        width: parent.width
                        height: label.implicitHeight
                        Text {
                            id: label
                            text: A.limitName(limit.modelData)
                            color: palette.text
                            font.pixelSize: 11
                        }
                        Text {
                            anchors.right: percent.left
                            anchors.rightMargin: 8
                            objectName: "usageReset"
                            // The shorter one, after \x9C, takes over where the block had little room to widen.
                            readonly property string when: A.resetText(limit.modelData.resetsAt, detail.now)
                            text: when + "\x9C" + when.replace("resets in ", "")
                            width: Math.max(0, parent.width - label.implicitWidth - percent.width - 20)
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            color: palette.placeholderText
                            font.pixelSize: 11
                        }
                        Text {
                            id: percent
                            anchors.right: parent.right
                            width: 32
                            horizontalAlignment: Text.AlignRight
                            text: A.percentText(limit.modelData, detail.remaining)
                            color: palette.windowText
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                    Rectangle {
                        width: parent.width
                        height: 5
                        radius: 2.5
                        color: palette.dark
                        Rectangle {
                            readonly property real part: Math.max(0, Math.min(100, limit.modelData.percent || 0)) / 100
                            visible: part > 0
                            width: Math.max(height, parent.width * part)
                            height: parent.height
                            radius: height / 2
                            color: A.usageColor(limit.modelData.percent, account.modelData.tint)
                        }
                    }
                }
            }
        }
    }
}
