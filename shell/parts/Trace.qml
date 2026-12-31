import QtQuick
import qs.core

// The glowing line under the password field. A quiet one towards the modern end.
Rectangle {
    property color tone: Theme.neon
    property real strength: 1
    readonly property real seen: strength * (0.35 + 0.65 * Style.icon)
    height: 1
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 0.25; color: Qt.alpha(tone, 0.45 * seen) }
        GradientStop { position: 0.72; color: Qt.alpha(tone, seen) }
        GradientStop { position: 1; color: "transparent" }
    }
}
