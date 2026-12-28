import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.addons   // Addon

// Loaded once, and shows nothing by itself: a place for timers, programs,
// windows of your own (PanelWindow) and commands. Try this one with:
//     qs -p <the shell> ipc call my-addon hello
// Delete this file if Bar.qml is all you need.
Addon {
    id: root
    IpcHandler {
        target: "my-addon"
        function hello(): void { Quickshell.execDetached(["notify-send", root.opt("words")]) }
    }
}
