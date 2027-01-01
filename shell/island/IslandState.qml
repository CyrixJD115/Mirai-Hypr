pragma Singleton
import QtQuick
import Quickshell
import qs
import qs.core
import qs.services
import qs.modules.common
import qs.modules.common.utils

// One search session owns the keyboard, even on a desktop with several islands.
Singleton {
    id: root
    property string monitor: ""
    property bool expanded: false
    property string page: "home"
    readonly property string desktop: Config.options.overview.enable ? "workspaces" : "home"
    readonly property var prefix: Config.options.search.prefix
    readonly property bool open: GlobalStates.overviewOpen
    readonly property string query: LauncherSearch.query
    readonly property bool emojis: !!prefix.emojis && query.startsWith(prefix.emojis)
    readonly property bool clipboard: !!prefix.clipboard && query.startsWith(prefix.clipboard)
    readonly property string tab: emojis ? "emoji" : clipboard ? "clipboard" : query ? "search" : page
    signal refocus()
    // Where the pill on each screen is, by its name. Its window is far larger than what is seen of it.
    readonly property var pills: ({})

    function show(where, large, screen = "") {
        if (GlobalStates.screenLocked) return
        if (!monitor) {
            if (!GlobalStates.overviewOpen) Ui.close()
            GlobalStates.sidebarLeftOpen = false
            monitor = Config.options.island.enable && Config.options.island.screens === "main"
                    ? Quickshell.screens[0].name : (screen || Ui.focused)
        }
        expanded = large
        select(where)
        GlobalStates.overviewOpen = true
    }

    function select(where) {
        const input = where === "emoji" || where === "clipboard"
        page = input ? "home" : where
        LauncherSearch.query = input ? (where === "emoji" ? prefix.emojis : prefix.clipboard) : ""
        if (where === "clipboard") Cliphist.refresh()
        if (!input && where !== "home") expanded = true
        refocus()
    }

    function cycle() {
        if (!open) show("home", false)
        else if (!expanded) expanded = true
        else close()
    }

    function toggle(where) {
        if (open && tab === where) close()
        else show(where, true)
    }
    function close() { GlobalStates.overviewOpen = false }

    Component.onCompleted: if (open && !monitor) show(desktop, true)
    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() {
            // The bar also opens the overview directly.
            if (GlobalStates.overviewOpen) {
                if (!root.monitor) root.show(root.desktop, true)
            } else {
                root.monitor = ""
                LauncherSearch.query = ""
            }
        }
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) root.close() }
        function onSidebarRightOpenChanged() { if (GlobalStates.sidebarRightOpen) root.close() }
        function onSidebarLeftOpenChanged() { if (GlobalStates.sidebarLeftOpen) root.close() }
        function onRegionSelectorOpenChanged() { if (GlobalStates.regionSelectorOpen) root.close() }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.open && !Quickshell.screens.some(s => s.name === root.monitor)) root.close()
        }
    }
    Connections {
        target: Config.options.island
        function onScreensChanged() { root.close() }
        function onEnableChanged() { root.close() }
    }

    // Wait until the island is clear of the capture. This timer outlives its page.
    function capture(action) {
        close()
        captureDelay.action = action
        captureDelay.restart()
    }
    Timer {
        id: captureDelay
        property string action
        interval: Math.max(Theme.slow, Motion.panelMs / 2) + 60
        onTriggered: {
            if (root.open || GlobalStates.screenLocked || GlobalStates.regionSelectorOpen) return
            ScreenshotAction.regionRequested(action)
        }
    }
}
