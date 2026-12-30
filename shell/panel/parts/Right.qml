import QtQuick
import qs
import qs.core
import qs.parts as Mirai
import qs.services
import qs.modules.common

// Sound, network and notices at a glance. It opens the right sidebar.
BitPart {
    id: root
    ownInput: true
    readonly property real size: Math.round(Math.min(host.thick * 0.56, 18 * unit))
    readonly property real gap: Math.round((vertical ? 6 : 10) * Math.min(1.4, unit))
    readonly property color ink: GlobalStates.sidebarRightOpen || button.pointed ? tone : Theme.fg
    readonly property int unread: Notifications.unread
    readonly property string layout_: HyprlandXkb.layoutCodes.length > 1 ? HyprlandXkb.currentLayoutCode.split(":").map(l => l.split("-")[0].slice(0, 3)).join(" ").toUpperCase() : ""
    readonly property bool counts: Config.options.bar.indicators.notifications.showUnreadCount
    implicitWidth: vertical ? host.thick - 6 : signs.implicitWidth + 14
    implicitHeight: vertical ? signs.implicitHeight + 12 : Math.min(host.thick - 6, size * 1.8)
    onClicked: button => { if (button === Qt.MiddleButton) Notifications.silent = !Notifications.silent }
    readonly property string said: [
        Audio.sink?.audio?.muted ? "Sound is off" : "", Audio.source?.audio?.muted ? "Microphone is off" : "",
        Network.networkName || "", BluetoothStatus.available ? "Bluetooth " + (BluetoothStatus.connected ? "connected" : BluetoothStatus.enabled ? "on" : "off") : "",
        Notifications.silent ? "Do not disturb" : unread > 0 ? unread + (unread === 1 ? " new notice" : " new notices") : ""].filter(Boolean).join(" · ")
    BitButton {
        id: button
        host: root.host
        anchors.centerIn: parent
        width: root.vertical ? root.host.thick - 6 : root.width; height: root.vertical ? root.height : Math.min(root.host.thick - 6, root.size * 1.8)
        tone: root.tone; on: GlobalStates.sidebarRightOpen
        tip: GlobalStates.sidebarRightOpen ? "" : root.said
        onAct: GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen
        Grid {
            id: signs
            x: Math.round((parent.width - width + (root.vertical ? 0 : root.gap)) / 2); y: Math.round((parent.height - height + (root.vertical ? root.gap : 0)) / 2)
            columns: root.vertical ? 1 : 9
            horizontalItemAlignment: Grid.AlignHCenter; verticalItemAlignment: Grid.AlignVCenter
            component Sign: BitSign { size: root.size; vertical: root.vertical; gap: root.gap; color: root.ink; fill: 1 }
            Sign { symbol: "volume_off"; shown: Audio.sink?.audio?.muted ?? false; color: Theme.amber }
            Sign { symbol: "mic_off"; shown: Audio.source?.audio?.muted ?? false; color: Theme.amber }
            Item {
                visible: root.layout_ !== ""
                implicitWidth: code.implicitWidth + (root.vertical ? 0 : root.gap); implicitHeight: code.implicitHeight + (root.vertical ? root.gap : 0)
                BitSwap { id: code; text: root.layout_; size: root.small; track: 0.5; color: root.ink; moving: root.awake }
            }
            Item {
                id: bell
                property real there: Notifications.silent || root.unread > 0 ? 1 : 0
                Behavior on there { NumberAnimation { duration: Theme.slow; easing.type: Easing.InOutCubic } }
                visible: there > 0.01
                opacity: there
                readonly property real wide: root.size + (count.visible ? count.width : 0)
                implicitWidth: root.vertical ? root.size : (wide + root.gap) * there
                implicitHeight: root.vertical ? (root.size + (count.visible ? count.height : 0) + root.gap) * there : root.size
                BitSign { symbol: Notifications.silent ? "notifications_paused" : "notifications"; size: root.size; color: Notifications.silent ? Theme.dim : Theme.amber; fill: 1 }
                BitRoll {
                    id: count
                    visible: root.counts && root.unread > 0 && !Notifications.silent
                    x: root.vertical ? (root.size - width) / 2 : root.size + 1; y: root.vertical ? root.size - 2 : (root.size - height) / 2
                    text: root.unread > 99 ? "99" : root.unread || 1; size: root.small; color: Theme.amber; moving: root.awake
                }
            }
            Sign { symbol: Network.materialSymbol }
            Sign { shown: BluetoothStatus.available; symbol: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"; color: BluetoothStatus.connected ? root.tone : root.ink }
        }
    }
}
