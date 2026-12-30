import QtQuick
import Rt

Item {
    id: root
    property point pointer: Qt.point(-999, -999)
    property bool near: false
    // The colours before and after, not those on the way: the shader mixes them.
    property var was: null
    property var now: Rt.state.look?.colors ?? null
    property var kept: null
    property real t: 1
    Component.onCompleted: kept = was = now
    onNowChanged: {
        if (!kept) kept = was = now;
        if (JSON.stringify(now) === JSON.stringify(kept)) return;
        was = kept; kept = now;
        if (Look.motion) spread.restart(); else t = 1;
    }
    NumberAnimation { id: spread; target: root; property: "t"; from: 0; to: 1; duration: Look.wipe }
    readonly property real eased: t < 0.5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2

    Rectangle {
        anchors.fill: parent
        gradient: Gradient { GradientStop { position: 0; color: Look.ink } GradientStop { position: 1; color: Look.bg } }
    }
    Loader {
        anchors.fill: parent
        active: Look.effects && root.kept && root.width > 0
        sourceComponent: ShaderEffect {
            property real wipe: root.t < 1 ? root.eased * (Math.hypot(width, height) + 80) : 1e6
            property real edge: root.t < 1 ? 0.75 * Math.sqrt(1 - root.t) : 0
            property real near: root.near ? 1 : 0
            Behavior on near { NumberAnimation { duration: Look.slow } }
            property vector2d size: Qt.vector2d(width, height)
            property point pointer: root.pointer
            property color oldInk: root.was.ink
            property color oldBg: root.was.bg
            property color oldAccent: root.was.accent
            property color oldSecond: root.was.second
            property color oldLine: root.was.line
            property color ink: root.kept.ink
            property color bg: root.kept.bg
            property color accent: root.kept.accent
            property color second: root.kept.second
            property color line: root.kept.line
            fragmentShader: "qrc:/qml/backdrop.frag.qsb"
        }
    }
}
