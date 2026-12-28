import qs
import qs.core as Core
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.menu
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    // Keep rendering the fold, but relinquish focus and the input region
    // immediately. Reopening cancels the pending teardown.
    property bool present: false
    Component.onCompleted: present = GlobalStates.overlayOpen
    Connections {
        target: GlobalStates
        function onOverlayOpenChanged() {
            if (GlobalStates.overlayOpen) {
                release.stop()
                root.present = true
            } else if (Core.Settings.o.motion) release.restart()
            else root.present = false
        }
    }
    Timer {
        id: release
        interval: Core.Motion.panelMs / 2 + 50
        onTriggered: if (!GlobalStates.overlayOpen) root.present = false
    }
    property Component regionComponent: Component {
        Region {}
    }
    
    Loader {
        id: overlayLoader
        active: root.present || OverlayContext.hasPinnedWidgets
        sourceComponent: PanelWindow {
            id: overlayWindow
            Component.onCompleted: if (GlobalStates.overlayOpen) delayedGrabTimer.restart()
            // A menu is a window of its own, and wants the clicks for itself.
            readonly property bool menu: Menus.rows.length > 0 || Menus.sheet !== ""
            onMenuChanged: if (menu) grab.active = false; else delayedGrabTimer.restart()
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:overlay"
            WlrLayershell.layer: WlrLayer.Overlay
            // Use OnDemand for pinned widgets to allow focus switching with mouse clicks
            WlrLayershell.keyboardFocus: GlobalStates.overlayOpen && !overlayWindow.menu ? WlrKeyboardFocus.Exclusive : (OverlayContext.clickableWidgets.length > 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)
            visible: true
            color: "transparent"

            mask: Region {
                item: GlobalStates.overlayOpen ? overlayContent : null
                readonly property var tools: OverlayContext.clickableWidgets.map(widget => regionComponent.createObject(this, { item: widget }))
                regions: [...tools, ...overlayContent.pins]
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            HyprlandFocusGrab {
                id: grab
                windows: [overlayWindow]
                active: false
                onCleared: () => {
                    if (!active) GlobalStates.overlayOpen = false;
                }
            }

            Connections {
                target: GlobalStates
                function onOverlayOpenChanged() {
                    if (!GlobalStates.overlayOpen) { Menus.close(); grab.active = false }
                    else delayedGrabTimer.restart();
                }
            }

            Timer {
                id: delayedGrabTimer
                interval: Appearance.animation.elementMoveFast.duration
                onTriggered: {
                    grab.active = GlobalStates.overlayOpen && !overlayWindow.menu;
                }
            }

            OverlayContent {
                id: overlayContent
                present: root.present
                screenName: overlayWindow.screen?.name ?? ""
                anchors.fill: parent
            }
        }
    }

    IpcHandler {
        target: "overlay"

        function toggle(): void {
            GlobalStates.overlayOpen = !GlobalStates.overlayOpen;
        }
    }

    GlobalShortcut {
        name: "overlayToggle"
        description: "Toggles overlay on press"

        onPressed: {
            GlobalStates.overlayOpen = !GlobalStates.overlayOpen;
        }
    }
}
