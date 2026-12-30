import QtQuick

// Any colour: how strong and bright, which hue, and how see-through it is if
// the setting had that.
Item {
    id: root
    property string value: "#808080"
    readonly property bool clear: value.length === 9
    // Qt writes the see-through part first, the settings last.
    readonly property color now: /^#[0-9a-f]{6}/i.test(value) ? value.slice(0, 7) : "#808080"
    property real h: 0
    property real s: 0
    property real v: 0
    property real alpha: 1
    property string sent: ""
    signal chosen(string color)
    height: 190 + (clear ? 32 : 0)
    onValueChanged: if (value !== sent) take()
    Component.onCompleted: take()
    function take() {
        if (now.hsvHue >= 0) h = now.hsvHue; // grey has none: keep the last
        s = now.hsvSaturation; v = now.hsvValue;
        alpha = clear ? parseInt(value.slice(7), 16) / 255 : 1;
    }
    function send() {
        const c = Qt.hsva(Math.min(h, 0.9999), s, v, 1), part = n => Math.round(n * 255).toString(16).padStart(2, "0").toUpperCase();
        sent = "#" + part(c.r) + part(c.g) + part(c.b) + (clear ? part(alpha) : "");
        chosen(sent);
    }
    Rectangle {
        id: field
        width: parent.width - 34; height: 190
        color: Qt.hsva(root.h, 1, 1, 1)
        Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#ffffffff" } GradientStop { position: 1; color: "#00ffffff" } } }
        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#ff000000" } } }
        Rectangle { x: root.s * parent.width - 7; y: (1 - root.v) * parent.height - 7; width: 14; height: 14; radius: 7; color: "transparent"; border { width: 2; color: root.v > 0.55 && root.s < 0.6 ? "#000000" : "#ffffff" } }
        MouseArea {
            anchors.fill: parent; preventStealing: true
            function go(m) { root.s = Math.max(0, Math.min(1, m.x / width)); root.v = 1 - Math.max(0, Math.min(1, m.y / height)); root.send() }
            onPressed: m => go(m)
            onPositionChanged: m => go(m)
        }
    }
    Rectangle {
        anchors.right: parent.right
        width: 20; height: 190
        gradient: Gradient {
            GradientStop { position: 0; color: "#ff0000" }
            GradientStop { position: 1 / 6; color: "#ffff00" }
            GradientStop { position: 2 / 6; color: "#00ff00" }
            GradientStop { position: 3 / 6; color: "#00ffff" }
            GradientStop { position: 4 / 6; color: "#0000ff" }
            GradientStop { position: 5 / 6; color: "#ff00ff" }
            GradientStop { position: 1; color: "#ff0000" }
        }
        Rectangle { x: -3; width: parent.width + 6; height: 4; y: root.h * parent.height - 2; color: Look.fg; border { width: 1; color: Look.ink } }
        MouseArea {
            anchors.fill: parent; preventStealing: true
            function go(m) { root.h = Math.max(0, Math.min(1, m.y / height)); root.send() }
            onPressed: m => go(m)
            onPositionChanged: m => go(m)
        }
    }
    Row {
        visible: root.clear
        y: 202; spacing: 16
        Words { text: "See-through"; color: Look.dim; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
        Slide { value: root.alpha; onMoved: v => { root.alpha = v; root.send() } }
    }
}
