pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import qs.core
import qs.parts
import qs.modules.common.widgets

Controls.AbstractButton {
    id: root
    property string symbol: ""
    property string hint: ""
    property bool selected: false
    property color tone: Theme.neon
    readonly property color ink: selected || hovered || down ? tone : Theme.fg
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    implicitWidth: Math.max(36, parts.implicitWidth + 20)
    implicitHeight: 36
    opacity: enabled ? 1 : 0.45
    Accessible.name: text || hint
    onPressed: Sounds.play("press")
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    background: Rectangle {
        radius: Settings.o.hologram ? 3 : 14
        color: root.selected || root.hovered ? Qt.alpha(root.tone, root.down ? 0.26 : 0.13) : Qt.alpha(Theme.steel, 0.15)
        border.width: root.selected || root.activeFocus ? 1 : 0
        border.color: Qt.alpha(root.tone, 0.55)
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }
    contentItem: Item {
        Row {
            id: parts
            anchors.centerIn: parent
            spacing: 7
            MaterialSymbol {
                visible: !!root.symbol
                anchors.verticalCenter: parent.verticalCenter
                text: root.symbol
                color: root.ink
                iconSize: root.text ? 18 : 21
                fill: root.selected ? 1 : 0
            }
            Label {
                visible: !!root.text
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                font.pixelSize: 12
                track: 0
                color: root.ink
            }
        }
    }
    StyledToolTip { text: root.hint; extraVisibleCondition: !!root.hint; delay: 400 }
}
