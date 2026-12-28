import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.parts as Parts

Item {
    id: root
    required property string icon
    required property string caption
    required property bool shown
    property color accent: Appearance.colors.colPrimary

    opacity: shown ? 1 : 0
    visible: opacity > 0
    clip: true
    Behavior on opacity {
        animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
    }

    ColumnLayout {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -20 * (1 - root.opacity)
        width: parent.width
        spacing: 10
        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 72
            implicitHeight: 72
            visible: root.height > 110
            Parts.Ring {
                anchors.fill: parent
                tone: Qt.alpha(root.accent, 0.55)
                value: 1
                segments: 36
                thickness: 4
                rotation: -30 * (1 - root.opacity)
            }
            MaterialSymbol {
                anchors.centerIn: parent
                iconSize: 34
                text: root.icon
                color: root.accent
            }
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnLayer1
            text: root.caption
        }
    }
}
