import QtQuick

// Words where nothing is, or while something is looked for. `busy` moves a
// little, so that nobody thinks it stands still.
Column {
    id: root
    property string text: ""
    property string more: ""
    property string glyph: ""
    property bool busy: false
    width: parent?.width ?? 0
    spacing: 8
    Row {
        spacing: 10
        Words { visible: root.glyph; text: root.glyph; color: Look.dim; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
        Words {
            text: root.text; color: Look.dim; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter
            SequentialAnimation on opacity {
                running: root.busy && Look.motion && root.visible; loops: Animation.Infinite; alwaysRunToEnd: true
                NumberAnimation { to: 0.45; duration: Look.slow * 2; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: Look.slow * 2; easing.type: Easing.InOutSine }
            }
        }
    }
    Words { visible: root.more; width: parent.width; text: root.more; color: Look.fade(Look.dim, 0.8); font.pixelSize: 11; wrapMode: Text.WordWrap; lineHeight: 1.25 }
}
