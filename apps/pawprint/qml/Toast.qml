import QtQuick
import "../den"

// What happened, for a moment. One goes before another comes.
Frame {
    id: root
    property var win
    property string words: ""
    property bool bad: false
    property bool shown: false
    property var next: null
    objectName: "toast"
    a: shown ? 1 : 0
    Behavior on a { NumberAnimation { duration: Look.opening * (root.shown ? 0.7 : 0.35) } }
    onAChanged: if (a === 0 && next) { const n = next; next = null; root.say(...n) }
    visible: a > 0
    small: true; solid: 0.97; tone: bad ? Look.danger : Look.accent
    width: text.width + 44; height: Math.max(44, text.height + 20)
    function say(w, b) {
        if (a > 0 && words !== w && Look.opening) { next = [w, b]; shown = false; return }
        next = null; words = w; bad = b; shown = true; rest.restart();
    }
    Connections { target: root.win; enabled: root.enabled; function onSaid(words, bad) { root.say(words, bad) } }
    Words { id: text; anchors.centerIn: parent; width: Math.min(implicitWidth, 440); wrapMode: Text.Wrap; text: root.words; color: root.bad ? Look.danger : Look.fg }
    TapHandler { onTapped: root.shown = false }
    Timer { id: rest; interval: 4500; onTriggered: root.shown = false }
}
