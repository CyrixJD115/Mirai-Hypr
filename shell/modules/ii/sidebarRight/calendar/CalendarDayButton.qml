import qs.modules.common
import QtQuick

// Dates are read-only. A full button with an offscreen ripple mask per cell
// makes the sidebar expensive to map, even when kept loaded.
Rectangle {
    id: root
    required property string day
    required property bool today
    required property bool inMonth

    radius: Appearance.rounding.small
    color: today ? Qt.alpha(Appearance.colors.colPrimary, 0.14)
        : inMonth ? Appearance.colors.colLayer2 : "transparent"
    border.width: today ? 1 : 0
    border.color: Qt.alpha(Appearance.colors.colPrimary, 0.6)

    Text {
        anchors.centerIn: parent
        text: root.day
        font.family: Appearance.font.family.numbers
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: root.today ? Font.DemiBold : Font.Normal
        renderType: Text.NativeRendering
        color: root.today ? Appearance.colors.colPrimary
            : root.inMonth ? Appearance.colors.colOnLayer2 : Appearance.colors.colSubtext
        opacity: root.inMonth ? 1 : 0.65
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }
}
