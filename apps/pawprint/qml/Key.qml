import QtQuick
import "../den"

// A sign to press that stays lit while it is on. The hint has its name and its key.
Tap {
    id: root
    property string glyph: ""
    property string words: ""
    property string key: ""
    property string about: ""
    property bool on: false
    property bool named: false      // the name is written on it
    property color tone: Look.accent
    implicitWidth: named ? 0 : 34
    implicitHeight: 32
    hint: named && !about ? "" : (named ? about : words + (key ? " · " + key : ""))
    Accessible.name: words
    Accessible.checkable: true
    Accessible.checked: on
    property real lit: on ? 1 : hot ? 0.45 : 0
    Behavior on lit { enabled: Look.motion; Lively {} }
    Rectangle {
        anchors { fill: parent; margins: 1 }
        radius: Look.round(9)
        color: Look.fade(root.tone, 0.15 * root.lit)
        border { width: 1; color: Look.fade(root.tone, root.activeFocus ? 0.9 : Math.min(1, 0.55 * root.lit * root.lit)) }
    }
    Glyph {
        id: sign
        x: root.named ? 11 : (parent.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        text: root.glyph; size: 17
        color: !root.enabled ? Look.fade(Look.dim, 0.4) : root.on ? root.tone : root.hot ? Look.fg : Look.dim
        scale: 1 + 0.08 * Math.max(0, root.lit)
        Behavior on color { ColorAnimation { duration: Look.quick } }
    }
    Words {
        visible: root.named
        anchors { left: parent.left; leftMargin: 38; right: sign2.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        elide: Text.ElideRight
        text: root.words
        color: sign.color
    }
    Small {
        id: sign2
        visible: root.named && root.key
        anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter }
        mono: true; px: 10; text: root.key; color: Look.fade(Look.dim, root.on ? 1 : 0.55)
    }
}
