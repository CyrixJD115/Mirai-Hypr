import QtQuick
import "."

// Down above the line, up below it.
Canvas {
    id: root
    property var downs: []
    property var ups: []
    property real at: -1 // 0 to 1: a moment that is looked at
    onDownsChanged: requestPaint()
    onAtChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const g = getContext("2d"), n = downs.length, mid = height * 0.6
        g.reset(); if (n < 2) return
        const top = Math.max(2e4, ...downs), low = Math.max(2e4, ...ups)
        const side = (list, most, sign, room, c) => {
            const y = v => mid - sign * Math.sqrt(v / most) * room
            g.beginPath(); g.moveTo(0, mid); list.forEach((v, i) => g.lineTo(i / (n - 1) * width, y(v))); g.lineTo(width, mid); g.closePath()
            g.fillStyle = Qt.alpha(c, 0.2); g.fill()
            g.beginPath(); list.forEach((v, i) => i ? g.lineTo(i / (n - 1) * width, y(v)) : g.moveTo(0, y(v)))
            g.strokeStyle = c; g.lineWidth = 1.2; g.stroke()
        }
        side(downs, top, 1, mid - 2, Look.accent); side(ups, low, -1, height - mid - 2, Look.warm)
        if (at >= 0) { g.fillStyle = Look.fg; g.fillRect(at * width - 0.5, 0, 1.5, height) }
    }
}
