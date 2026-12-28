import QtQuick
import QtQuick.Controls as Controls
import qs.core
import qs.parts

Controls.AbstractButton {
    id: control
    property bool selected: false
    property color accent: Theme.neon
    property bool tab: false
    property string brand: ""
    implicitWidth: caption.implicitWidth + 20
    implicitHeight: 30
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    Accessible.selected: selected
    onHoveredChanged: if (hovered) Sounds.play("hover")
    onClicked: Sounds.play("press")
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    background: Rectangle {
        radius: control.tab ? 0 : 6
        color: Qt.alpha(control.accent, control.pressed ? 0.25 : control.hovered ? 0.16 : control.selected ? 0.12 : control.tab ? 0 : 0.04)
        border.color: Qt.alpha(control.accent, control.selected && !control.tab ? 0.48 : 0)
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: control.selected ? 2 : 1
            visible: control.tab
            color: Qt.alpha(control.accent, control.selected ? 1 : 0.18)
        }
    }
    contentItem: Label {
        id: caption
        leftPadding: control.brand ? 20 : 0
        Loader {
            active: !!control.brand
            x: Math.max(0, (parent.width - caption.implicitWidth) / 2)
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: ProviderLogo { brand: control.brand; size: 16; ink: control.accent }
        }
        track: 0
        text: control.text
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: 12
        font.weight: control.selected ? Font.Bold : Font.Medium
        color: control.selected || control.hovered ? control.accent : Theme.fg
    }
}
