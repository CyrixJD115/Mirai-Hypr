pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs
import qs.core as Core
import qs.modules.common
import qs.widgets as W

Singleton {
    id: root
    
    signal requestCenter(string identifier)

    readonly property list<var> availableWidgets: [
        { identifier: "crosshair", materialSymbol: "point_scan" },
        { identifier: "fpsLimiter", materialSymbol: "animation" },
        { identifier: "floatingImage", materialSymbol: "imagesmode" },
        { identifier: "notes", materialSymbol: "note_stack" },
    ]
    
    readonly property bool hasPinnedWidgets: root.pinnedWidgetIdentifiers.length > 0 || W.Widgets.list.some(w => w.screen === "gamebar" && w.pin && !w.away)

    // Taking pictures: the bar gets out of the picture first.
    property bool whole: false
    function shoot(all) { whole = all; GlobalStates.overlayOpen = false; later.restart() }
    function record() { if (Core.Live.recordingSince) Core.Live.stopRecording(); else Quickshell.execDetached([Directories.recordScriptPath, "--fullscreen", "--sound"]) }
    function recordPart() { GlobalStates.overlayOpen = false; Quickshell.execDetached(["qs", "-p", Quickshell.shellPath(""), "ipc", "call", "region", "recordWithSound"]) }
    Timer { id: later; interval: Math.max(350, Core.Motion.panelMs / 2 + 90); onTriggered: { if (root.whole) Quickshell.execDetached(["sh", "-c", "grim - | wl-copy"]); else GlobalStates.regionSelectorOpen = true } }
    // One of end-4's tools, over the game or not.
    function over(id) { return Persistent.states.overlay.open.includes(id) && Persistent.states.overlay[id].pinned }
    function setOver(id, on) {
        if (on && !Persistent.states.overlay.open.includes(id)) Persistent.states.overlay.open.push(id)
        Persistent.states.overlay[id].pinned = on
        if (!on) pin(id, false)
    }

    property list<string> pinnedWidgetIdentifiers: []
    property list<var> clickableWidgets: []

    function pin(identifier: string, pin = true) {
        if (pin) {
            if (!root.pinnedWidgetIdentifiers.includes(identifier)) {
                root.pinnedWidgetIdentifiers.push(identifier)
            }
        } else {
            root.pinnedWidgetIdentifiers = root.pinnedWidgetIdentifiers.filter(id => id !== identifier)
        }
    }

    function registerClickableWidget(widget: var, clickable = true) {
        if (clickable) {
            if (!root.clickableWidgets.includes(widget)) {
                root.clickableWidgets.push(widget)
            }
        } else {
            root.clickableWidgets = root.clickableWidgets.filter(w => w !== widget)
        }
    }
}
