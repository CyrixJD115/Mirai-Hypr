import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    readonly property bool cpu: opt("by") === "cpu"
    readonly property var hardest: [...(Readings.r.top ?? [])].sort((a, b) => cpu ? b.cpu - a.cpu : b.memory - a.memory).slice(0, opt("count"))
    readonly property real most: Math.max(0.0001, ...hardest.map(t => cpu ? t.cpu : t.memory))
    implicitWidth: opt("width"); implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 4
        Title { width: parent.width; text: "Busiest"; tone: root.tone; side: (Readings.r.tasks ?? 0) + " running" }
        Repeater {
            model: root.opt("count")
            Meter {
                required property int index
                readonly property var one: root.hardest[index] ?? null
                width: col.width; tone: index ? root.tone : Theme.amber; opacity: one ? 1 : 0
                name: one?.name ?? ""; said: !one ? "" : root.cpu ? Math.round(one.cpu * 100) + "%" : Readings.size(one.memory)
                value: one ? (root.cpu ? one.cpu : one.memory) / root.most : 0
            }
        }
    }
}
