import QtQuick
import qs.modules.common
import qs.core

// Numbers whose signs roll over one by one, and only those that change. The
// places count from the end, so that a digit more does not move the others.
Row {
    id: root
    property string text
    property color color: Theme.fg
    property real size: 15
    property int weight: Font.Normal
    property bool moving: true
    property bool quick: false // for what changes all the time
    property bool ready: false
    layoutDirection: Qt.RightToLeft
    Component.onCompleted: Qt.callLater(() => root.ready = true)
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    FontMetrics { id: metrics; font { family: Appearance.font.family.numbers; pixelSize: Style.fit(Appearance.font.family.numbers, Math.max(1, root.size)); weight: root.weight; features: Style.letters(Appearance.font.family.numbers, true) } }
    Repeater {
        model: root.text.length
        Item {
            id: cell
            required property int index
            readonly property string sign: root.text.charAt(root.text.length - 1 - index)
            property string was: ""
            property string now: ""
            property real turn: 1
            width: metrics.height > 0 ? metrics.advanceWidth(/^\d?$/.test(sign) ? "0" : sign) : 0; height: metrics.height
            clip: turn < 1
            function change() {
                if (sign === now) return
                was = now
                now = sign
                roll.stop()
                few.stop()
                turn = 1
                if (root.ready && root.moving && Theme.slow > 0) { turn = 0; if (root.quick) few.start(); else roll.start() }
            }
            FrameClock { // each step draws the whole panel, so not many
                id: few
                fps: 25; durationMs: Theme.fast
                onFrame: (seconds, elapsed) => { cell.turn = Math.min(1, elapsed / durationMs); if (elapsed >= durationMs) stop() }
            }
            onSignChanged: change()
            Component.onCompleted: change()
            NumberAnimation { id: roll; target: cell; property: "turn"; from: 0; to: 1; duration: Theme.slow * 1.3; easing.type: Easing.OutCubic }
            component Sign: Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: root.color; font: metrics.font; textFormat: Text.PlainText }
            Sign { text: cell.now; y: (1 - cell.turn) * cell.height; opacity: cell.turn }
            Sign { visible: cell.turn < 1; text: cell.was; y: -cell.turn * cell.height; opacity: 1 - cell.turn }
        }
    }
}
