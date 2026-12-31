import QtQuick
import ".."

// One design to choose, by its own picture.
Tap {
    id: root
    property var it: ({ id: "", name: "", picture: null })
    property bool on: false             // chosen
    property bool now: false            // in use
    property real tall: 86
    height: tall + 30
    Accessible.name: it.name
    Accessible.role: Accessible.RadioButton
    Accessible.checked: on
    Thumb {
        id: picture
        width: parent.width; height: root.tall
        file: root.it.picture ?? ""; glyph: "\u{F0004}"
        opacity: root.on || root.hot ? 1 : 0.72
        Behavior on opacity { NumberAnimation { duration: Look.quick } }
    }
    Loader {
        anchors.fill: picture
        opacity: picture.opacity
        active: !!root.it.colors
        sourceComponent: LoginSample { colors: root.it.colors; clock24: colors.clock24 === "true"; ambient: colors.ambient === "true"; battery: colors.showBattery === "true"; effects: colors.effects }
    }
    Rectangle {
        anchors.fill: picture
        color: "transparent"; radius: Look.round(6)
        border { width: root.on ? 2 : 1; color: root.on ? Look.accent : Look.fade(root.hot ? Look.accent : Look.line, root.hot ? 0.8 : 0.5) }
        Behavior on border.color { ColorAnimation { duration: Look.quick } }
    }
    Words { anchors { left: parent.left; top: picture.bottom; topMargin: 7 } width: parent.width - (root.now ? used.implicitWidth + 6 : 0); text: root.it.name; elide: Text.ElideRight; font.pixelSize: 11; color: root.on ? Look.accent : root.hot ? Look.fg : Look.dim }
    Words { id: used; anchors { right: parent.right; top: picture.bottom; topMargin: 7 } visible: root.now; text: "in use"; color: Look.second; font.pixelSize: 11 }
}
