import QtQuick
import qs.core
import qs.parts as Mirai
import qs.modules.common.widgets

// One line of details: a sign, what it is, and how much.
Item {
    id: root
    property string symbol
    property string text
    property string value
    property color tone: Theme.neon
    implicitWidth: Math.max(210, name.implicitWidth + much.implicitWidth + 44); implicitHeight: 22
    MaterialSymbol { id: sign; anchors.verticalCenter: parent.verticalCenter; text: root.symbol; iconSize: 16; color: root.tone }
    Mirai.Label { id: name; x: 24; width: root.width - 24 - much.width - 8; height: parent.height; text: root.text; track: 0.2 }
    Mirai.Label { id: much; anchors.right: parent.right; height: parent.height; text: root.value; track: 0; color: Theme.fg }
}
