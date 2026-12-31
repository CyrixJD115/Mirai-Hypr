import QtQuick
import ".."

// The emblem of a theme in a small frame of its own colours. The art stays as it is.
Frame {
    id: root
    property string logo: ""
    width: 34; height: width
    small: true; solid: 0.9
    Image {
        anchors { fill: parent; margins: Math.round(root.width * 0.12) }
        source: root.logo ? "file://" + encodeURI(root.logo).replace(/#/g, "%23").replace(/[?]/g, "%3F") : "qrc:/art/mirai.svg"
        sourceSize: Qt.size(128, 128)
        fillMode: Image.PreserveAspectFit
        mipmap: true; asynchronous: true
    }
}
