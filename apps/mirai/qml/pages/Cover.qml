import QtQuick
import Rt
import ".."
import "seen.js" as Seen

// A picture from a file or an address, by its small version from the cache.
// The window never holds the whole of a wallpaper.
Item {
    id: root
    property string file: ""
    property int wide: 560          // of the small version
    property real zoom: 1
    property real radius: Look.round(12)
    /// The frame that it stands in, 5 px from its edge: what that cuts off is cut off here, too.
    property Frame within: null
    readonly property real cut: within ? Math.max(0, (within.cut ?? (Look.hologram ? 16 : 0)) - 4.3) : 0
    property string small: ""
    property bool asked: false
    property bool wrong: false
    readonly property bool ready: art.status === Image.Ready
    property real a: 0
    onFileChanged: take()
    Component.onCompleted: take()
    Component.onDestruction: if (asked) Rt.call("small.forget", file)

    property string taken: ""
    function take() {
        if (file === taken) return;
        if (asked) Rt.call("small.forget", taken);
        taken = file;
        wrong = asked = false;
        if (!file) { small = ""; return }
        asked = true;
        const mine = file;
        Rt.call("small", [file, wide]).then(there => { if (there && root && root.file === mine) root.have(there) }, () => {});
    }
    function have(there) { asked = false; small = there }
    Connections {
        target: Rt
        enabled: root.asked
        function onSaid(name, data) {
            if (name !== "small" || data.at !== root.file || data.width !== root.wide) return;
            if (data.file) root.have(data.file); else { root.asked = false; root.wrong = true }
        }
    }
    onReadyChanged: if (ready && a === 0) { if (Look.motion && !Seen.files.has(small)) arrive.start(); else a = 1; Seen.files.add(small) }
    NumberAnimation { id: arrive; target: root; property: "a"; from: 0; to: 1; duration: Look.slow * 1.8; easing.type: Easing.OutQuad }

    Rectangle { anchors.fill: parent; visible: root.a < 1; radius: root.radius; color: Look.fade(Look.line, 0.12) }
    Glyph { anchors.centerIn: parent; visible: root.wrong || !root.file; text: "\u{F02ED}"; color: Look.fade(Look.dim, 0.6); size: Math.min(28, root.height * 0.4); Accessible.name: "No picture" }
    Item {
        anchors.fill: parent
        clip: !Look.effects
        Image {
            id: art
            anchors.fill: parent
            visible: !Look.effects
            source: root.small ? "file://" + encodeURI(root.small).replace(/#/g, "%23").replace(/[?]/g, "%3F") : ""
            sourceSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), Math.ceil(root.height * Screen.devicePixelRatio))
            fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: true
            opacity: root.a; scale: root.zoom
        }
    }
    ShaderEffect {
        anchors.fill: parent
        visible: Look.effects && root.a > 0
        property var picture: art
        property real a: root.a
        property real written: Look.reveal === "fade" ? 0 : 1
        property real radius: root.radius
        property real cut: root.cut
        property real zoom: root.zoom
        property vector2d size: Qt.vector2d(width, height)
        property vector2d art: Qt.vector2d(Math.max(1, art.implicitWidth), Math.max(1, art.implicitHeight))
        property color accent: Look.accent
        fragmentShader: "qrc:/qml/pages/cover.frag.qsb"
    }
}
