import qs.modules.ii.bar.weather
import qs.core
import qs.parts as Parts
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs
import qs.addons
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item { // Bar content region
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    // The same on both sides, or the island would not be in the middle.
    readonly property int besideIsland: 200
    readonly property bool hasIsland: Config.options.island.enable && Config.options.island.replaceBarMiddle
        && (Config.options.island.screens === "all" || screen === Quickshell.screens[0])
    property real useShortenedForm: (Appearance.sizes.barHellaShortenScreenWidthThreshold >= screen?.width) ? 2 : (Appearance.sizes.barShortenScreenWidthThreshold >= screen?.width) ? 1 : 0
    readonly property int centerSideModuleWidth: (useShortenedForm == 2) ? Appearance.sizes.barCenterSideModuleWidthHellaShortened : (useShortenedForm == 1) ? Appearance.sizes.barCenterSideModuleWidthShortened : Appearance.sizes.barCenterSideModuleWidth

    component VerticalBarSeparator: Rectangle {
        Layout.topMargin: Appearance.sizes.baseBarHeight / 3
        Layout.bottomMargin: Appearance.sizes.baseBarHeight / 3
        Layout.fillHeight: true
        implicitWidth: 1
        color: Appearance.colors.colOutlineVariant
    }

    // Background shadow
    Loader {
        active: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1 && Config.options.bar.floatStyleShadow
        anchors.fill: barBackground
        sourceComponent: StyledRectangularShadow {
            anchors.fill: undefined // The loader's anchors act on this, and this should not have any anchor
            target: barBackground
        }
    }
    // Background
    Rectangle {
        id: barBackground
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? (Appearance.sizes.hyprlandGapsOut) : 0 // idk why but +1 is needed
        }
        color: Config.options.bar.showBackground ? Appearance.colors.colLayer0 : "transparent"
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border
    }

    Parts.Trace {
        anchors { bottom: barBackground.bottom; horizontalCenter: parent.horizontalCenter }
        width: Math.min(900, parent.width * 0.6)
        strength: Ui.focused === root.screen?.name ? 1 : 0
        Behavior on strength { NumberAnimation { duration: Theme.slow } }
    }

    FocusedScrollMouseArea { // Left side | scroll to change brightness
        id: barLeftSideMouseArea

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
            right: middleSection.left
        }
        implicitWidth: leftSectionRowLayout.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        onScrollDown: Brightness.decreaseBrightness()
        onScrollUp: Brightness.increaseBrightness()
        onMovedAway: GlobalStates.osdBrightnessOpen = false
        onPressed: event => {
            if (event.button === Qt.LeftButton)
                GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        }

        // Visual content
        ScrollHint {
            reveal: barLeftSideMouseArea.hovered
            icon: Hyprsunset.gamma === 100 ? "light_mode" : "wb_twilight"
            tooltipText: Translation.tr("Scroll to change brightness")
            side: "left"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }

        RowLayout {
            id: leftSectionRowLayout
            anchors.fill: parent
            spacing: 0

            LeftSidebarButton { // Left sidebar button
                id: leftSidebarButton
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: Appearance.rounding.screenRounding
                colBackground: barLeftSideMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
            }

            Loader {
                active: Config.options.bar.showCodex && Config.options.policies.ai !== 0
                visible: active
                Layout.leftMargin: 8
                Layout.alignment: Qt.AlignVCenter
                sourceComponent: CodexMeter {}
            }
            Loader {
                active: Config.options.bar.showClaude && Config.options.policies.ai !== 0
                visible: active
                Layout.leftMargin: 8
                Layout.alignment: Qt.AlignVCenter
                sourceComponent: CodexMeter { provider: ClaudeUsage }
            }
            Loader {
                active: Config.options.bar.showZCode && Config.options.policies.ai !== 0
                visible: active
                Layout.leftMargin: 8
                Layout.alignment: Qt.AlignVCenter
                sourceComponent: CodexMeter { provider: ZcodeUsage }
            }

            ActiveWindow {
                Layout.leftMargin: 10 + (leftSidebarButton.visible ? 0 : Appearance.rounding.screenRounding)
                Layout.rightMargin: Appearance.rounding.screenRounding
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: Config.options.bar.showTitle && root.useShortenedForm === 0
            }
            Item { visible: !Config.options.bar.showTitle || root.useShortenedForm !== 0; Layout.fillWidth: true }

            UtilButtons { // they had no room beside the clock
                visible: Config.options.bar.verbose && root.useShortenedForm === 0
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: 24
            }
        }
    }

    Item { // Middle section: the workspaces in the very middle, as much room on either side
        id: middleSection
        readonly property int gap: Config.options.bar.gap
        readonly property int side: root.hasIsland ? root.besideIsland : Math.max(leftCenterGroup.wants, rightCenterGroup.wants)
        anchors {
            top: parent.top
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
        }
        width: middle.width + ((leftCenterGroup.visible || rightCenterGroup.visible) ? (side + gap) * 2 : 0)

        BarGroup {
            id: leftCenterGroup
            readonly property real wants: visible ? parts.implicitWidth + padding * 2 : 0
            visible: (!root.hasIsland || root.useShortenedForm === 0) && (Config.options.bar.showResources || media.visible)
            anchors { verticalCenter: parent.verticalCenter; right: middle.left; rightMargin: middleSection.gap }
            width: Math.min(wants, middleSection.side)
            padding: 12

            RowLayout {
                id: parts
                Layout.alignment: Qt.AlignVCenter
                spacing: 14
                Resources {
                    visible: Config.options.bar.showResources
                    alwaysShowAllResources: root.useShortenedForm === 2
                }
                Media {
                    id: media
                    // The island has the song already.
                    visible: Config.options.bar.showMedia && root.useShortenedForm < 2 && !(Config.options.island.enable && Config.options.island.media)
                    Layout.preferredWidth: 200
                }
            }
        }

        Item {
            id: middle
            anchors.centerIn: parent
            // Room for the island, which is a window of its own; or the workspaces.
            width: root.hasIsland ? 560 : middleCenterGroup.implicitWidth || 0
            height: parent.height
            BarGroup {
                id: middleCenterGroup
                visible: !root.hasIsland
                anchors.centerIn: parent

                Workspaces {
                    id: workspacesWidget
                    vertical: false
                    Layout.fillHeight: true
                    MouseArea {
                        // Right-click to toggle overview
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onPressed: event => {
                            if (event.button === Qt.RightButton) GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
                        }
                    }
                }
            }
        }

        MouseArea {
            id: rightCenterGroup
            readonly property real wants: visible ? about.implicitWidth + rightCenterGroupContent.padding * 2 : 0
            visible: !root.hasIsland
            anchors { verticalCenter: parent.verticalCenter; left: middle.right; leftMargin: middleSection.gap }
            width: Math.min(wants, middleSection.side)
            implicitHeight: rightCenterGroupContent.implicitHeight

            onPressed: {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }

            BarGroup {
                id: rightCenterGroupContent
                anchors.fill: parent
                padding: 12
                RowLayout {
                    id: about
                    spacing: 14
                    ClockWidget {
                        showDate: (Config.options.bar.verbose && root.useShortenedForm < 2)
                        Layout.alignment: Qt.AlignVCenter
                    }
                    BatteryIndicator {
                        visible: Config.options.bar.showBattery && root.useShortenedForm < 2 && Battery.available
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
            }
        }
    }

    FocusedScrollMouseArea { // Right side | scroll to change volume
        id: barRightSideMouseArea

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: middleSection.right
            right: parent.right
        }
        implicitWidth: rightSectionRowLayout.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        onScrollDown: Audio.decrementVolume();
        onScrollUp: Audio.incrementVolume();
        onMovedAway: GlobalStates.osdVolumeOpen = false;
        onPressed: event => {
            if (event.button === Qt.LeftButton) {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }
        }

        // Visual content
        ScrollHint {
            reveal: barRightSideMouseArea.hovered
            icon: "volume_up"
            tooltipText: Translation.tr("Scroll to change volume")
            side: "right"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
        }

        RowLayout {
            id: rightSectionRowLayout
            anchors.fill: parent
            spacing: 5
            layoutDirection: Qt.RightToLeft

            RippleButton { // Right sidebar button
                id: rightSidebarButton

                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                Layout.rightMargin: Appearance.rounding.screenRounding
                Layout.fillWidth: false

                implicitWidth: indicatorsRowLayout.implicitWidth + 10 * 2
                implicitHeight: indicatorsRowLayout.implicitHeight + 5 * 2

                buttonRadius: Appearance.rounding.full
                colBackground: barRightSideMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colRipple: Appearance.colors.colLayer1Active
                colBackgroundToggled: Appearance.colors.colSecondaryContainer
                colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                colRippleToggled: Appearance.colors.colSecondaryContainerActive
                toggled: GlobalStates.sidebarRightOpen
                property color colText: toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0

                Behavior on colText {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }

                onPressed: {
                    GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
                }

                RowLayout {
                    id: indicatorsRowLayout
                    anchors.centerIn: parent
                    property real realSpacing: 15
                    spacing: 0

                    Revealer {
                        reveal: Audio.sink?.audio?.muted ?? false
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "volume_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    Revealer {
                        reveal: Audio.source?.audio?.muted ?? false
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "mic_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    HyprlandXkbIndicator {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.rightMargin: indicatorsRowLayout.realSpacing
                        color: rightSidebarButton.colText
                    }
                    Revealer {
                        reveal: Notifications.silent || Notifications.unread > 0
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        implicitHeight: reveal ? notificationUnreadCount.implicitHeight : 0
                        implicitWidth: reveal ? notificationUnreadCount.implicitWidth : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        NotificationUnreadCount {
                            id: notificationUnreadCount
                        }
                    }
                    MaterialSymbol {
                        text: Network.materialSymbol
                        iconSize: Appearance.font.pixelSize.larger
                        color: rightSidebarButton.colText
                    }
                    MaterialSymbol {
                        Layout.leftMargin: indicatorsRowLayout.realSpacing
                        visible: BluetoothStatus.available
                        text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
                        iconSize: Appearance.font.pixelSize.larger
                        color: rightSidebarButton.colText
                    }
                }
            }

            SysTray {
                visible: Config.options.bar.showTray && root.useShortenedForm === 0
                Layout.leftMargin: 10
                Layout.fillWidth: false
                Layout.fillHeight: true
                invertSide: Config?.options.bar.bottom
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            InBar { Layout.leftMargin: 14; Layout.rightMargin: 14; screen: root.screen }

            // Weather
            Loader {
                Layout.leftMargin: 4
                active: Config.options.bar.weather.enable

                sourceComponent: BarGroup {
                    padding: 12
                    WeatherBar {}
                }
            }
        }
    }
}
