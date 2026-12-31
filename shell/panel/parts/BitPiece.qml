import QtQuick
import Quickshell.Widgets
import qs.core
import qs.panel
import qs.parts as Mirai
import qs.modules.common.widgets
import "../Made.js" as Made

// One piece of a part of one's own. It folds away while its condition does not
// hold, and a value that is not known is an empty gauge, never a made-up one.
Item {
    id: root
    required property int index
    required property var root_ // the part: Made
    readonly property var src: root_.src
    readonly property var data_: root_.pieces[index] ?? {}
    readonly property string kind: Own.pieceKinds[data_.kind] ? data_.kind : ""
    function get(key) { return Own.piece(data_, key) }
    readonly property bool vertical: root_.vertical
    readonly property real thick: root_.host.thick
    readonly property real unit: root_.unit
    readonly property real size: (get("size") ?? 100) / 100
    readonly property real side: Math.max(10, Math.round(Math.min(thick - 6, 20 * unit) * size))
    readonly property real most: thick - 6

    readonly property bool wanted: kind !== "" && Made.test(get("if"), src)
    readonly property bool alarm: String(get("alarm") ?? "") !== "" && Made.test(get("alarm"), src)
    readonly property color usual: ({ accent: Theme.neon, second: Theme.peri, text: Theme.fg, dim: Theme.dim, amber: Theme.amber, red: Theme.rose, green: Theme.mint, violet: Theme.violet })[get("tone")] ?? root_.tone
    property color tone: alarm ? Theme.rose : usual
    Behavior on tone { ColorAnimation { duration: Theme.slow } }
    readonly property bool plain: get("tone") === "part" && !alarm // a text without a colour of its own is as bright as others

    property bool ready: false
    property real there: 0
    Behavior on there { enabled: root.ready && Theme.slow > 0; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
    Binding { target: root; property: "there"; value: root.wanted ? 1 : 0 }
    Component.onCompleted: ready = true
    readonly property Item it: body.item
    readonly property bool first: root_.firstOne === index
    readonly property real lead: first ? 0 : root_.gap * there // before it
    readonly property bool shows: wanted && !!it && (vertical ? it.implicitHeight : it.implicitWidth) > 0
    visible: there > 0.01
    opacity: there
    clip: there < 1
    implicitWidth: vertical ? thick : (it?.implicitWidth ?? 0) * there + lead
    implicitHeight: vertical ? (it?.implicitHeight ?? 0) * there + lead : thick
    width: implicitWidth; height: implicitHeight

    readonly property string value: String(get("value") ?? "").trim()
    readonly property real level: { const l = value && !Own.trouble(root_.me, "value", value) ? src.level(value, get("from"), get("to")) : NaN; return isNaN(l) ? NaN : Math.round(l * 100) / 100 }

    Loader {
        id: body
        x: root.vertical ? (parent.width - width) / 2 : root.lead
        y: root.vertical ? root.lead : (parent.height - height) / 2
        width: item?.implicitWidth ?? 0; height: item?.implicitHeight ?? 0
        sourceComponent: ({ icon: icon, text: text, ring: ring, bar: bar, graph: graph, picture: picture, button: button, gap: gap })[root.kind] ?? null
    }
    Component {
        id: icon
        BitSign { symbol: String(root.get("symbol")).trim(); size: root.side; fill: root.get("filled") ? 1 : 0; color: root.tone }
    }
    Component {
        id: text
        Item {
            readonly property string words: Made.words(root.get("words"), root.src)
            readonly property color ink: root.plain ? Theme.fg : root.tone
            readonly property int weight: root.get("bold") ? Font.Bold : Font.Normal
            readonly property real letters: Math.max(7, Math.round((root.vertical ? root.root_.small : root.root_.mid) * root.size))
            implicitWidth: words === "" ? 0 : root.vertical ? root.most : Math.min(Math.max(90 * root.unit, root.root_.room), root.get("most") * root.unit, line.implicitWidth)
            implicitHeight: words === "" ? 0 : root.vertical ? stack.implicitHeight : line.implicitHeight
            // It is about the same thing as long as nobody writes another one.
            BitSwap { id: line; visible: !root.vertical; width: parent.width; text: parent.words; about: root.get("words"); size: parent.letters; weight: parent.weight; color: parent.ink; moving: root.src.awake }
            Mirai.Label { id: stack; visible: root.vertical; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 4; text: parent.words; track: 0; color: parent.ink; font { pixelSize: parent.letters; weight: parent.weight } }
        }
    }
    Component {
        id: ring
        BitGauge {
            symbol: String(root.get("symbol")).trim()
            value: isNaN(root.level) ? 0 : root.level
            number: root.get("number")
            text: isNaN(root.level) ? Made.NOTHING : String(Math.round(root.src.number(root.value)))
            tone: isNaN(root.level) ? Theme.dim : root.tone
            alarm: root.alarm; vertical: root.vertical; moving: root.src.awake
            size: Math.max(12, Math.round(Math.min(root.thick - 6, 22 * root.unit) * root.size)); letters: root.vertical ? root.root_.small : root.root_.mid
        }
    }
    Component {
        id: bar
        Item {
            implicitWidth: Math.round(root.vertical ? Math.min(root.most, root.get("long") * root.unit) : root.get("long") * root.unit)
            implicitHeight: Math.max(4, Math.round(5 * root.unit))
            Rectangle { radius: Style.between(0, 2); anchors.fill: parent; color: Qt.alpha(isNaN(root.level) ? Theme.dim : root.tone, 0.18) }
            Rectangle {
                radius: Style.between(0, 2)
                property real part: isNaN(root.level) ? 0 : root.level
                Behavior on part { enabled: root.src.awake; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                width: parent.width * part; height: parent.height; color: root.tone
            }
        }
    }
    Component {
        id: graph
        Mirai.Spark {
            implicitWidth: Math.round(root.vertical ? Math.min(root.most, root.get("long") * root.unit) : root.get("long") * root.unit)
            implicitHeight: Math.round(Math.min(root.thick - 8, 20 * root.unit))
            tone: root.tone
            readonly property bool kept: Readings.kept.includes(root.value)
            property var seen: [] // of what nobody else keeps
            property string of: root.value
            onOfChanged: seen = []
            function note() { if (!kept && root.src.awake && !isNaN(root.level)) seen = [...seen.slice(-59), root.level] }
            Component.onCompleted: note()
            Connections { target: root.src; function onOutChanged() { note() } }
            Timer { interval: 2000; repeat: true; running: root.src.awake && !kept && !root.value.startsWith("out") && root.value !== ""; onTriggered: note() }
            values: kept ? root.src.history(root.value, root.get("from"), root.get("to")) : seen
        }
    }
    Component {
        id: picture
        Item {
            implicitWidth: root.side; implicitHeight: root.side
            readonly property string file: { const f = String(root.get("file")).trim(); return f ? Made.words(f, root.src) : "" }
            ClippingRectangle {
                anchors.fill: parent
                visible: image.status === Image.Ready
                radius: root.side * root.get("round") / 100; color: "transparent"
                Image {
                    id: image
                    anchors.fill: parent
                    source: Own.picture(root.root_.me, file)
                    sourceSize: Qt.size(root.side * 2, root.side * 2); fillMode: Image.PreserveAspectCrop; asynchronous: true; mipmap: true
                }
            }
            BitSign { anchors.centerIn: parent; shown: image.status !== Image.Ready; symbol: image.status === Image.Error ? "broken_image" : "image"; size: root.side * 0.8; color: Theme.dim }
        }
    }
    Component {
        id: button
        Item {
            id: press
            readonly property string symbol: String(root.get("symbol")).trim()
            readonly property string words: String(root.get("words")).trim()
            readonly property bool waits: String(root.get("run")).trim() !== "" && !root.root_.allowed
            implicitWidth: root.vertical ? root.most : row.implicitWidth + 8 * root.unit
            implicitHeight: Math.min(root.most, root.side + 6 * root.unit)
            Rectangle {
                radius: Style.between(0, 8)
                anchors.fill: parent
                color: Qt.alpha(root.tone, area.pressed ? 0.3 : area.containsMouse ? 0.16 : 0)
                Behavior on color { ColorAnimation { duration: Theme.fast } }
            }
            Row {
                id: row
                anchors.centerIn: parent
                spacing: 4 * root.unit
                BitSign { shown: press.symbol !== ""; anchors.verticalCenter: parent.verticalCenter; symbol: press.symbol; size: root.side; fill: area.containsMouse ? 1 : 0; color: area.containsMouse || !root.plain ? root.tone : Theme.fg }
                Mirai.Label { visible: press.words !== "" && !root.vertical; anchors.verticalCenter: parent.verticalCenter; text: press.words; track: 0.2; font.pixelSize: root.root_.mid; color: area.containsMouse || !root.plain ? root.tone : Theme.fg }
            }
            Accessible.role: Accessible.Button
            Accessible.name: words || symbol
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sounds.play("press"); root.root_.run(String(root.get("run"))) } }
        }
    }
    Component {
        id: gap
        Item {
            implicitWidth: root.vertical ? root.most : Math.max(root.get("size"), root.get("line") ? 1 : 0)
            implicitHeight: root.vertical ? Math.max(root.get("size"), root.get("line") ? 1 : 0) : root.most
            Rectangle { visible: root.get("line"); anchors.centerIn: parent; width: root.vertical ? parent.width * 0.6 : 1; height: root.vertical ? 1 : parent.height * 0.6; color: Qt.alpha(root.tone, 0.4) }
        }
    }
}
