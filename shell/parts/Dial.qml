import QtQuick
import qs.modules.common
import qs.core

// A numbered or dashed orbit ring. Painted once, then only rotated, so the
// clock costs one small redraw per second.
Canvas {
    id: root
    property real radius: 215
    property real unit: 1
    property bool outer: false
    property color major: Theme.peri
    property color minor: Theme.steel
    property color ink: Theme.dim
    width: (radius + 20 * unit) * 2; height: width
    onMajorChanged: requestPaint()
    onMinorChanged: requestPaint()
    onRadiusChanged: requestPaint()
    onPaint: {
        const g = getContext("2d"), c = width / 2, u = unit
        g.reset(); g.lineCap = "round"; g.textAlign = "center"; g.textBaseline = "middle"
        g.font = Math.round(12 * u) + "px '" + Appearance.font.family.numbers + "'"
        for (let i = 0; i < 60; ++i) {
            const a = i * Math.PI / 30, big = i % 5 === 0
            g.save(); g.translate(c, c); g.rotate(a)
            g.strokeStyle = Qt.alpha(big ? major : minor, big ? 0.7 : 0.45)
            g.lineWidth = (outer ? (big ? 2.5 : 1.3) : (big ? 2 : 1.2)) * u
            g.beginPath()
            if (outer) { const h = (big ? 1.55 : 0.8) * Math.PI / 180; g.arc(0, 0, radius, -h, h) }
            else { const l = (big ? 7.5 : 3) * u; g.moveTo(radius - l, 0); g.lineTo(radius + l, 0) }
            g.stroke()
            if (!outer && big) { g.fillStyle = Qt.alpha(ink, 0.7); g.fillText(String(i).padStart(2, "0"), radius - 28 * u, 0) }
            g.restore()
        }
    }
}
