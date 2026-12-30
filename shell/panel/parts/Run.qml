import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.parts as Mirai

// A part of one's own: a sign, words, what a command prints, and what clicks run.
// Its first line is shown here, all of it when pointed at.
BitPart {
    id: root
    readonly property string symbol: opt("symbol").trim()
    readonly property string reads: opt("reads").trim()
    readonly property string said: [opt("words"), first].filter(Boolean).join(" ")
    property string first: ""
    property string rest: ""
    property bool bad: false
    property double last: 0
    readonly property bool does: ["click", "right", "up", "down"].some(k => opt(k).trim())
    wanted: symbol !== "" || said !== ""
    readonly property real most: vertical ? host.thick - 6 : Math.min(room, 320 * unit)
    implicitWidth: vertical ? host.thick : line.implicitWidth
    implicitHeight: vertical ? stack.implicitHeight : line.implicitHeight
    Accessible.role: Accessible.Button
    Accessible.name: opt("tip") || said || symbol

    onReadsChanged: { first = ""; rest = ""; bad = false; last = 0; if (awake) look() }
    onAwakeChanged: if (awake && Date.now() - last >= root.opt("every") * 1000) look()
    Component.onCompleted: if (awake) look()
    function look() {
        if (!reads || job.running) return;
        last = Date.now();
        // Its own time limit, so that one that hangs does not stay.
        job.command = ["timeout", "-k", "2", "10", "sh", "-c", reads];
        job.running = true;
    }
    Timer { interval: Math.max(1, root.opt("every")) * 1000; repeat: true; running: root.awake && root.reads !== ""; onTriggered: root.look() }
    Process {
        id: job
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: code => {
            if (!root.reads) return;
            const lines = out.text.slice(0, 4000).trim().split("\n");
            root.bad = code !== 0;
            if (!root.bad || lines[0]) root.first = lines[0].slice(0, 200);
            root.rest = (root.bad ? [code === 124 ? "It took longer than ten seconds" : err.text.trim().slice(0, 600) || "It ended with " + code] : lines.slice(1)).join("\n");
        }
    }
    function run(key) {
        const command = opt(key).trim();
        if (!command) return;
        Quickshell.execDetached(["sh", "-c", command]);
        if (reads) again.restart();
    }
    Timer { id: again; interval: 400; onTriggered: root.look() }
    onClicked: button => run(button === Qt.MiddleButton ? "right" : "click")
    onScrolled: up => run(up ? "up" : "down")

    readonly property color ink: bad ? Theme.rose : pointed && does ? tone : Theme.fg
    Row {
        id: line
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: Math.round(6 * root.unit)
        BitSign { visible: root.symbol !== ""; anchors.verticalCenter: parent.verticalCenter; symbol: root.symbol; size: Math.round(18 * root.unit); color: root.bad ? Theme.rose : root.tone; fill: root.pointed && root.does ? 1 : 0 }
        BitSwap { visible: root.said !== ""; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, root.most); text: root.said; about: "it"; size: root.mid; color: root.ink; moving: root.awake }
    }
    Column {
        id: stack
        visible: root.vertical
        anchors.centerIn: parent
        spacing: 2
        BitSign { visible: root.symbol !== ""; anchors.horizontalCenter: parent.horizontalCenter; symbol: root.symbol; size: Math.round(Math.min(root.host.thick - 10, 20 * root.unit)); color: root.bad ? Theme.rose : root.tone; fill: root.pointed && root.does ? 1 : 0 }
        Mirai.Label { visible: root.said !== ""; anchors.horizontalCenter: parent.horizontalCenter; width: root.most; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 3; text: root.said; font.pixelSize: root.small; track: 0; color: root.ink }
    }
    BitTip { target: root; host: root.host; text: [root.opt("tip"), root.rest || (root.vertical ? root.said : "")].filter(Boolean).join("\n"); wanted: root.pointed && text !== "" }
}
