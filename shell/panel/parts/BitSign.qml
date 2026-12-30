import QtQuick
import qs.core
import qs.modules.common.widgets

// A sign that turns over into another, and takes no room when it is not shown.
Item {
    id: root
    property string symbol
    property real size: 18
    property color color: Theme.fg
    property real fill: 0
    property bool shown: true
    property bool vertical: false
    property real gap: 0 // after it, along
    property real there: shown ? 1 : 0
    Behavior on there { NumberAnimation { duration: Theme.slow; easing.type: Easing.InOutCubic } }
    visible: there > 0.01
    opacity: there
    implicitWidth: vertical ? size : (size + gap) * there
    implicitHeight: vertical ? (size + gap) * there : size
    property string now
    property real flip: 1
    property bool ready: false
    Component.onCompleted: { now = symbol; ready = true }
    onSymbolChanged: if (ready) { if (turn.running) now = symbol; else if (Theme.fast > 0 && there > 0.5) turn.start(); else now = symbol }
    SequentialAnimation {
        id: turn
        NumberAnimation { target: root; property: "flip"; to: 0; duration: Theme.fast * 0.7; easing.type: Easing.InQuad }
        ScriptAction { script: root.now = root.symbol }
        NumberAnimation { target: root; property: "flip"; to: 1; duration: Theme.fast; easing.type: Easing.OutQuad }
    }
    MaterialSymbol {
        x: 0; y: 0; width: root.size; height: root.size
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        text: root.now; iconSize: root.size; fill: root.fill; color: root.color
        transform: Scale { origin.y: root.size / 2; yScale: root.flip }
    }
}
