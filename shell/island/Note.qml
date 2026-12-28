import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.core
import qs.parts
import qs.services as II

// A notification. It waits while the pointer is on it.
Item {
    id: root
    property real wide: 440
    property bool compact: false
    // Keeps showing the last one while the island closes.
    property var note: null
    Component.onCompleted: note = Live.note
    Connections { target: Live; function onNoteChanged() { if (Live.note) root.note = Live.note } }
    readonly property bool urgent: (note?.urgency ?? "").toLowerCase() === "critical"
    readonly property var acts: (note?.actions ?? []).filter(a => a.identifier !== "default" && a.text)
    readonly property int more: II.Notifications.popupList.length - 1
    // Tags away first, then the signs that were written in their place.
    function plain(s) { const signs = { lt: "<", gt: ">", quot: '"', apos: "'", "#39": "'", nbsp: " ", amp: "&" }; return s.replace(/<[^>]*>/g, "").replace(/&(lt|gt|quot|apos|#39|nbsp|amp);/g, (_, n) => signs[n]).trim() }
    implicitWidth: wide
    implicitHeight: Math.max(44, words.height)

    HoverHandler { id: over; onHoveredChanged: if (root.note) { if (hovered) II.Notifications.cancelTimeout(root.note.notificationId); else away.restart() } }
    Timer { id: away; interval: 1500; onTriggered: if (root.note && !over.hovered) II.Notifications.timeoutNotification(root.note.notificationId) }
    TapHandler {
        onTapped: {
            const n = root.note
            if (n.actions.some(a => a.identifier === "default")) II.Notifications.attemptInvokeAction(n.notificationId, "default")
            else II.Notifications.timeoutNotification(n.notificationId)
        }
    }
    ClippingRectangle {
        id: face
        width: 44; height: 44; radius: 14; color: Qt.alpha(Theme.steel, 0.35)
        HoloIcon {
            project: !root.note?.image
            sourceSize: Qt.size(88, 88)
            anchors.fill: parent; anchors.margins: root.note?.image ? 0 : 8
            source: root.note?.image || Quickshell.iconPath(root.note?.appIcon || II.AppSearch.guessIcon(root.note?.appName ?? ""), "dialog-information")
        }
    }
    Column {
        id: words
        anchors { left: face.right; leftMargin: 14; right: parent.right }
        spacing: 3
        Item {
            width: parent.width; height: 16
            Label { anchors.left: parent.left; text: (root.note?.appName || "Notification") + (root.more > 0 ? "  +" + root.more : ""); font.pixelSize: 10; track: 1.5; color: root.urgent ? Theme.rose : Theme.peri; font.capitalization: Font.AllUppercase }
            TextButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "✕"; pad: 4; onClicked: II.Notifications.discardNotification(root.note.notificationId) }
        }
        Label { width: parent.width; text: root.note?.summary ?? ""; color: Theme.fg; font.pixelSize: 14; track: 0 }
        Label { width: parent.width; visible: text; text: root.plain(root.note?.body ?? ""); font.pixelSize: 12; track: 0; wrapMode: Text.Wrap; maximumLineCount: root.compact ? 2 : root.urgent ? 12 : 3 }
        Row {
            visible: root.acts.length > 0
            x: -10
            Repeater { model: root.acts.slice(0, 3); TextButton { required property var modelData; text: modelData.text; size: 10; on: true; onClicked: II.Notifications.attemptInvokeAction(root.note.notificationId, modelData.identifier) } }
        }
    }
}
