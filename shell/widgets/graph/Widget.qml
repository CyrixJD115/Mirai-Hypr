import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: opt("width"); implicitHeight: 120
    property var cpu: []
    property var mem: []
    Timer { interval: 3000; running: !root.still; repeat: true; triggeredOnStart: true; onTriggered: { root.cpu = root.cpu.concat(Sys.cpu).slice(-60); root.mem = root.mem.concat(Sys.mem).slice(-60); paper.requestPaint() } }
    Label { text: "CPU " + Math.round(Sys.cpu * 100) + "%"; color: root.tone; track: 1.5 }
    Label { anchors.right: parent.right; text: "MEM " + Math.round(Sys.mem * 100) + "%"; color: Theme.violet; track: 1.5 }
    Canvas {
        id: paper
        anchors { fill: parent; topMargin: 22 }
        property color a: root.tone
        onAChanged: requestPaint()
        onPaint: {
            const g = getContext("2d"); g.reset()
            for (let i = 1; i < 4; ++i) { g.fillStyle = Qt.alpha(Theme.steel, 0.35); g.fillRect(0, height * i / 4, width, 1) }
            for (const [line, tone] of [[root.mem, Theme.violet], [root.cpu, a]]) {
                if (line.length < 2) continue
                const x = i => width * (i + 60 - line.length) / 59, y = v => height - 2 - v * (height - 4)
                g.beginPath(); g.moveTo(x(0), y(line[0]))
                for (let i = 1; i < line.length; ++i) { const m = (x(i - 1) + x(i)) / 2; g.bezierCurveTo(m, y(line[i - 1]), m, y(line[i]), x(i), y(line[i])) }
                g.strokeStyle = tone; g.lineWidth = 2; g.stroke()
                g.lineTo(x(line.length - 1), height); g.lineTo(x(0), height); g.closePath()
                g.fillStyle = Qt.alpha(tone, 0.12); g.fill()
            }
        }
    }
}
