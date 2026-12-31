import qs.core
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.sidebarRight.controls
import qs.services
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

Item {
    id: root
    readonly property int count: Notifications.list.length

    NotificationListView {
        id: listview
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: statusRow.top
        anchors.bottomMargin: 6
        spacing: 5
        clip: true

        // Rectangular clipping is enough where corners are cut. Only round
        // ones need a separate texture and mask over the entire list.
        layer.enabled: Appearance.rounding.normal > 6 && GraphicsInfo.api !== GraphicsInfo.Software // which draws no masks
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: listview.width
                height: listview.height
                radius: Appearance.rounding.normal
            }
        }
    }

    EmptyIndicator {
        anchors.fill: listview
        shown: root.count === 0
        icon: Notifications.silent ? "notifications_paused" : "notifications_active"
        caption: Translation.tr("All caught up")
    }

    ButtonGroup {
        id: statusRow
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }

        NotificationStatusButton {
            Layout.fillWidth: true
            buttonIcon: toggled ? "notifications_paused" : "notifications"
            buttonText: root.count === 1 ? Translation.tr("1 notification")
                : Translation.tr("%1 notifications").arg(root.count)
            detail: toggled ? Translation.tr("Do not disturb") : Translation.tr("Alerts on")
            toggled: Notifications.silent
            Accessible.name: buttonText + ", " + detail
            onClicked: Notifications.silent = !Notifications.silent
            StyledToolTip { text: Translation.tr("Do not disturb") }
        }
        NotificationStatusButton {
            Layout.fillWidth: false
            buttonIcon: "delete_sweep"
            enabled: root.count > 0
            Accessible.name: Translation.tr("Clear all notifications")
            onClicked: Notifications.discardAllNotifications()
            StyledToolTip {
                extraVisibleCondition: root.count > 0
                text: Translation.tr("Clear all notifications")
            }
        }
    }
}
