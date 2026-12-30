import QtQuick
import Quickshell
import qs.core
import qs.parts as Mirai

// How busy the computer is. `den readings` only runs while this can be seen. Each
// change draws the panel for a moment, so it is looked at every few seconds, and
// only what differs in whole numbers moves.
BitPart {
    id: root
    readonly property var all: [["memory", "memory", opt("warnMemory")], ["swap", "swap_horiz", 101], ["cpu", "planner_review", opt("warnCpu")]].filter(r => opt(r[0]))
    wanted: all.length > 0
    implicitWidth: gauges.implicitWidth
    implicitHeight: gauges.implicitHeight
    property bool counted: false
    function count() { const now = awake && wanted; if (now !== counted) { Readings.users += now ? 1 : -1; counted = now } }
    onAwakeChanged: count()
    onWantedChanged: count()
    Component.onCompleted: count()
    Component.onDestruction: if (counted) Readings.users--
    property var seen: ({}) // whole per cents
    function look() {
        if (Readings.r.cpu === undefined) return;
        const next = {};
        for (const r of all) next[r[0]] = Math.round(Readings.level(r[0]) * 100);
        if (JSON.stringify(next) !== JSON.stringify(seen)) seen = next;
    }
    onAllChanged: look()
    Timer { interval: Math.max(1, root.opt("every")) * 1000; repeat: true; running: root.counted; onTriggered: root.look() }
    Connections { // the first one, and all of them while the details are open
        target: Readings
        enabled: root.counted && (details.open || root.seen.memory === undefined && root.seen.cpu === undefined && root.seen.swap === undefined)
        function onRChanged() { root.look() }
    }
    onClicked: button => { if (button === Qt.LeftButton) ask() }
    Grid {
        id: gauges
        anchors.centerIn: parent
        columns: root.vertical ? 1 : 3
        columnSpacing: Math.round(9 * root.unit); rowSpacing: Math.round(5 * root.unit)
        horizontalItemAlignment: Grid.AlignHCenter
        Repeater {
            model: ScriptModel { values: root.all.map(r => r[0]) }
            BitGauge {
                required property string modelData
                readonly property var about: root.all.find(r => r[0] === modelData) ?? ["", "", 101]
                symbol: about[1]
                value: (root.seen[modelData] ?? 0) / 100
                alarm: (root.seen[modelData] ?? 0) >= about[2]
                tone: modelData === "swap" ? Theme.peri : root.tone
                vertical: root.vertical; moving: root.awake
                size: Math.round(Math.min(root.host.thick - 8, 22 * root.unit)); letters: root.vertical ? root.small : root.mid
            }
        }
    }
    BitPopup {
        id: details
        target: root; wanted: root.curious; tone: root.tone
        Column {
            spacing: 8
            Repeater {
                model: ["cpu", "memory", "swap", "gpu"]
                Column {
                    required property string modelData
                    readonly property color ink: Readings.alarm(modelData) ? Theme.rose : ["swap", "gpu"].includes(modelData) ? Theme.peri : root.tone
                    Item {
                        width: 250; height: 18
                        Mirai.Label { height: parent.height; text: Readings.names[parent.parent.modelData]; color: Theme.fg; track: 0.4 }
                        BitRoll { anchors.right: parent.right; text: Readings.show(parent.parent.modelData); size: 12; color: parent.parent.ink }
                    }
                    Mirai.Spark { width: 250; height: 30; reading: parent.modelData; tone: parent.ink }
                }
            }
            Mirai.Label { track: 0; text: Readings.r.load !== undefined ? "Load " + Readings.show("load") + " · " + Readings.show("heat") : "" ; visible: text !== "" }
        }
    }
}
