import qs.core
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

GroupButton {
    id: button
    required property string buttonIcon
    property string detail: ""
    readonly property color accent: toggled ? Appearance.colors.colSubtext : Appearance.colors.colPrimary

    baseHeight: 46
    baseWidth: baseHeight
    clickedWidth: baseWidth + 6
    buttonRadius: Appearance.rounding.normal
    buttonRadiusPressed: Appearance.rounding.small
    colBackground: Appearance.colors.colLayer2
    colBackgroundHover: Appearance.colors.colLayer2Hover
    colBackgroundActive: Appearance.colors.colLayer2Active
    colBackgroundToggled: colBackground
    colBackgroundToggledHover: colBackgroundHover
    colBackgroundToggledActive: colBackgroundActive

    contentItem: RowLayout {
        anchors.fill: parent
        anchors.margins: 5
        spacing: 8
        Rectangle {
            Layout.fillHeight: true
            implicitWidth: height
            radius: Style.between(0, 12)
            color: button.detail ? Qt.alpha(button.accent, 0.12) : "transparent"
            border.width: button.detail ? 1 : 0
            border.color: Qt.alpha(button.accent, 0.55)
            MaterialSymbol {
                anchors.centerIn: parent
                text: button.buttonIcon
                iconSize: 21
                color: button.detail ? button.accent
                    : !button.enabled ? Appearance.colors.colSubtext
                    : button.hovered ? Appearance.colors.colError : Appearance.colors.colOnLayer1
                opacity: button.enabled ? 1 : 0.45
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: button.buttonText !== ""
            text: button.buttonText
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer2
        }
        StyledText {
            Layout.rightMargin: 7
            Layout.maximumWidth: button.width * 0.44
            visible: button.detail !== ""
            text: button.detail
            elide: Text.ElideRight
            color: button.accent
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
    }
}
