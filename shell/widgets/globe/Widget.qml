import QtQuick
import qs.core
import qs.parts
import qs.widgets
import qs.services as II

Base {
    id: root
    reads: opt("traffic") || opt("follow")
    readonly property real size: opt("size")
    implicitWidth: size; implicitHeight: size + (opt("words") ? 26 : 0)
    readonly property real open: pulse.built
    readonly property var places: opt("places") ? II.Weather.all.filter(p => p.where && isFinite(p.where[0])).map(p => ({ name: p.city, temp: p.temp, lat: p.where[0] * Math.PI / 180, lon: p.where[1] * Math.PI / 180 })) : []
    readonly property real middle: places.length ? places.reduce((a, p) => a + p.lon, 0) / places.length : 0
    readonly property real flow: Math.max(Readings.level("down"), Readings.level("up"))
    property real wander: 0
    // It sways around your places; with much traffic further and faster.
    readonly property real turn: places.length ? middle + Math.sin(wander) * 1.1 : wander
    readonly property real tip: 0.42
    property real run: 0
    readonly property var sun: {
        const n = Clock.now, noon = (n.getUTCHours() + n.getUTCMinutes() / 60) / 24, day = (Date.UTC(n.getUTCFullYear(), n.getUTCMonth(), n.getUTCDate()) - Date.UTC(n.getUTCFullYear(), 0, 0)) / 864e5
        return Qt.vector2d((0.5 - noon) * 2 * Math.PI, -0.409 * Math.cos(2 * Math.PI / 365 * (day + 10)))
    }
    Pulse {
        id: pulse
        buildSeconds: 1.2
        behind: root.still
        onBeat: s => { root.wander += s * root.opt("spin") * (0.5 + (root.opt("follow") ? 2.5 * root.flow : 0)); root.run += s * (0.15 + 1.6 * root.flow); if (lines.visible && root.places.length > 1) lines.requestPaint() }
    }
    function project(lon, lat, up) {
        const l = lon - turn, x = Math.cos(lat) * Math.sin(l), y = Math.sin(lat), z = Math.cos(lat) * Math.cos(l), c = Math.cos(tip), s = Math.sin(tip), k = size / 2 * 0.86 * (1 + (up ?? 0))
        return [size / 2 + x * k, size / 2 - (y * c - z * s) * k, z * c + y * s]
    }
    ShaderEffect {
        width: root.size; height: root.size
        property real turn: root.turn
        property real tip: root.tip
        property real open: root.open
        property real px: 1.7 / width
        property vector2d sun: root.sun
        property color colA: root.tone
        property color colB: Theme.peri
        property var land: Image { source: Qt.resolvedUrl("../../assets/land.png"); visible: false }
        fragmentShader: Qt.resolvedUrl("../../shaders/globe.frag.qsb")
    }
    Canvas {
        id: lines
        width: root.size; height: root.size; visible: root.opt("traffic") && root.open >= 1
        onPaint: {
            const g = getContext("2d"), all = root.places, home = all[0]
            g.reset(); if (!home) return
            for (let i = 1; i < all.length; ++i) {
                const p = all[i], way = f => root.project(home.lon + (p.lon - home.lon) * f, home.lat + (p.lat - home.lat) * f, Math.sin(f * Math.PI) * Math.min(0.35, 0.04 + Math.hypot(p.lon - home.lon, p.lat - home.lat) * 0.4))
                g.beginPath(); g.strokeStyle = Qt.alpha(root.tone, 0.5); g.lineWidth = 1.2
                for (let k = 0; k <= 16; ++k) { const q = way(k / 16); if (q[2] < 0) continue; k ? g.lineTo(q[0], q[1]) : g.moveTo(q[0], q[1]) }
                g.stroke()
                const f = (root.run + i * 0.37) % 1, q = way(i % 2 ? f : 1 - f)
                if (q[2] > 0) { g.fillStyle = "white"; g.beginPath(); g.arc(q[0], q[1], 2.2, 0, 6.3); g.fill() }
            }
        }
    }
    Repeater {
        model: root.places
        Item {
            required property var modelData
            required property int index
            readonly property var at: root.project(modelData.lon, modelData.lat)
            x: at[0]; y: at[1]; opacity: at[2] > 0.1 ? root.open : 0
            Rectangle { anchors.centerIn: parent; width: 7; height: 7; rotation: 45; color: "transparent"; border { width: 1.5; color: Theme.rose } }
            // Places that lie close together step aside, one below the other.
            readonly property int row: { let n = 0; for (let i = 0; i < index; ++i) { const o = root.project(root.places[i].lon, root.places[i].lat); if (Math.hypot(o[0] - at[0], o[1] - at[1]) < 26) ++n } return n }
            Label { visible: root.opt("words"); x: 12; y: -7 + parent.row * 13; text: parent.modelData.name + "  " + parent.modelData.temp; font.pixelSize: 10; track: 0.4; color: Theme.fg }
        }
    }
    Label { visible: root.opt("words"); anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } text: "↓ " + Readings.show("down") + "   ↑ " + Readings.show("up") + "   " + (Readings.r.links?.length ?? 0) + " LINKS"; font.pixelSize: 10; track: 1.2; color: root.tone }
}
