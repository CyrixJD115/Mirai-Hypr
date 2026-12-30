import QtQuick
import Quickshell
import qs.core
import qs.parts as Mirai
import qs.services

// The open apps as units in a rack. Each light is a reading: a step more is
// twice as much, so that small and large apps both show something. A light only
// changes when its reading passes a step.
BitPart {
    id: root
    ownInput: true
    readonly property var apps: ViewLoad.apps
    wanted: apps.length > 0
    readonly property int most: 8 // lights in a row

    property bool counted: false
    readonly property string who: host.pid + "@" + host.screenName + "/" + me.id
    property string known // under which name it is counted
    function count() {
        const now = awake && wanted;
        if (counted) ViewLoad.drop(known);
        if (now) { known = who; ViewLoad.use(who, opt("every")) }
        counted = now;
    }
    readonly property int every: opt("every")
    onEveryChanged: count()
    onAwakeChanged: count()
    onWantedChanged: count()
    Component.onCompleted: count()
    Component.onDestruction: if (counted) ViewLoad.drop(known)

    // ---- sizes ----

    readonly property real edge_: host.thick >= 32 ? 3 : 1
    readonly property real inner: host.thick - edge_ * 2
    readonly property bool tower: vertical && inner < 62 * textScale // icon above its lights
    readonly property int rows: vertical ? 1 : Math.max(1, Math.floor((inner + 2) / (24 * textScale)))
    readonly property real high: vertical ? Math.round(tower ? inner * 0.62 + lines * 5 + 5 : 25 * textScale) : (inner - (rows - 1) * 2) / rows
    readonly property int lines: (opt("cpu") ? 1 : 0) + (opt("memory") ? 1 : 0) + (tower && opt("disk") ? 1 : 0)
    readonly property bool bare: lines === 0 && !opt("disk") && !opt("names")
    readonly property real sign: Math.round(Math.min(tower ? inner * 0.6 : high * 0.76, 30 * textScale))
    readonly property real dot: Math.max(2, Math.round(high >= 30 ? 4 : 3))
    readonly property real words: opt("names") && !tower ? Math.round(68 * textScale) : 0
    readonly property real wide: vertical ? inner : Math.round(sign + 10 + (lines ? most * (dot + 1) + 4 : 0) + (opt("disk") ? 9 : 0) + words)
    /// What it would take if nothing else wanted room. It says so without looking at `room`.
    readonly property real ideal: Math.min(opt("width"), Math.ceil(apps.length / rows) * pitch - 2)
    readonly property real avail: Math.min(room, opt("width"))
    readonly property real pitch: (vertical ? high : wide) + 2
    readonly property int fits: Math.max(1, Math.floor((avail + 2) / pitch)) * rows
    readonly property bool cut: apps.length > fits
    readonly property int shown: cut ? Math.max(1, fits - 1) : apps.length // the last place says how many more

    readonly property var sorted: {
        const by = opt("order");
        if (by === "opened") return apps;
        // The mean of the last looks: one short burst moves nothing.
        const weight = a => { const l = ViewLoad.of(a.key); if (!l) return 0; if (by === "memory") return root.step(l.memory / 33554432); const few = l.past.slice(-5); return root.step(few.reduce((s, v) => s + v, 0) / Math.max(1, few.length) / 0.01) };
        return apps.map((a, i) => ({ a: a, i: i, w: weight(a) })).sort((x, y) => y.w - x.w || x.i - y.i).map(x => x.a);
    }
    /// How many doublings: 1 is one light.
    function step(v) { return v < 1 ? 0 : Math.min(most, 1 + Math.floor(Math.log2(v))) }
    readonly property int columns: Math.ceil((shown + (cut ? 1 : 0)) / rows)
    readonly property real long: vertical ? (shown + (cut ? 1 : 0)) * pitch - 2 : columns * pitch - 2
    implicitWidth: vertical ? host.thick : long
    implicitHeight: vertical ? long : host.thick
    function cell(i) { return vertical ? Qt.point(edge_, i * pitch) : Qt.point(Math.floor(i / rows) * pitch, edge_ + (i % rows) * (high + 2)) }

    component Lights: Item { // one row of them
        id: row
        property int lit: 0
        property color tone: root.tone
        width: parent.width; height: root.dot
        Row {
            spacing: 1
            Repeater {
                model: root.most
                Rectangle {
                    required property int index
                    readonly property bool on: index < row.lit
                    width: Math.max(1, (row.width - root.most + 1) / root.most); height: root.dot
                    color: on ? index >= root.most - 2 ? Theme.amber : row.tone : Qt.alpha(Theme.steel, 0.35)
                }
            }
        }
    }
    component Led: Rectangle { // how much is read or written now, in four steps
        property real flow: 0
        property bool told: true
        readonly property int level: flow < 1024 ? 0 : Math.min(4, 1 + Math.floor(Math.log10(flow / 1024) / 1.2))
        width: root.dot + 1; height: width; rotation: 45; antialiasing: true
        color: Qt.tint(Qt.alpha(Theme.steel, told ? 0.4 : 0.15), Qt.alpha(tone, level / 4))
        property color tone
    }

    Repeater {
        id: units
        model: ScriptModel { objectProp: "key"; values: root.sorted.slice(0, root.shown) }
        Item {
            id: unit_
            required property var modelData
            required property int index
            readonly property var load: ViewLoad.of(modelData.key)
            readonly property bool lit: modelData.windows.some(w => w.activated)
            readonly property int cpu: load?.cpu === undefined ? 0 : root.step(load.cpu / 0.01)
            readonly property int memory: load ? root.step(load.memory / 33554432) : 0
            readonly property string name: ViewPlaces.named(modelData.appId)
            readonly property point spot: root.cell(index)
            property bool ready: false
            property real grown: 0
            Component.onCompleted: { ready = true; grown = 1 }
            Behavior on grown { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            Behavior on x { enabled: unit_.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: unit_.ready; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            x: spot.x; y: spot.y; width: root.wide; height: root.high
            opacity: grown
            Rectangle { // the front of the unit
                anchors.fill: parent
                radius: Settings.o.hologram ? 0 : 4
                color: Qt.alpha(unit_.lit ? root.tone : Theme.steel, unit_.lit ? 0.16 : area.containsMouse ? 0.32 : 0.18)
                border { width: 1; color: unit_.lit ? Qt.alpha(root.tone, 0.8) : Qt.alpha(Theme.steel, area.containsMouse ? 1 : 0.5) }
            }
            Repeater { // where it is screwed to the rack
                model: root.tower ? 0 : 2
                Rectangle { required property int index; x: index ? unit_.width - 3 : 2; y: unit_.height / 2 - 3; width: 1; height: 6; color: Qt.alpha(unit_.lit ? root.tone : Theme.dim, 0.7) }
            }
            Mirai.HoloIcon {
                id: icon
                implicitSize: root.sign
                width: root.sign; height: root.sign
                x: root.tower || root.bare ? (parent.width - width) / 2 : 5
                y: root.tower ? 2 : (parent.height - height) / 2
                source: ViewPlaces.icon(unit_.modelData.appId)
                lit: area.containsMouse ? 1 : 0
            }
            Column {
                id: lines
                x: root.tower ? 3 : icon.x + icon.width + 4
                y: root.tower ? parent.height - height - 3 : (parent.height - height) / 2
                width: root.tower ? parent.width - 6 : parent.width - x - 5 - (root.opt("disk") ? 9 : 0)
                spacing: root.tower ? 2 : Math.max(2, Math.round(root.high * 0.12))
                Mirai.Label { visible: root.words > 0 && root.high >= 22; width: parent.width; text: unit_.name; track: 0; font.pixelSize: Math.max(8, Math.min(root.small, root.high * 0.36)); color: unit_.lit ? Theme.fg : Theme.dim }
                Lights { visible: root.opt("cpu"); lit: unit_.cpu }
                Lights { visible: root.opt("memory"); lit: unit_.memory; tone: Theme.peri }
                Row {
                    visible: root.tower && root.opt("disk")
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 5
                    Led { flow: unit_.load?.read ?? 0; told: unit_.load?.disk ?? false; tone: Theme.mint }
                    Led { flow: unit_.load?.write ?? 0; told: unit_.load?.disk ?? false; tone: Theme.amber }
                }
            }
            Column {
                visible: !root.tower && root.opt("disk")
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 4
                Led { flow: unit_.load?.read ?? 0; told: unit_.load?.disk ?? false; tone: Theme.mint }
                Led { flow: unit_.load?.write ?? 0; told: unit_.load?.disk ?? false; tone: Theme.amber }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: unit_.name
                Accessible.onPressAction: go()
                function go() { const w = unit_.modelData.windows, i = w.findIndex(x => x.activated); if (w.length) TaskbarApps.show(w[(i + 1) % w.length], root.host.screenName) }
                onEntered: Sounds.play("hover")
                onClicked: { Sounds.play("press"); go() }
            }
            BitPopup {
                target: unit_; host: root.host; tone: root.tone; wait: 300; reachable: false
                wanted: area.containsMouse && !area.pressed
                Column {
                    id: more
                    readonly property var l: unit_.load
                    spacing: 6
                    Mirai.Label { text: unit_.name; color: Theme.fg; font.pixelSize: 13; width: Math.min(implicitWidth, 250) }
                    Canvas { // its processor time at the last looks
                        id: past
                        width: 250; height: 34
                        readonly property var values: more.l?.past ?? []
                        readonly property real top_: Math.max(0.05, ...values)
                        onValuesChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d"), n = values.length;
                            c.reset();
                            c.strokeStyle = Qt.alpha(Theme.steel, 0.6); c.beginPath(); c.moveTo(0, height - 0.5); c.lineTo(width, height - 0.5); c.stroke();
                            if (n < 2) return;
                            const x = i => width - (n - 1 - i) * width / 47, y = v => height - 2 - v / top_ * (height - 5);
                            c.beginPath(); c.moveTo(x(0), height); for (let i = 0; i < n; i++) c.lineTo(x(i), y(values[i])); c.lineTo(width, height);
                            c.fillStyle = Qt.alpha(root.tone, 0.18); c.fill();
                            c.beginPath(); for (let i = 0; i < n; i++) i ? c.lineTo(x(i), y(values[i])) : c.moveTo(x(i), y(values[i]));
                            c.strokeStyle = root.tone; c.lineWidth = 1.4; c.stroke();
                        }
                    }
                    BitLine { width: 250; symbol: "planner_review"; text: "Processor, of one core"; tone: root.tone; value: more.l?.cpu === undefined ? "…" : (more.l.cpu * 100).toFixed(more.l.cpu < 0.1 ? 1 : 0) + "%" }
                    BitLine { width: 250; symbol: "memory"; text: "Memory of its own"; tone: Theme.peri; value: more.l ? Readings.size(more.l.memory) : "…" }
                    BitLine { width: 250; visible: more.l?.disk ?? false; symbol: "download"; text: "Read from disk"; tone: Theme.mint; value: Readings.speed(more.l?.read) }
                    BitLine { width: 250; visible: more.l?.disk ?? false; symbol: "upload"; text: "Written to disk"; tone: Theme.amber; value: Readings.speed(more.l?.write) }
                    BitLine { width: 250; symbol: "account_tree"; text: unit_.modelData.windows.length === 1 ? "1 window" : unit_.modelData.windows.length + " windows"; tone: Theme.dim; value: !more.l ? "" : more.l.count === 1 ? "1 process" : more.l.count + " processes" }
                }
            }
        }
    }
    Mirai.Label {
        visible: root.cut
        readonly property point spot: root.cell(root.shown)
        x: spot.x; y: spot.y; width: root.wide; height: root.high
        horizontalAlignment: Text.AlignHCenter
        text: "+" + (root.apps.length - root.shown); track: 0; font.pixelSize: root.mid
    }
}
