import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: 470; implicitHeight: 470
    Dial { anchors.centerIn: parent; radius: 205; outer: true; major: root.tone; rotation: -90 - Clock.s * 6; Behavior on rotation { enabled: !root.still && Motion.allowed; RotationAnimation { duration: 500; direction: RotationAnimation.Shortest; easing.type: Easing.OutBack } } }
    Dial { anchors.centerIn: parent; radius: 160; major: Theme.peri; rotation: -90 - Clock.m * 6; Behavior on rotation { RotationAnimation { duration: 900; direction: RotationAnimation.Shortest; easing.type: Easing.InOutCubic } } }
    Rectangle { x: parent.width / 2 - 1; y: 8; width: 2; height: 92; gradient: Gradient { GradientStop { position: 0; color: root.tone } GradientStop { position: 1; color: "transparent" } } }
    Column {
        visible: root.opt("middle") === "time"
        anchors.centerIn: parent
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Clock.hour + ":" + Clock.minute; font.pixelSize: 58; font.weight: Font.ExtraLight; color: Theme.fg }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(Clock.now, "ddd d MMM").toUpperCase(); track: 3; color: root.tone }
    }
    Image { visible: root.opt("middle") === "fox"; anchors.centerIn: parent; width: 170; height: 170; source: Quickshell.shellPath("assets/furarchy-mark.png"); sourceSize: Qt.size(340, 340); mipmap: true }
}
