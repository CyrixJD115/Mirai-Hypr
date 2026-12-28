import QtQuick
import "."

// The net and the earth right now, and what has happened.
Item {
    id: root
    required property var store
    readonly property var w: store.world
    signal go(real lat, real lon)
    component Fact: Item {
        property string name; property string value; property color tone: Look.fg
        width: parent.width; height: 21
        Words { text: parent.name; color: Look.dim; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
        Words { text: parent.value; color: parent.tone; anchors { right: parent.right; verticalCenter: parent.verticalCenter } }
    }
    Column {
        id: facts
        width: parent.width
        Words { title: true; text: "The net, now"; height: 20 }
        Fact { name: "Route changes"; value: root.w.routes ? Math.round(root.w.routes.new) + " new, " + Math.round(root.w.routes.gone) + " gone /s" : "…" }
        Fact { name: "Busiest now"; value: root.w.routes ? root.w.routes.lands.slice(0, 4).map(l => l[0]).join("  ") : "…" }
        Fact { name: "Between cities"; value: root.w.pings && root.w.pings.median ? Math.round(root.w.pings.median) + " ms" + (root.w.pings.slow ? ", slow " + Math.round(root.w.pings.slow) : "") : "listening…" }
        Fact { name: "Through " + (root.w.flow ? root.w.flow.n : "") + " exchanges"; value: root.w.flow ? root.store.bits(root.w.flow.bits) : "…"; tone: Look.accent }
        Fact { name: "Countries cut off"; value: root.w.outages === undefined ? "…" : root.w.outages || "none"; tone: root.w.outages ? Look.danger : Look.good }
        Words { title: true; text: "The earth"; height: 26; verticalAlignment: Text.AlignBottom }
        Fact { name: "Quakes, last day"; value: root.w.quakes ? root.w.quakes.n + ", up to " + root.w.quakes.most : "…" }
        Fact { name: "Magnetic storm"; value: root.w.sky && root.w.sky.kp !== null ? "Kp " + root.w.sky.kp + (root.w.sky.kp >= 5 ? ", storm" : ", calm") : "…"; tone: root.w.sky && root.w.sky.kp >= 5 ? Look.warm : Look.fg }
        Words { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; font.pixelSize: 12; color: Look.warm; visible: text !== ""; text: { const bad = Object.keys(root.store.health || {}).filter(k => root.store.health[k]); return bad.length ? "No news from: " + bad.join(", ") : "" } }
        Words { title: true; text: "What happened"; height: 28; verticalAlignment: Text.AlignBottom }
    }
    List {
        anchors { fill: parent; topMargin: facts.height + 4 }
        empty: "Quiet so far."; model: root.store.events
        delegate: Item {
            required property var modelData
            width: ListView.view.width; height: t.height + 8
            Rectangle { width: 2; height: parent.height - 6; color: modelData.level >= 3 ? Look.danger : modelData.level === 2 ? Look.warm : Look.accent }
            Words { id: t; x: 8; width: parent.width - 10; wrapMode: Text.WordWrap; elide: Text.ElideNone; font.pixelSize: 13; text: new Date(modelData.t * 1000).toLocaleTimeString(Qt.locale(), "HH:mm") + "  " + (root.store.secret ? "Something happened (" + modelData.kind + ")" : modelData.text) }
            MouseArea { anchors.fill: parent; enabled: modelData.lat !== null; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: root.go(modelData.lat, modelData.lon) }
        }
    }
}
