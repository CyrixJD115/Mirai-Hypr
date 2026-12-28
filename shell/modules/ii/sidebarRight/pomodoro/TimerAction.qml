import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

RippleButton {
    id: button
    required property string symbol
    property bool reset: false
    readonly property color accent: reset ? Appearance.colors.colError : Appearance.colors.colPrimary
    implicitHeight: 36
    implicitWidth: Math.max(108, contentItem.implicitWidth + 24)
    colBackground: Qt.alpha(accent, 0.12)
    colBackgroundHover: Qt.alpha(accent, 0.2)
    colRipple: Qt.alpha(accent, 0.28)
    Accessible.name: buttonText

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        radius: button.buttonRadius
        border.color: Qt.alpha(button.accent, 0.5)
    }
    contentItem: Item {
        implicitWidth: row.implicitWidth
        RowLayout {
            id: row
            anchors.centerIn: parent
            MaterialSymbol {
                iconSize: 19
                text: button.symbol
                color: button.accent
            }
            StyledText {
                text: button.buttonText
                color: button.accent
                font.pixelSize: Appearance.font.pixelSize.smallie
            }
        }
    }
}
