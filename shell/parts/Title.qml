import QtQuick
import qs.core

// The head of a widget: a name, and something short on the right.
Item {
    id: root
    property alias text: name.text
    property alias side: about.text
    property color tone: Theme.neon
    implicitWidth: name.implicitWidth + (about.text ? about.implicitWidth + 24 : 0); implicitHeight: 20
    Label { id: name; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width - (about.text ? about.width + 12 : 0)); font.capitalization: Font.AllUppercase; font.pixelSize: 11; track: 3; color: root.tone }
    Label { id: about; anchors { right: parent.right; verticalCenter: parent.verticalCenter } font.pixelSize: 11; track: 0.5 }
}
