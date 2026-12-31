import QtQuick
import ".."

// How the chosen colours and options go together, drawn small. The design itself is
// seen with "Preview".
Item {
    id: root
    property var colors: ({})
    property bool clock24: true
    property bool ambient: true
    property bool battery: false
    property string effects: "high"
    clip: true
    function c(name, or_) { return colors?.[name] ?? or_ }
    component Turn: Behavior { ColorAnimation { duration: Look.slow } }
    Rectangle { anchors.fill: parent; color: root.c("bg", "#101010"); Turn on color {} }
    Rectangle { // the light behind it
        anchors.fill: parent
        opacity: root.ambient ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Look.slow } }
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(root.c("ink", "#000000"), 0.9) }
            GradientStop { position: 1; color: Qt.alpha(root.c("accent2", "#808080"), 0.28) }
        }
    }
    Repeater { // rings
        model: 3
        Rectangle {
            required property int index
            readonly property bool seen: root.effects === "high" || root.effects === "low" && index === 1
            anchors.centerIn: parent
            width: root.height * (0.92 + index * 0.34); height: width; radius: width / 2
            color: "transparent"; border { width: 1; color: Qt.alpha(root.c(index === 1 ? "accent2" : "accent", "#808080"), 0.42 - index * 0.1) }
            opacity: seen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Look.slow } }
        }
    }
    Column {
        anchors.centerIn: parent
        spacing: root.height * 0.05
        Written { anchors.horizontalCenter: parent.horizontalCenter; text: root.clock24 ? "19:42" : "7:42 PM"; color: root.c("fg", "#ffffff"); font { pixelSize: root.height * 0.19; weight: Font.Light } }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.height * 0.86; height: root.height * 0.15; radius: 2
            color: Qt.alpha(root.c("ink", "#000000"), 0.6); border { width: 1; color: root.c("accent", "#808080") }
            Turn on border.color {}
            Row { anchors.centerIn: parent; spacing: 5; Repeater { model: 6; Rectangle { width: 4; height: 4; radius: 2; color: root.c("fg", "#ffffff") } } }
        }
        Words { anchors.horizontalCenter: parent.horizontalCenter; text: "hyprland"; color: root.c("dim", "#a0a0a0"); font.pixelSize: root.height * 0.062 }
    }
    Words { anchors { right: parent.right; top: parent.top; margins: 8 } opacity: root.battery ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.quick } } text: "82 %"; color: root.c("steel", "#a0a0a0"); font.pixelSize: root.height * 0.062 }
    Rectangle { anchors { left: parent.left; bottom: parent.bottom; margins: 8 } width: 14; height: 3; color: root.c("rose", "#808080"); Turn on color {} }
}
