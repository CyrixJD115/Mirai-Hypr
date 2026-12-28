pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// The one clock that everything drawn moves by. Full when it is seen, slower
// on battery, none in games: as set in Den, under Movement. How often each
// kind of thing may draw is set under Performance, and `den watch` lowers it
// by a curve while the computer is busy.
Singleton {
    id: root
    property int eyes: 0   // how many moving things can be seen
    property bool game: false // Den says when one fills the screen
    property int turn: 0
    signal beat(int turn, real seconds)
    readonly property var o: Settings.o
    readonly property int panelMs: o.motion && panelFps > 0 ? Math.max(120, Math.min(1200, o.holoDuration)) : 0
    readonly property bool resting: game && o.motionGames
    readonly property bool low: Sys.hasBattery && !Sys.charging && o.motionBattery !== "same"
    readonly property bool paused: resting || (low && o.motionBattery === "still")
    readonly property bool allowed: o.motion && !paused && fps > 0
    readonly property real fps: rate("Widgets", o.motionFps)
    readonly property real panelFps: rate("Panels", o.panelFps)
    readonly property real wallFps: rate("Wallpaper", o.ambientFps)
    readonly property bool wallAllowed: !paused && wallFps > 0

    // What the tuner says: per cent of the full rate, by the name of the part.
    property var tuned: ({})
    readonly property bool plain: o.tuner && o.tunerPanels !== "never" && (tuned.plain ?? false) // no fine detail
    readonly property real refresh: tuned.refresh || 60
    function level(part) {
        if (!o.tuner || o["tuner" + part] === "never") return 100
        return tuned.levels?.[part] ?? 100
    }
    function rate(part, full) {
        const percent = level(part)
        if (percent <= 0) return 0
        const most = Math.min(refresh, o.fpsLimit, low && part !== "Panels" ? full / 2 : full)
        return Math.max(1, Math.min(most, o.tunerFloor), most * percent / 100)
    }
    FileView {
        id: said
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/furarchy/tuner.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.tuned = JSON.parse(text()); later.stop() } catch (e) { later.start() } }
        onLoadFailed: later.start()
    }
    Timer { id: later; interval: 3000; onTriggered: said.reload() }
    FrameClock {
        fps: root.fps
        running: root.eyes > 0 && root.allowed && !GlobalStates.screenLocked
        onFrame: seconds => { root.turn++; root.beat(root.turn, seconds * root.o.motionSpeed) }
    }
}
