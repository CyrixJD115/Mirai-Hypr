import QtQuick
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    implicitWidth: opt("width"); implicitHeight: opt("height") + 24
    Row {
        spacing: 18
        Repeater { model: [root.opt("a"), root.opt("b")].filter(k => k !== "none"); Row {
            id: one
            required property string modelData
            required property int index
            readonly property color hue: index ? Theme.amber : root.tone
            spacing: 9
            Label { sign: true; text: Readings.names[one.modelData] ?? ""; px: 10; track: 1.4; color: one.hue }
            Label { text: Readings.show(one.modelData); px: 10; track: 1.4; color: one.hue } // kB/s stays kB/s
        } }
    }
    Canvas {
        id: c
        y: 22; width: parent.width; height: root.opt("height")
        readonly property var past: Readings.past
        onPastChanged: requestPaint()
        onPaint: {
            const g = getContext("2d"); g.reset()
            g.strokeStyle = Qt.alpha(root.tone, 0.09); g.lineWidth = 1; g.beginPath()
            for (let i = 0; i <= 24; ++i) { const x = Math.round(i / 24 * (width - 1)) + 0.5; g.moveTo(x, 0); g.lineTo(x, height) }
            for (let i = 0; i <= 8; ++i) { const y = Math.round(i / 8 * (height - 1)) + 0.5; g.moveTo(0, y); g.lineTo(width, y) }
            g.stroke()
            for (const [k, col] of [[root.opt("b"), Theme.amber], [root.opt("a"), root.tone]]) {
                const p = past[k]; if (!p?.length) continue
                const at = i => [width - (p.length - 1 - i) / 59 * width, height - 3 - p[i] * (height - 6)]
                g.beginPath(); p.forEach((_, i) => { const q = at(i); i ? g.lineTo(q[0], q[1]) : g.moveTo(q[0], q[1]) })
                g.strokeStyle = Qt.alpha(col, 0.16); g.lineWidth = 3; g.stroke(); g.strokeStyle = col; g.lineWidth = 1; g.stroke()
                const e = at(p.length - 1); g.lineTo(e[0], height); g.lineTo(at(0)[0], height); g.fillStyle = Qt.alpha(col, 0.08); g.fill()
                g.fillStyle = "white"; g.beginPath(); g.arc(e[0] - 2, e[1], 2.4, 0, 6.3); g.fill()
            }
        }
    }
}
