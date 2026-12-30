import QtQuick
import qs.addons as A

// What add-ons bring for a panel.
BitPart {
    id: root
    ownInput: true
    wanted: inside.along > 0
    implicitWidth: inside.implicitWidth
    implicitHeight: inside.implicitHeight
    A.InBar { id: inside; anchors.centerIn: parent; screen: root.host.screen; vertical: root.vertical; far: root.host.far; thick: root.host.thick; zoom: root.unit; awake: root.awake }
}
