pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.core

// Same output preference as Den. These are mode and target rates, never an
// estimate of how fast an application is drawing.
Singleton {
    id: root
    property int applied: 0
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/furarchy/game-hud.conf"
        printErrors: false; watchChanges: true
        onFileChanged: reload()
        onLoaded: root.applied = Number(text().match(/^fps_limit=(\d+)$/m)?.[1] ?? 0)
        onLoadFailed: root.applied = 0
    }
    readonly property var monitor: (Hyprland.monitors.values.find(m => m.name === Settings.o.gameMonitor.trim())
        ?? Hyprland.focusedMonitor ?? Hyprland.monitors.values[0])?.lastIpcObject ?? null
    readonly property real hz: monitor?.refreshRate ?? 0
    readonly property string rate: hz > 0 ? monitor.name + "  " + hz.toFixed(2) + " Hz" + (monitor.vrr ? "  VRR" : "") : "No display data"
    readonly property string limit: {
        const mode = Settings.o.gameCap
        if (mode === "off") return "No cap"
        if (Settings.o.gameThermal && Motion.game && !Settings.o.gameScope && applied > 0) return applied + " FPS · thermal"
        if (mode === "custom") return Settings.o.gameFps + " FPS cap"
        if (!hz) return "Waiting for display"
        const target = mode === "half" ? hz / 2 : mode === "vrr" ? hz - 3 : hz
        return Math.max(1, Math.round(target)) + " FPS cap"
    }
}
