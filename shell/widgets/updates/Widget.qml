import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II
import qs.modules.common

Base {
    id: root
    readonly property int count: II.Updates.count
    implicitWidth: 230; implicitHeight: 74
    Title { width: parent.width; text: "Updates"; tone: root.tone; side: II.Updates.checking ? "looking…" : "" }
    Label { y: 24; text: II.Updates.available ? root.count : "–"; font.pixelSize: 36; font.weight: Font.Light; track: 0; color: II.Updates.updateStronglyAdvised ? Theme.rose : II.Updates.updateAdvised ? Theme.amber : Theme.fg }
    Column {
        anchors { right: parent.right; rightMargin: -10; bottom: parent.bottom }
        TextButton { anchors.right: parent.right; size: 10; text: "Look again"; enabled: !II.Updates.checking && II.Updates.available; onClicked: II.Updates.refresh() }
        TextButton { anchors.right: parent.right; size: 10; text: "Update"; on: root.count > 0; enabled: root.count > 0; onClicked: Quickshell.execDetached(["sh", "-c", Config.options.apps.update]) }
    }
}
