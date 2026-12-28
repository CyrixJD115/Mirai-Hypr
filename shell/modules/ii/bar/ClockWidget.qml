import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import qs.core as Core
import QtQuick.Layouts

Item {
    id: root
    property bool borderless: Config.options.bar.borderless
    property bool showDate: Config.options.bar.verbose
    implicitWidth: rowLayout.implicitWidth
    implicitHeight: Appearance.sizes.barHeight

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        spacing: 4

        Row {
            spacing: 7
            StyledText { font.pixelSize: Appearance.font.pixelSize.large; color: Core.Theme.fg; text: Core.Clock.hour }
            StyledText { font.pixelSize: Appearance.font.pixelSize.large; color: Core.Theme.neon; text: Core.Clock.minute }
        }

        StyledText {
            visible: root.showDate
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
            text: "•"
        }

        StyledText {
            visible: root.showDate
            font.pixelSize: Appearance.font.pixelSize.small
            color: Core.Theme.peri
            text: DateTime.longDate.toUpperCase()
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: !Config.options.bar.tooltips.clickToShow

        ClockWidgetPopup {
            hoverTarget: mouseArea
        }
    }
}
