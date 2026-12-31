import QtQuick

Tap {
    id: root
    property string tone: "quiet"   // main, danger
    property string glyph: ""
    property string symbol: ""
    property string words: ""
    readonly property color hue: tone === "danger" ? Look.danger : Look.accent
    readonly property bool full: tone === "main" && Look.filled
    property color ink: !enabled ? Look.fade(tone === "main" && !full ? hue : Look.dim, 0.4) : full ? Look.ink : tone === "quiet" && !hot ? Look.dim : hue
    Behavior on ink { ColorAnimation { duration: Look.quick } }
    implicitWidth: inside.implicitWidth + (words ? 34 : 18)
    implicitHeight: words ? 32 : 28
    Accessible.name: words || hint
    Rectangle {
        anchors.fill: parent
        radius: Look.round(height / 2)
        color: root.full ? (root.enabled ? Look.fade(root.hue, root.hot ? 1 : 0.88) : Look.fade(Look.line, 0.3)) : Look.fade(root.hue, root.tone === "main" ? (!root.enabled ? 0.04 : root.hot ? 0.24 : 0.11) : root.hot ? (root.tone === "danger" ? 0.14 : 0.07) : 0)
        border { width: 1; color: root.full ? Look.fade(Look.fg, root.activeFocus ? 1 : 0) : Look.fade(root.hue, root.tone === "main" ? (!root.enabled ? 0.15 : root.hot ? 0.9 : 0.4) : root.activeFocus ? 0.6 : root.tone === "danger" && root.hot ? 0.5 : 0) }
        Behavior on color { ColorAnimation { duration: Look.quick } }
        Behavior on border.color { ColorAnimation { duration: Look.quick } }
    }
    Row {
        id: inside
        anchors.centerIn: parent
        spacing: 9
        Glyph { visible: root.glyph; anchors.verticalCenter: parent.verticalCenter; text: root.glyph; color: root.ink; size: 15 }
        Text { visible: root.symbol; anchors.verticalCenter: parent.verticalCenter; text: root.symbol; color: root.ink; font { family: Look.symbols; pixelSize: 17 } }
        Words { visible: root.words; anchors.verticalCenter: parent.verticalCenter; text: root.words; caps: true; color: root.ink }
    }
}
