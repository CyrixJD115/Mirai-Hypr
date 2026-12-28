pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.core
import qs.parts
import "CodexFormat.js" as Format

CodexCard {
    id: chart
    required property var rows
    property bool hourly: false
    readonly property int peak: rows.reduce((best, row, i) => row.tokens > rows[best].tokens ? i : best, 0)
    readonly property real maxTokens: rows[peak]?.tokens || 0
    readonly property int highlight: pointer.hovered
        ? Math.max(0, Math.min(rows.length - 1, Math.floor(pointer.point.position.x / plot.width * rows.length))) : peak
    readonly property var selected: rows[highlight]

    function bucket(row, short) {
        if (!row) return ""
        if (hourly) return String(row.hour).padStart(2, "0") + (short ? "" : ":00")
        const date = new Date(row.dayKey + "T12:00:00")
        return Qt.formatDate(date, short ? (rows.length > 7 ? "d" : "ddd") : "ddd, MMM d")
    }

    Label {
        Layout.fillWidth: true
        text: chart.maxTokens ? (pointer.hovered ? "" : "Peak   ") + chart.bucket(chart.selected, false)
              + "   ·   " + Format.compact(chart.selected.tokens) + " tokens   ·   " + chart.selected.eventCount + " turns"
              : "No recorded activity in this period."
        track: 0
    }
    Item {
        id: plot
        visible: chart.maxTokens > 0
        Layout.fillWidth: true
        implicitHeight: 88
        readonly property real step: width / Math.max(1, chart.rows.length)
        HoverHandler { id: pointer }
        Repeater {
            model: chart.rows
            Item {
                id: bin
                required property int index
                required property var modelData
                readonly property bool selected: index === chart.highlight
                x: index * plot.step
                width: plot.step
                height: plot.height
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(35, plot.step * 0.72)
                    height: Math.max(1, (plot.height - 22) * bin.modelData.tokens / Math.max(chart.maxTokens, 1))
                    y: plot.height - height - 19
                    radius: 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: bin.selected ? Theme.fg : chart.accent }
                        GradientStop { position: 1; color: Qt.alpha(chart.accent, bin.selected ? 1 : 0.38) }
                    }
                }
                Label {
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    text: chart.bucket(bin.modelData, true)
                    visible: bin.index % Math.max(1, Math.ceil(23 / Math.max(1, plot.step))) === 0
                    color: bin.selected ? Theme.fg : Theme.dim
                    track: 0
                    font.pixelSize: 10
                }
            }
        }
    }
}
