import QtQuick
import qs.core

// Floating capitals, no box: lights up neon on hover, like the login screen.
Item {
    id: root
    property alias text: label.text
    property alias size: label.font.pixelSize
    property bool on: false
    property bool danger: false
    property int align: Text.AlignHCenter
    property real pad: 10
    signal clicked()
    implicitWidth: label.implicitWidth + pad * 2
    implicitHeight: 28
    opacity: enabled ? 1 : 0.4
    Label {
        id: label
        anchors.fill: parent
        anchors.leftMargin: root.pad; anchors.rightMargin: root.pad
        horizontalAlignment: root.align
        track: 2
        font.capitalization: Font.AllUppercase
        color: root.danger ? Theme.rose : root.on || area.containsMouse ? Theme.neon : Theme.dim
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: { Sounds.play("press"); root.clicked() } }
}
