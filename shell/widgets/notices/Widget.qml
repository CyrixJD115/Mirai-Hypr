import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II

Base {
    id: root
    readonly property var last: [...II.Notifications.list].sort((a, b) => b.time - a.time).slice(0, opt("count"))
    implicitWidth: opt("width"); implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 8
        Item {
            width: parent.width; height: 24
            Title { width: parent.width - 40; text: "Notifications"; tone: root.tone; side: II.Notifications.silent ? "quiet" : II.Notifications.list.length || "" }
            Glyph { anchors.right: parent.right; y: -4; size: 14; symbol: "clear_all"; enabled: II.Notifications.list.length > 0; onClicked: II.Notifications.discardAllNotifications() }
        }
        Label { visible: !root.last.length; text: "Nothing new."; track: 0 }
        Repeater {
            model: root.last
            Item {
                id: one
                required property var modelData
                width: col.width; height: 34
                Rectangle { width: 1; height: parent.height; color: one.modelData.urgency === "critical" ? Theme.rose : root.tone }
                Label { x: 10; width: parent.width - 70; text: one.modelData.summary; font.pixelSize: 12; track: 0; color: Theme.fg }
                Label { anchors.right: parent.right; text: one.modelData.appName; font.pixelSize: 9; track: 0.3; width: Math.min(implicitWidth, 56) }
                Label { x: 10; y: 17; width: parent.width - 10; text: one.modelData.body.replace(/<[^>]+>/g, "").replace(/\n/g, " "); font.pixelSize: 11; track: 0 }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: II.Notifications.discardNotification(one.modelData.notificationId) }
            }
        }
    }
}
