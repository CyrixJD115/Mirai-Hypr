pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.modules.ii.sidebarRight.calendar
import qs.modules.ii.sidebarRight.todo
import qs.modules.ii.sidebarRight.pomodoro
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1
    clip: true
    implicitHeight: collapsed ? collapsedBottomWidgetGroupRow.implicitHeight : 350
    readonly property int selectedTab: Math.max(0, Math.min(tabs.length - 1, Persistent.states.sidebar.bottomGroup.tab))
    property int previousIndex
    Component.onCompleted: previousIndex = selectedTab
    readonly property bool collapsed: Persistent.states.sidebar.bottomGroup.collapsed
    readonly property var tabs: [
        {
            "name": Translation.tr("Calendar"),
            "icon": "calendar_month",
            "widget": "calendar/CalendarWidget.qml"
        },
        {
            "name": Translation.tr("To Do"),
            "icon": "done_outline",
            "widget": "todo/TodoWidget.qml"
        },
        {
            "name": Translation.tr("Timer"),
            "icon": "schedule",
            "widget": "pomodoro/PomodoroWidget.qml"
        },
    ]

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
        }
    }

    function setCollapsed(state) {
        Persistent.states.sidebar.bottomGroup.collapsed = state;
        if (collapsed) {
            bottomWidgetGroupRow.opacity = 0;
        } else {
            collapsedBottomWidgetGroupRow.opacity = 0;
        }
        collapseCleanFadeTimer.start();
    }

    Timer {
        id: collapseCleanFadeTimer
        interval: Appearance.animation.elementMove.duration / 2
        repeat: false
        onTriggered: {
            if (collapsed)
                collapsedBottomWidgetGroupRow.opacity = 1;
            else
                bottomWidgetGroupRow.opacity = 1;
        }
    }

    Keys.onPressed: event => {
        if ((event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) && event.modifiers === Qt.ControlModifier) {
            if (event.key === Qt.Key_PageDown) {
                Persistent.states.sidebar.bottomGroup.tab = Math.min(root.selectedTab + 1, root.tabs.length - 1);
            } else if (event.key === Qt.Key_PageUp) {
                Persistent.states.sidebar.bottomGroup.tab = Math.max(root.selectedTab - 1, 0);
            }
            event.accepted = true;
        }
    }

    // Collapsed summary
    RowLayout {
        id: collapsedBottomWidgetGroupRow
        opacity: collapsed ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation {
                id: collapsedBottomWidgetGroupRowFade
                duration: Appearance.animation.elementMove.duration / 2
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
            }
        }

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 12

        CalendarHeaderButton {
            Layout.margins: 10
            Layout.rightMargin: 0
            forceCircle: true
            downAction: () => {
                root.setCollapsed(false);
            }
            contentItem: MaterialSymbol {
                text: "keyboard_arrow_up"
                iconSize: Appearance.font.pixelSize.larger
                horizontalAlignment: Text.AlignHCenter
                color: Appearance.colors.colOnLayer1
            }
        }

        StyledText {
            property int remainingTasks: Todo.list.filter(task => !task.done).length
            Layout.margins: 10
            Layout.leftMargin: 0
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: Translation.tr("%1   •   %2 tasks").arg(DateTime.collapsedCalendarFormat).arg(remainingTasks)
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
    }

    // Expanded tools
    RowLayout {
        id: bottomWidgetGroupRow

        opacity: collapsed ? 0 : 1
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation {
                id: bottomWidgetGroupRowFade
                duration: Appearance.animation.elementMove.duration / 2
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
            }
        }

        anchors.fill: parent
        anchors.margins: 9
        spacing: 12

        Item {
            Layout.fillHeight: true
            implicitWidth: 74

            Column {
                id: tabBar
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: 6
                readonly property int tileHeight: 58

                Repeater {
                    model: root.tabs
                    RippleButton {
                        id: tab
                        required property int index
                        required property var modelData
                        width: tabBar.width
                        padding: 4
                        topPadding: 8
                        height: tabBar.tileHeight
                        toggled: root.selectedTab === index
                        Accessible.name: modelData.name
                        colBackground: Appearance.colors.colLayer2
                        colBackgroundToggled: Qt.alpha(Appearance.colors.colPrimary, 0.12)
                        colBackgroundToggledHover: Qt.alpha(Appearance.colors.colPrimary, 0.19)
                        colRippleToggled: Qt.alpha(Appearance.colors.colPrimary, 0.25)
                        onPressed: Persistent.states.sidebar.bottomGroup.tab = index
                        contentItem: Column {
                            spacing: 3
                            MaterialSymbol {
                                anchors.horizontalCenter: parent.horizontalCenter
                                iconSize: 23
                                text: tab.modelData.icon
                                fill: tab.toggled ? 1 : 0
                                color: tab.toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                text: tab.modelData.name
                                color: tab.toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            Rectangle {
                y: tabBar.y + root.selectedTab * (tabBar.tileHeight + tabBar.spacing)
                width: parent.width
                height: tabBar.tileHeight
                radius: Appearance.rounding.small
                color: "transparent"
                border.color: Qt.alpha(Appearance.colors.colPrimary, 0.55)
                Behavior on y {
                    NumberAnimation {
                        duration: Appearance.animationCurves.expressiveFastSpatialDuration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
                    }
                }
            }

            // Collapse button
            CalendarHeaderButton {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                forceCircle: true
                downAction: () => {
                    root.setCollapsed(true);
                }
                contentItem: MaterialSymbol {
                    text: "keyboard_arrow_down"
                    iconSize: Appearance.font.pixelSize.larger
                    horizontalAlignment: Text.AlignHCenter
                    color: Appearance.colors.colOnLayer1
                }
            }
        }

        // Content area
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Loader {
                id: tabStack
                anchors.fill: parent
                // Skip the initial page when starting collapsed, but keep
                // drafts and the current month when folding it back up.
                active: !root.collapsed
                onLoaded: active = true
                focus: !root.collapsed
                anchors.bottomMargin: -anchors.topMargin

                source: root.tabs[root.selectedTab].widget
                Behavior on source {
                    enabled: tabStack.status === Loader.Ready
                    animation: TabSwitchAnim {
                        down: root.selectedTab > root.previousIndex
                    }
                }
            }
        }
    }

    component TabSwitchAnim: SequentialAnimation {
        id: switchAnim
        property bool down: false
        ParallelAnimation {
            PropertyAnimation {
                target: tabStack
                properties: "opacity"
                to: 0
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
            PropertyAnimation {
                target: tabStack.anchors
                properties: "topMargin"
                to: 10 * (switchAnim.down ? -1 : 1)
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
        }
        PropertyAction {
            target: tabStack
            property: "source"
        } // The source change happens here
        ParallelAnimation {
            PropertyAnimation {
                target: tabStack.anchors
                properties: "topMargin"
                from: 10 * -(switchAnim.down ? -1 : 1)
                to: 0
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
            }
            PropertyAnimation {
                target: tabStack
                properties: "opacity"
                to: 1
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
            }
        }
        ScriptAction {
            script: {
                root.previousIndex = root.selectedTab;
            }
        }
    }
}
