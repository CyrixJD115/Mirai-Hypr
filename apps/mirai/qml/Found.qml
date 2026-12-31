import QtQuick

// Lies over something that a search leads to and that is no row of settings,
// and lights it up for a moment.
Rectangle {
    id: root
    readonly property Item line: root
    property real pulse: 0
    function light() { pulse = 1; if (Look.motion) glow.restart(); else still.restart() }
    NumberAnimation { id: glow; target: root; property: "pulse"; to: 0; duration: 2400; easing.type: Easing.InOutCubic }
    Timer { id: still; interval: 2400; onTriggered: root.pulse = 0 }
    anchors.fill: parent
    visible: pulse > 0
    radius: Look.round(14)
    color: Look.fade(Look.accent, 0.14 * pulse)
    border { width: 1; color: Look.fade(Look.accent, pulse) }
}
