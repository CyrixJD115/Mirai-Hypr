import QtQuick

// A picture from a file, as large as it is shown, which comes in when it is
// there. Pictures are never tinted.
Item {
    id: root
    property string file: ""        // a path or an address
    property string glyph: "\u{F02E9}"
    property int fill: Image.PreserveAspectCrop
    property bool plain: false      // it may change under its name: do not keep it
    readonly property bool ready: art.status === Image.Ready
    readonly property bool broken: art.status === Image.Error || !file
    /// Where all is round. It gets less with the style, and none as a hologram.
    property real round: 10
    readonly property real corner: Math.min(round * Look.radius / 24, width / 2, height / 2)
    readonly property bool shaped: fill === Image.PreserveAspectCrop && Look.effects && corner > 0.3
    clip: fill === Image.PreserveAspectCrop && !shaped
    Rectangle { anchors.fill: parent; visible: !root.ready; radius: root.corner; color: Look.fade(Look.line, 0.12) }
    Glyph { anchors.centerIn: parent; visible: root.broken; text: root.glyph; color: Look.fade(Look.dim, 0.5); size: Math.min(28, root.height * 0.4) }
    Image {
        id: art
        anchors.fill: parent
        source: !root.file ? "" : /^[a-z]+:/.test(root.file) ? root.file : "file://" + encodeURI(root.file).replace(/#/g, "%23").replace(/[?]/g, "%3F")
        sourceSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), Math.ceil(root.height * Screen.devicePixelRatio))
        fillMode: root.fill; asynchronous: true; cache: !root.plain; retainWhileLoading: true
        visible: !root.shaped
        opacity: root.ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Look.slow } }
    }
    Loader {
        anchors.fill: parent
        active: root.shaped && art.implicitWidth > 0
        opacity: art.opacity
        sourceComponent: ShaderEffect {
            readonly property real wide: art.implicitWidth / Math.max(1, art.implicitHeight) * height / Math.max(1, width)
            property real radius: root.corner
            property vector2d size: Qt.vector2d(width, height)
            property vector2d part: Qt.vector2d(Math.min(1, 1 / wide), Math.min(1, wide))
            property var picture: art
            fragmentShader: "qrc:/qml/picture.frag.qsb"
        }
    }
}
