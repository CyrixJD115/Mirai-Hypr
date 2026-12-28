
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import qs.modules.ii.background.widgets.clock

Rectangle {
    id: rect
    readonly property string dialStyle: DialLook.dialNumberStyle

    StyledText {
        anchors.centerIn: parent
        color: Appearance.colors.colSecondaryHover
        text: Qt.locale().toString(DateTime.clock.date, "dd")
        font {
            family: Appearance.font.family.expressive
            pixelSize: 20
            weight: 1000
        }
    }
}
