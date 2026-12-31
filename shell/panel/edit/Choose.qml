import QtQuick
import qs.core
import qs.parts
import qs.menu
import qs.panel
import qs.modules.common.widgets

// One of many, from a menu: { label, glyph, checked, run, sub }.
Rectangle {
    id: root
    radius: Style.between(0, 9)
    property string text
    property string title
    property string symbol: ""
    property bool faint: false
    property var rows: () => []
    implicitWidth: sign.x + words.implicitWidth + 30; implicitHeight: 32
    activeFocusOnTab: true
    Accessible.role: Accessible.ButtonMenu
    Accessible.name: title + ": " + text
    color: Qt.alpha(Theme.neon, area.pressed ? 0.2 : area.containsMouse || activeFocus ? 0.11 : 0.03)
    border { width: 1; color: Qt.alpha(Theme.neon, area.containsMouse || activeFocus ? 0.8 : faint ? 0.16 : 0.3) }
    Behavior on color { ColorAnimation { duration: Theme.fast } }
    Behavior on border.color { ColorAnimation { duration: Theme.fast } }
    function open() { const p = mapToItem(null, 0, height + 2); Sounds.play("press"); Menus.open(Panels.editScreen, p.x, p.y, title, () => root.rows()) }
    Keys.onReturnPressed: open()
    Keys.onSpacePressed: open()
    MaterialSymbol { id: sign; x: 8; anchors.verticalCenter: parent.verticalCenter; width: root.symbol ? 22 : 2; text: root.symbol; iconSize: 16; color: Theme.neon }
    Label { id: words; anchors { left: sign.right; right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } text: root.text; color: root.faint ? Theme.dim : Theme.fg; font.pixelSize: 12; track: 0.2 }
    MaterialSymbol { anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } text: "expand_more"; iconSize: 16; color: Theme.dim }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: Sounds.play("hover"); onClicked: root.open() }
}
