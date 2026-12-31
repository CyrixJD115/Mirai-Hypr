import QtQuick
import qs.modules.common
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    readonly property real size: opt("size")
    implicitWidth: size; implicitHeight: size + 22
    // The same computer is always at the same place.
    function hash(s) { let h = 7; for (let i = 0; i < s.length; ++i) h = (h * 31 + s.charCodeAt(i)) % 100003; return h / 100003 }
    readonly property var links: Readings.r.links ?? []
    property var first: ({}) // when each was first seen
    property real sweep: 0
    onLinksChanged: { const f = {}; for (const l of links) f[l.to + l.what] = first[l.to + l.what] ?? pulse.t; first = f; if (!Motion.allowed) c.requestPaint() }
    Pulse { id: pulse; behind: root.still; onBeat: s => { root.sweep = (root.sweep + s * root.opt("spin")) % 6.2831853; c.requestPaint() } }
    Canvas {
        id: c
        width: root.size; height: root.size
        onPaint: {
            const g = getContext("2d"), m = width / 2, R = m - 4, t = pulse.t; g.reset()
            g.strokeStyle = Qt.alpha(root.tone, 0.3); g.lineWidth = 1
            for (const k of [0.33, 0.66]) { g.beginPath(); g.arc(m, m, R * k, 0, 6.3); g.stroke() }
            g.beginPath(); g.moveTo(m - R, m); g.lineTo(m + R, m); g.moveTo(m, m - R); g.lineTo(m, m + R); g.stroke()
            g.strokeStyle = root.tone; g.lineWidth = 1.6; g.beginPath(); g.arc(m, m, R, 0, 6.3); g.stroke()
            g.lineWidth = 1; g.beginPath(); for (let i = 0; i < 72; ++i) { const a = i / 72 * 6.2832, k = i % 6 ? 0.965 : 0.92; g.moveTo(m + R * k * Math.cos(a), m + R * k * Math.sin(a)); g.lineTo(m + R * Math.cos(a), m + R * Math.sin(a)) } g.stroke()
            for (let i = 0; i < 26; ++i) { g.fillStyle = Qt.alpha(root.tone, 0.16 * (1 - i / 26)); g.beginPath(); g.moveTo(m, m); g.arc(m, m, R, root.sweep - (i + 1) * 0.035, root.sweep - i * 0.035); g.closePath(); g.fill() }
            const told = {}
            g.font = "9px '" + Appearance.font.family.label + "'"
            for (const l of root.links) {
                const a = root.hash(l.to) * 6.2832, r = R * (0.22 + 0.7 * root.hash(l.to + l.what)), x = m + r * Math.cos(a), y = m + r * Math.sin(a)
                const since = ((root.sweep - a) % 6.2832 + 6.2832) % 6.2832, lit = Math.max(0.3, 1 - since / 4), age = t - (root.first[l.to + l.what] ?? -99)
                g.fillStyle = Qt.alpha(l.what === "https" ? root.tone : l.what === "ssh" ? Theme.mint : Theme.peri, lit); g.beginPath(); g.arc(x, y, 2.6, 0, 6.3); g.fill()
                if (age < 3) { g.strokeStyle = Qt.alpha(Theme.rose, 1 - age / 3); g.beginPath(); g.arc(x, y, 3 + age * 8, 0, 6.3); g.stroke() }
                if (root.opt("names") && !told[l.what]) { told[l.what] = 1; g.fillStyle = Qt.alpha(Theme.fg, 0.75); g.textAlign = x > m ? "right" : "left"; g.fillText(l.what, x + (x > m ? -6 : 6), y + 3) }
            }
        }
    }
    Label { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } sign: true; text: root.links.length + " connections · " + new Set(root.links.map(l => l.to)).size + " computers"; font.pixelSize: 9; track: 1.4; color: root.tone }
}
