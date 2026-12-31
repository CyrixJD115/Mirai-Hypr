import QtQuick
import Rt
import ".."

// One thing that is heard or listens: silent or not, how loud, and whether it is
// the one in use.
Item {
    id: root
    required property string key
    required property string title
    required property string about
    required property real volume
    required property bool mute
    required property bool main
    property var win
    property string sort: "out"     // out, in, app
    property real level: 0          // how loud it is this moment
    readonly property bool tight: width < 640
    readonly property real side: sort === "app" ? 0 : 104
    objectName: "sound " + title
    implicitHeight: tight ? names.height + 10 + 28 : Math.max(names.height, 32)

    // Turned elsewhere, it goes there instead of jumping.
    property real there: volume
    Behavior on there { enabled: !bar.held; NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }

    Press {
        id: silent
        objectName: "mute"
        width: 34
        y: ((root.tight ? names.height : root.height) - height) / 2
        glyph: root.mute ? (root.sort === "in" ? "\u{F036D}" : "\u{F075F}") : root.sort === "in" ? "\u{F036C}" : "\u{F057E}"
        tone: root.mute ? "danger" : "quiet"
        ink: root.mute ? Look.danger : hot ? Look.accent : Look.second
        hint: root.mute ? "Let it be heard" : "Silence it"
        Accessible.name: hint + ": " + root.title
        onClicked: root.win.ask("sound.mute", root.key)
    }
    Column {
        id: names
        x: silent.width + 10
        y: root.tight ? 0 : (root.height - height) / 2
        width: root.tight ? root.width - x - (root.side ? use.width + 12 : 0) : turn.x - x - 20
        spacing: 3
        Words { width: parent.width; text: root.title; elide: Text.ElideRight; color: root.mute ? Look.dim : Look.fg; Behavior on color { ColorAnimation { duration: Look.quick } } }
        Words { visible: text; width: parent.width; text: root.about; elide: Text.ElideRight; color: Look.dim; font.pixelSize: 11 }
    }
    Item {
        id: turn
        // They all begin at the same place; a program has more room behind it.
        x: root.tight ? names.x : root.width * 0.68 - 158
        y: root.tight ? root.height - height : (root.height - height) / 2
        width: root.width - x - 54 - (root.tight ? 0 : root.side); height: 28
        Rectangle { // what is heard, as far as the volume lets it through
            property real now: root.level
            Behavior on now { NumberAnimation { duration: 70 } }
            y: parent.height / 2 + 6; width: root.mute ? 0 : bar.at * now; height: 2; radius: 1
            color: Look.fade(Look.accent, 0.75)
        }
        // Up to here nothing is made louder than it is.
        Rectangle { x: 8 + (bar.width - 16) * 2 / 3; y: parent.height / 2 + 7; width: 1; height: 5; color: Look.fade(Look.line, 0.9) }
        Slide {
            id: bar
            objectName: "volume"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            from: 0; to: 150; step: 1; value: root.there
            opacity: root.mute ? 0.45 : 1
            Behavior on opacity { NumberAnimation { duration: Look.quick } }
            Accessible.name: root.title
            onMoved: v => root.win.latest(root.key, () => root.win.ask("sound.volume", [root.key, v]))
        }
    }
    Words {
        id: percent
        mono: true
        x: turn.x + turn.width; width: 54; horizontalAlignment: Text.AlignRight
        anchors.verticalCenter: turn.verticalCenter
        text: Math.round(bar.shown) + "%"; font.pixelSize: 12
        color: bar.shown > 100 ? Look.accent : Look.dim
    }
    Press {
        id: use
        objectName: "use"
        visible: root.side > 0
        x: root.width - width
        y: ((root.tight ? names.height : root.height) - height) / 2
        words: root.main ? "In use" : "Use"
        tone: root.main ? "main" : "quiet"
        Accessible.name: words + ": " + root.title
        onClicked: if (!root.main) root.win.ask("sound.main", root.key)
    }
}
