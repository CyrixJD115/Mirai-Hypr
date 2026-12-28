import QtQuick
import qs.core

// The glowing line under the password field.
Rectangle {
    property color tone: Theme.neon
    property real strength: 1
    height: 1
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 0.25; color: Qt.alpha(tone, 0.45 * strength) }
        GradientStop { position: 0.72; color: Qt.alpha(tone, strength) }
        GradientStop { position: 1; color: "transparent" }
    }
}
