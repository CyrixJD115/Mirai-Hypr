import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs
import qs.services
import qs.core as Core
import qs.widgets as W
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas

Item {
    id: root
    focus: true
    readonly property bool usePasswordChars: true
    property string screenName: ""
    required property bool present
    readonly property alias pins: widgets.pins

    Keys.onPressed: (event) => { // Esc to close
        if (event.key === Qt.Key_Escape) {
            if (widgets.browsing) widgets.browsing = false
            else GlobalStates.overlayOpen = false;
        } else if (compact && [Qt.Key_Left, Qt.Key_Backtab, Qt.Key_PageUp].includes(event.key)) panel.item?.go(-1)
        else if (!compact && event.key === Qt.Key_Left) taskbar.step(-1)
        else if (!compact && event.key === Qt.Key_Right) taskbar.step(1)
        else if (compact && [Qt.Key_Right, Qt.Key_Tab, Qt.Key_PageDown].includes(event.key)) panel.item?.go(1)
    }
    readonly property bool compact: Config.options.overlay.compact

    property real initScale: Core.Settings.o.motion && Core.Style.reveal === "fade" && Config.options.overlay.openingZoomAnimation ? 1.08 : 1
    scale: initScale
    Component.onCompleted: {
        scale = 1
    }
    Behavior on scale {
        animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Appearance.colors.colScrim
        visible: Config.options.overlay.darkenScreen && opacity > 0
        opacity: GlobalStates.overlayOpen ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Core.Theme.fast }
        }
    }

    WidgetCanvas {
        anchors.fill: parent
        onClicked: GlobalStates.overlayOpen = false

        W.Layer { // the same widgets as on the desktop, on a screen of their own
            id: widgets
            z: browsing ? 6 : 0
            onBrowsingChanged: if (!browsing && GlobalStates.overlayOpen) root.forceActiveFocus()
            anchors.fill: parent
            gamebar: true; screenName: "gamebar"; menuScreen: root.screenName
            barOpen: GlobalStates.overlayOpen
            compact: root.compact
            Component.onCompleted: Core.Readings.pinned++
            Component.onDestruction: Core.Readings.pinned--
        }

        OverlayTaskbar {
            id: taskbar
            visible: !gone && !root.compact
            onTidy: widgets.tidy()
            onMore: from => { const p = from.mapToItem(widgets, 0, from.height + 6); widgets.offer(p.x, p.y) }
            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.top
                topMargin: 50
            }
        }

        Loader {
            id: panel
            active: root.compact && root.present
            z: 5
            anchors { top: parent.top; topMargin: 50; horizontalCenter: parent.horizontalCenter }
            sourceComponent: CompactBar { screenName: root.screenName; limit: root.height - 110 }
        }

        Repeater {
            model: ScriptModel {
                values: Persistent.states.overlay.open.map(identifier => {
                    return OverlayContext.availableWidgets.find(w => w.identifier === identifier);
                }).filter(w => w && (!root.compact || Persistent.states.overlay[w.identifier].pinned))
                objectProp: "identifier"
            }
            delegate: OverlayWidgetDelegateChooser {
                
            }
        }
    }
}
