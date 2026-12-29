import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Sound, network and notices at a glance; opens the right sidebar.
RippleButton {
    id: root
    property bool vertical: false
    readonly property real gap: vertical ? 6 : 15
    implicitWidth: signs.implicitWidth + (vertical ? 12 : 20)
    implicitHeight: signs.implicitHeight + (vertical ? 8 : 10)

    buttonRadius: Appearance.rounding.full
    colBackgroundHover: Appearance.colors.colLayer1Hover
    colRipple: Appearance.colors.colLayer1Active
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    toggled: GlobalStates.sidebarRightOpen
    property color colText: toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0
    Behavior on colText { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    onPressed: GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen

    component Sign: MaterialSymbol { iconSize: Appearance.font.pixelSize.larger; color: root.colText }
    component Hidden: Revealer {
        property real after: reveal ? root.gap : 0
        vertical: root.vertical
        Layout.fillHeight: !root.vertical
        Layout.fillWidth: root.vertical
        Layout.rightMargin: root.vertical ? 0 : after
        Layout.bottomMargin: root.vertical ? after : 0
        Behavior on after { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    }

    GridLayout {
        id: signs
        anchors.centerIn: parent
        columns: root.vertical ? 1 : -1
        rowSpacing: 0; columnSpacing: 0
        Hidden { reveal: Audio.sink?.audio?.muted ?? false; Sign { text: "volume_off" } }
        Hidden { reveal: Audio.source?.audio?.muted ?? false; Sign { text: "mic_off" } }
        HyprlandXkbIndicator {
            vertical: root.vertical
            Layout.alignment: Qt.AlignCenter
            Layout.rightMargin: root.vertical ? 0 : root.gap
            Layout.bottomMargin: root.vertical ? root.gap : 0
            color: root.colText
        }
        Hidden {
            reveal: Notifications.silent || Notifications.unread > 0
            implicitHeight: reveal ? unread.implicitHeight : 0
            implicitWidth: reveal ? unread.implicitWidth : 0
            NotificationUnreadCount { id: unread; color: root.colText }
        }
        Sign { text: Network.materialSymbol }
        Sign {
            Layout.leftMargin: root.vertical ? 0 : root.gap
            Layout.topMargin: root.vertical ? root.gap : 0
            visible: BluetoothStatus.available
            text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
        }
    }
}
