import QtQuick
import qs.core
import qs.parts as Mirai

// Words that give way to others. `about` says what they are about: while that
// stays, as with a title that counts, they are only written anew.
Item {
    id: root
    property string text
    property string about: text
    property color color: Theme.fg
    property real size: 12
    property real track: 0.3
    property int align: Text.AlignLeft
    property int weight: Font.Normal
    property bool moving: true
    readonly property real wide: now.implicitWidth
    implicitWidth: now.implicitWidth
    implicitHeight: now.implicitHeight
    property string topic
    property bool ready: false
    property real turn: 1
    Component.onCompleted: { now.text = text; topic = about; ready = true }
    onTextChanged: Qt.callLater(change)
    onAboutChanged: Qt.callLater(change)
    function change() {
        if (!ready || now.text === text) return
        const other = topic !== about
        topic = about
        if (other && moving && !swap.running && Theme.slow > 0 && now.text) { old.text = now.text; swap.start() }
        now.text = text
    }
    NumberAnimation { id: swap; target: root; property: "turn"; from: 0; to: 1; duration: Theme.slow * 1.3; easing.type: Easing.OutCubic }
    component Words: Mirai.Label { width: root.width; height: root.height; color: root.color; track: root.track; horizontalAlignment: root.align; font { pixelSize: Math.max(1, root.size); weight: root.weight } }
    Words { id: now; y: (1 - root.turn) * root.height * 0.5; opacity: root.turn }
    Words { id: old; visible: root.turn < 1; y: -root.turn * root.height * 0.5; opacity: 1 - root.turn }
}
