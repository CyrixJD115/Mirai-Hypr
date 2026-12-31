import QtQuick

// A picture from a file, as large as it is shown, which comes in when it is
// there. Pictures are never tinted.
Item {
    id: root
    property string file: ""        // a path or an address
    property string glyph: "\u{F02E9}"
    property int fill: Image.PreserveAspectCrop
    property bool plain: false      // it may change under its name: do not keep it
    readonly property bool ready: picture.status === Image.Ready
    readonly property bool broken: picture.status === Image.Error || !file
    clip: fill === Image.PreserveAspectCrop
    Rectangle { anchors.fill: parent; visible: !root.ready; color: Look.fade(Look.line, 0.12) }
    Words { anchors.centerIn: parent; visible: root.broken; text: root.glyph; color: Look.fade(Look.dim, 0.5); font.pixelSize: Math.min(28, root.height * 0.4) }
    Image {
        id: picture
        anchors.fill: parent
        source: !root.file ? "" : /^[a-z]+:/.test(root.file) ? root.file : "file://" + encodeURI(root.file).replace(/#/g, "%23").replace(/[?]/g, "%3F")
        sourceSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), Math.ceil(root.height * Screen.devicePixelRatio))
        fillMode: root.fill; asynchronous: true; cache: !root.plain; retainWhileLoading: true
        opacity: root.ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Look.slow } }
    }
}
