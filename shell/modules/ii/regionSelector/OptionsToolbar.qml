pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.utils
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

Toolbar {
    id: root
    required property int action
    required property int selectionMode
    signal modeSelected(int mode)
    signal dismiss()

    ToolbarButton {
        visible: root.action === RegionSelection.SnipAction.Search
        horizontalPadding: 10
        implicitWidth: implicitContentWidth + horizontalPadding * 2
        onClicked: ScreenshotAction.provider = ScreenshotAction.provider === "lens" ? "saucenao" : "lens"
        contentItem: Row {
            spacing: 6
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                iconSize: 20
                text: "swap_horiz"
                color: Appearance.colors.colPrimary
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: ScreenshotAction.providerName
                color: Appearance.colors.colPrimary
            }
        }
        StyledToolTip { text: Translation.tr("Switch image search provider") }
    }

    ToolbarTabBar {
        id: tabBar
        tabButtonList: [
            {"icon": "activity_zone", "name": Translation.tr("Rect")},
            {"icon": "gesture", "name": Translation.tr("Circle")}
        ]
        // Ignore the transient empty tab bar while its delegates load.
        property bool ready: false
        Component.onCompleted: ready = true
        currentIndex: root.selectionMode === RegionSelection.SelectionMode.Circle ? 1 : 0
        onCurrentIndexChanged: {
            if (!ready || currentIndex < 0) return
            root.modeSelected(currentIndex === 0 ? RegionSelection.SelectionMode.RectCorners : RegionSelection.SelectionMode.Circle)
        }
    }

    IconToolbarButton {
        text: "close"
        onClicked: root.dismiss()
        StyledToolTip { text: Translation.tr("Close") }
    }
}
