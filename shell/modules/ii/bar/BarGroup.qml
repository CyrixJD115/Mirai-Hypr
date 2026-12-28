import qs.parts
import qs.core
import qs.modules.common
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property bool vertical: false
    property real padding: 5
    implicitWidth: vertical ? Appearance.sizes.baseVerticalBarWidth : (gridLayout.implicitWidth + padding * 2)
    implicitHeight: vertical ? (gridLayout.implicitHeight + padding * 2) : Appearance.sizes.baseBarHeight
    default property alias items: gridLayout.children

    Rectangle {
        id: background
        anchors {
            fill: parent
            topMargin: root.vertical ? 0 : 4
            bottomMargin: root.vertical ? 0 : 4
            leftMargin: root.vertical ? 4 : 0
            rightMargin: root.vertical ? 4 : 0
        }
        color: Config.options?.bar.borderless || Settings.o.hologram ? "transparent" : Appearance.colors.colLayer1
        Backing { id: back; visible: Settings.o.hologram && !Config.options?.bar.borderless; cut: 8; glow: 0.12; grid: 0; body: 0.5; open: 0; shown: Ui.awake; flat: !root.vertical }
        radius: Appearance.rounding.small
        border.width: Config.options?.bar.borderless || Settings.o.hologram ? 0 : 1
        border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.5)
    }

    Reveal {
        frame: back
        active: true
        GridLayout {
            id: gridLayout
            columns: root.vertical ? 1 : -1
            anchors {
                verticalCenter: root.vertical ? undefined : parent.verticalCenter
                horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
                left: root.vertical ? undefined : parent.left
                right: root.vertical ? undefined : parent.right
                top: root.vertical ? parent.top : undefined
                bottom: root.vertical ? parent.bottom : undefined
                margins: root.padding
            }
            columnSpacing: 4
            rowSpacing: 12
        }
    }
}