import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

// Click for the next place, right-click to refresh, hover for all of them.
MouseArea {
    id: root
    implicitWidth: rowLayout.implicitWidth + 20
    implicitHeight: Appearance.sizes.barHeight
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    onPressed: mouse => mouse.button === Qt.RightButton ? Weather.getData() : Weather.next()

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        MaterialSymbol {
            fill: 0
            text: Icons.getWeatherIcon(Weather.data.wCode) ?? "cloud"
            iconSize: Appearance.font.pixelSize.large
            color: Appearance.colors.colPrimary
        }
        StyledText { font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1; text: Weather.data.temp }
        StyledText { font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext; text: Weather.data.city }
    }
    WeatherPopup { hoverTarget: root }
}
