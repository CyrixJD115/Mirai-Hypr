import QtQuick
import qs.core

Rectangle {
    id: link
    required property string text
    signal activated()
    width: caption.implicitWidth + 26
    radius: 8
    border.color: Qt.alpha(Theme.neon, over.hovered ? 0.95 : 0.36)
    color: Qt.alpha(Theme.neon, over.hovered ? 0.16 : 0.05)
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: link.activated()
    Label { id: caption; anchors.centerIn: parent; text: link.text; font.pixelSize: 11; color: Theme.neon; track: 0.5 }
    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: link.activated() }
}
