import QtQuick
import "../den"

// Single pixels, large, with the grid between them, and the colour in the middle.
Item {
    id: root
    property url source
    property size pixels            // of the whole picture
    property point spot             // the pixel in the middle
    property string color: ""
    property string words: ""
    property real a: 1
    readonly property int cells: 15
    readonly property int one: 9
    width: cells * one + 12; height: width + 40
    Frame {
        anchors.fill: parent
        a: root.a; small: true; solid: 0.96
        Item {
            x: 6; y: 6; width: root.cells * root.one; height: width
            clip: true
            Rectangle { anchors.fill: parent; color: Look.ink }
            Image {
                source: root.source
                width: root.pixels.width * root.one; height: root.pixels.height * root.one
                x: -(root.spot.x - (root.cells - 1) / 2) * root.one; y: -(root.spot.y - (root.cells - 1) / 2) * root.one
                smooth: false
            }
            Repeater { model: root.cells - 1; Rectangle { required property int index; x: (index + 1) * root.one; width: 1; height: root.cells * root.one; color: Look.fade(Look.line, 0.35) } }
            Repeater { model: root.cells - 1; Rectangle { required property int index; y: (index + 1) * root.one; height: 1; width: root.cells * root.one; color: Look.fade(Look.line, 0.35) } }
            Rectangle { x: (root.cells - 1) / 2 * root.one - 1; y: x; width: root.one + 3; height: width; color: "transparent"; border { width: 2; color: Look.accent } }
        }
        Row {
            x: 8; y: root.cells * root.one + 11; spacing: 7
            Rectangle { width: 26; height: 26; radius: Look.round(6); color: root.color || "transparent"; border { width: 1; color: Look.fade(Look.line, 0.9) } }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Small { mono: true; text: root.color || "–"; px: 12 }
                Small { mono: true; text: root.words; color: Look.dim; px: 10 }
            }
        }
    }
}
