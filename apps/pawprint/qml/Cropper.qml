import QtQuick
import Rt
import "../den"

// The part that stays. Until it is confirmed nothing has changed.
Item {
    id: root
    property var win
    property real zoom: 1
    property real wide: 0
    property real tall: 0
    property var r: ({ x: 0, y: 0, w: wide, h: tall })
    property var from: null
    property string grip: ""
    signal done()
    width: wide * zoom; height: tall * zoom
    function begin(crop) { r = crop ? { x: crop[0], y: crop[1], w: crop[2], h: crop[3] } : { x: 0, y: 0, w: wide, h: tall } }
    function put(l, t, e, b) {
        const x = Math.round(Math.max(0, Math.min(l, e))), y = Math.round(Math.max(0, Math.min(t, b)));
        r = { x: x, y: y, w: Math.max(1, Math.round(Math.min(wide, Math.max(l, e))) - x), h: Math.max(1, Math.round(Math.min(tall, Math.max(t, b))) - y) };
    }
    function press(name, x, y) { from = { x: x / zoom, y: y / zoom, r: Object.assign({}, r) }; grip = name }
    function pull(x, y, mods) {
        if (!from) return;
        const q = from.r, dx = x / zoom - from.x, dy = y / zoom - from.y;
        if (grip === "new") { put(from.x, from.y, x / zoom, y / zoom); return }
        if (grip === "move") { const nx = Math.max(0, Math.min(wide - q.w, q.x + dx)), ny = Math.max(0, Math.min(tall - q.h, q.y + dy)); put(nx, ny, nx + q.w, ny + q.h); return }
        let l = q.x, t = q.y, e = q.x + q.w, b = q.y + q.h;
        if (grip.includes("w")) l += dx;
        if (grip.includes("e")) e += dx;
        if (grip.includes("n")) t += dy;
        if (grip.includes("s")) b += dy;
        if (mods & Qt.ShiftModifier) {
            const w = Math.abs(e - l), h = Math.abs(b - t), k = grip.length === 1 ? (/[we]/.test(grip) ? w / q.w : h / q.h) : Math.max(w / q.w, h / q.h);
            if (grip.includes("w")) l = e - q.w * k; else e = l + q.w * k;
            if (grip.includes("n")) t = b - q.h * k; else b = t + q.h * k;
        }
        put(l, t, e, b);
    }
    function nudge(dx, dy, size) { if (size) put(r.x, r.y, r.x + r.w + dx, r.y + r.h + dy); else { const x = Math.max(0, Math.min(wide - r.w, r.x + dx)), y = Math.max(0, Math.min(tall - r.h, r.y + dy)); put(x, y, x + r.w, y + r.h) } }
    function apply() { win.ask("crop", [r.x, r.y, r.w, r.h]).then(() => done()) }
    component Dark: Rectangle { color: Look.ink; opacity: 0.66 }
    readonly property real l: r.x * zoom
    readonly property real t: r.y * zoom
    readonly property real w: r.w * zoom
    readonly property real h: r.h * zoom
    Dark { width: parent.width; height: root.t }
    Dark { y: root.t + root.h; width: parent.width; height: parent.height - y }
    Dark { y: root.t; width: root.l; height: root.h }
    Dark { x: root.l + root.w; y: root.t; width: parent.width - x; height: root.h }
    MouseArea {
        objectName: "cropper"
        anchors.fill: parent
        hoverEnabled: true; preventStealing: true
        readonly property bool within: mouseX >= root.l && mouseX < root.l + root.w && mouseY >= root.t && mouseY < root.t + root.h && (root.r.w < root.wide || root.r.h < root.tall)
        cursorShape: within ? Qt.SizeAllCursor : Qt.CrossCursor
        onPressed: m => root.press(within ? "move" : "new", m.x, m.y)
        onPositionChanged: m => { if (pressed && (root.grip !== "new" || Math.hypot(m.x / root.zoom - root.from.x, m.y / root.zoom - root.from.y) * root.zoom > 4)) root.pull(m.x, m.y, m.modifiers) }
        onReleased: root.from = null
        onDoubleClicked: root.apply()
    }
    Item {
        x: root.l; y: root.t; width: root.w; height: root.h
        Reticle { anchors.fill: parent }
        Repeater { model: 2; Rectangle { required property int index; x: root.w * (index + 1) / 3; width: 1; height: root.h; color: Look.fade(Look.fg, root.from ? 0.35 : 0.12) } }
        Repeater { model: 2; Rectangle { required property int index; y: root.h * (index + 1) / 3; height: 1; width: root.w; color: Look.fade(Look.fg, root.from ? 0.35 : 0.12) } }
        Handles { anchors.fill: parent; title: "crop "; room: root; onPressed: (name, x, y) => root.press(name, x, y); onPulled: (name, x, y, mods) => root.pull(x, y, mods); onReleased: root.from = null }
    }
}
