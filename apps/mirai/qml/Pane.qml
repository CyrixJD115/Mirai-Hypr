import QtQuick

// A window in a small film, on a part of its parent. It comes and goes in one
// of Hyprland's own ways while `s` goes from 0 to 1, and may overshoot.
Rectangle {
    id: root
    property real px: 0
    property real py: 0
    property real pw: 1
    property real ph: 1
    property real s: 1
    /// The way, and for `popin` how large it begins.
    property var how: ["fade", 1]
    property real a: 1
    property real dx: 0
    property real dy: 0
    property color tone: Look.accent
    readonly property string kind: how[0]
    readonly property real w: (parent?.width ?? 0) * pw
    readonly property real h: (parent?.height ?? 0) * ph
    readonly property real grown: kind === "popin" ? how[1] + (1 - how[1]) * s : 1
    width: Math.max(0, w * grown); height: Math.max(0, h * (kind === "gnomed" ? s : grown))
    x: (parent?.width ?? 0) * px + (w - width) / 2 + dx
    y: (parent?.height ?? 0) * py + (h - height) / 2 + dy + (kind === "slide" ? (1 - s) * (parent?.height ?? 0) : 0)
    opacity: Math.max(0, Math.min(1, a)) * (kind === "slide" || kind === "gnomed" ? 1 : Math.max(0, Math.min(1, s)))
    visible: opacity > 0.02 && width > 1 && height > 1
    radius: Look.round(5)
    color: Look.mix(Look.bg, Look.line, 0.35)
    border { width: 1.4; color: tone }
    clip: height < h * 0.9
    Rectangle { x: 6; y: 6; width: Math.max(0, parent.width - 12) * 0.5; height: 2; visible: parent.height > 14; color: Look.fade(Look.dim, 0.8) }
    Repeater { // what stands in it, where there is room for that
        model: root.h > 40 ? Math.min(7, Math.floor((root.h - 26) / 11)) : 0
        Rectangle { required property int index; x: 6; y: 18 + index * 11; width: Math.max(0, root.width - 12) * [0.72, 0.9, 0.55, 0.8, 0.64, 0.86, 0.4][index]; height: 2; color: Look.fade(Look.dim, 0.3) }
    }
}
