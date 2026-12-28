pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

// Which of our own panels is open, and on which monitor ("" = closed).
Singleton {
    id: root
    property bool awake: false // after the startup screen; everything unfolds then
    property string launcher: ""
    property string themes: ""
    readonly property string focused: Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? ""
    readonly property var focusedScreen: Quickshell.screens.find(s => s.name === focused) ?? null
    function toggleLauncher(screen) { const open = launcher; close(); if (!open) launcher = screen || focused }
    function toggleThemes() { const open = themes; close(); if (!open) themes = focused }
    function toggleControl() { const open = GlobalStates.sidebarRightOpen; close(); GlobalStates.sidebarRightOpen = !open }
    function close() { GlobalStates.overviewOpen = false; launcher = ""; themes = ""; GlobalStates.sidebarRightOpen = false }
    // Hyprland's config is Lua, so its dispatchers are too.
    function goTo(id) { Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })") }
}
