import QtQuick

// A change of the theme goes over the whole window as one wave, with every
// control: what was there is kept as a picture, and goes where the wave has
// been. The colours themselves change once, not in every frame.
Item {
    id: root
    property Item from
    property point origin
    /// The picture is taken: the colours may change.
    signal taken()
    property bool begun: false
    /// Only other letters: the old ones fade, and nothing spreads.
    property bool soft: false
    /// Something else is to be seen now: the old goes sooner.
    function hurry() { if (begun && !soft) opacity = 0 }
    Behavior on opacity { enabled: !root.soft; NumberAnimation { duration: Look.quick } }
    property real t: 0
    readonly property real eased: t < 0.5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2
    anchors.fill: parent
    function begin() {
        if (begun) return;
        begun = true;
        taken();
        if (soft) fade.start(); else run.start();
    }
    ShaderEffectSource { id: picture; anchors.fill: parent; sourceItem: root.from; live: false; visible: false; onScheduledUpdateCompleted: root.begin(); Component.onCompleted: scheduleUpdate() }
    // A window that is not drawn takes no pictures.
    Timer { interval: 150; running: true; onTriggered: root.begin() }
    NumberAnimation { id: run; target: root; property: "t"; from: 0; to: 1; duration: Look.wipe; onFinished: root.destroy() }
    NumberAnimation { id: fade; target: root; property: "opacity"; to: 0; duration: Look.slow; onFinished: root.destroy() }
    ShaderEffect {
        anchors.fill: parent
        property var before: picture
        property vector2d size: Qt.vector2d(width, height)
        property point origin: root.origin
        property real radius: root.eased * (Math.hypot(width, height) + 80) - 1
        property real edge: root.begun && !root.soft ? 0.75 * Math.sqrt(1 - root.t) : 0
        property real pull: root.begun && !root.soft ? 7 * (1 - root.t) * (1 - Look.soft) : 0
        property color accent: Look.accent
        fragmentShader: "qrc:/qml/wave.frag.qsb"
    }
}
