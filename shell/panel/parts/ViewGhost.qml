import QtQuick
import qs.core
import qs.parts as Mirai

// What follows the pointer while a window is carried to another place.
Item {
    id: root
    property var item: null // of ViewPlaces.windows
    property point at
    property real size: 24
    property color tone: Theme.amber
    property string icon
    onItemChanged: if (item) icon = ViewPlaces.icon(item.appId)
    z: 20
    x: at.x - width / 2; y: at.y - height / 2
    width: size; height: size
    opacity: item ? 1 : 0
    visible: opacity > 0
    scale: 0.7 + 0.3 * opacity
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    Rectangle { anchors.fill: parent; radius: Settings.o.hologram ? 0 : 5; color: Qt.alpha(Theme.ink, 0.8); border { width: 1; color: root.tone } }
    Mirai.HoloIcon { anchors.centerIn: parent; implicitSize: Math.round(root.size * 0.7); width: implicitSize; height: implicitSize; source: root.icon; lit: 1 }
}
