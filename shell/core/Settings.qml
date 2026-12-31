pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// ~/.config/furarchy/hypr-shell.json: created with defaults, reloads on save.
// The sidebars and widgets have their own file, ~/.config/furarchy/shell/config.json.
Singleton {
    readonly property alias o: data
    readonly property alias loaded: file.loaded
    // Coalesce a gesture into one write. Otherwise FileView can read its
    // previous write back between changes and silently revert the next value.
    Timer { id: save; interval: 40; onTriggered: file.writeAdapter() }
    FileView {
        id: file
        readonly property string config: Quickshell.env("XDG_CONFIG_HOME") || ""
        path: (config.startsWith("/") ? config : Quickshell.env("HOME") + "/.config") + "/furarchy/hypr-shell.json"
        watchChanges: true
        printErrors: false
        onFileChanged: if (!save.running) reload()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter() }
        onAdapterUpdated: save.restart()
        JsonAdapter {
            id: data
            property string theme: "mirai"
            property var themeWallpapers: ({})      // pack ID to chosen background filename
            property string wallpaper: ""          // an image path; empty uses the theme's own
            property var screens: ({})             // a wallpaper of its own, by screen name
            property var addons: ({})              // by name: { on, set }
            property int idleLock: 0               // minutes; 0 is never
            property int idleScreen: 0
            property int idleSleep: 0
            property bool lockSleep: false
            property bool lockColors: false
            property bool clock24: true
            property bool motion: true             // panel animations
            property bool ambient: true            // wallpaper glow and effect
            property bool ambientBehindWindows: false // keep it moving on workspaces with windows
            property int ambientFps: 24
            property bool parallax: true
            property bool launcherGrid: false
            property bool sounds: true
            property string soundSet: "drone"      // servo, or a pack
            property real soundVolume: 0.5
            property real soundVolumeWindows: 1
            property real soundVolumePanels: 1
            property real soundVolumeMenus: 1
            property real soundVolumeButtons: 1
            property real soundVolumeHover: 1
            property real soundVolumeLogin: 1
            property real soundVolumeAlerts: 1
            property bool soundsWindows: true
            property bool soundsPanels: true
            property bool soundsMenus: true
            property bool soundsButtons: true
            property bool soundsHover: false
            property bool soundsLogin: true
            property bool soundsAlerts: true
            property bool soundsGames: true        // quiet in games
            property bool ambience: false          // a drone that lives with the computer
            property string ambienceSet: ""        // empty: from the same set as the sounds
            property real ambienceVolume: 0.5
            property real ambienceLow: 1           // each layer of it
            property real ambienceMid: 0.8
            property real ambienceHigh: 0.8
            property bool gameMode: false
            property string gameProfile: "system"
            property string gameBattery: "same"
            property bool gameEffects: true
            property bool gameHide: false
            property bool gameWindowed: false
            property string gameApps: ""
            property string gameIgnore: ""
            property string gameMonitor: ""
            property string gameHud: "off"
            property string gameCap: "off"
            property int gameFps: 60
            property bool gameThermal: false
            property var gameCurve: [[55, 100], [75, 100], [85, 75], [95, 50]]
            property bool gameScope: false
            property bool gamePrime: false
            property bool gameFeral: false
            property bool ambienceLive: false      // its layers follow what goes on
            property string ambienceOthers: "softer" // silent, same: beside music, films and calls
            property bool ambienceGames: true      // quiet in games
            property string startup: "full"        // short, none
            property bool startupParts: true
            property string voice: "auto"          // off, espeak, piper
            property string voiceWords: "Good {part}. It is {time}. {weather}. {battery}."
            property string voiceName: ""          // a voice of espeak-ng, or a model file of piper
            property real voiceSpeed: 1
            // The look. core/Style.qml makes what is drawn of all this.
            property bool hologram: true           // before the scale: on or off. Den keeps it in step
            property real holoStyle: -1            // 0 modern, 100 futuristic; -1: as `hologram` says
            property real styleShape: -1           // a part of the look at a place of its own
            property real styleLight: -1
            property real styleGrid: -1
            property real styleGlass: -1
            property real styleMotion: -1
            property real styleType: -1
            property bool holoDots: true           // fine grid inside
            property string holoFrame: "fine"      // heavy, ticks
            property real holoLine: 1              // how bright the lines are
            property real holoGlow: 1
            property string holoReveal: "auto"     // unfold, scan, sweep, fade
            property int holoDuration: 520         // opening in ms, closing takes half. The scale shortens it
            property int motionFps: 30             // everything drawn that moves
            property int fpsLimit: 240             // cap before the load curve
            property int panelFps: 240             // 240: every frame of the screen
            property int barsFps: 24
            property int appFps: 60                // Den's own windows
            property bool tuner: true              // less movement while the computer is busy
            property string tunerWatch: "cpu"      // core, heat
            property real tunerRise: 2             // seconds
            property real tunerFall: 6
            property int tunerDetail: 50
            property int tunerFloor: 5
            property bool tunerSteps: false
            property int tunerBand: 5
            property int tunerStill: 0
            property real tunerEvery: 1
            property var tunerCurve: [[0, 100], [40, 100], [70, 50], [90, 20], [100, 10]]
            property string tunerWidgets: "shared"     // own, never
            property var tunerCurveWidgets: [[0, 100], [40, 100], [70, 50], [90, 20], [100, 10]]
            property string tunerPanels: "shared"      // own, never
            property var tunerCurvePanels: [[0, 100], [40, 100], [70, 50], [90, 20], [100, 10]]
            property string tunerWallpaper: "shared"   // own, never
            property var tunerCurveWallpaper: [[0, 100], [40, 100], [70, 50], [90, 20], [100, 10]]
            property string tunerWindows: "shared"     // own, never
            property var tunerCurveWindows: [[0, 100], [40, 100], [70, 50], [90, 20], [100, 10]]
            property string tunerBars: "shared"        // own, never
            property var tunerCurveBars: [[0, 100], [40, 100], [70, 50], [90, 20], [100, 10]]
            property string tunerApps: "shared"        // own, never
            property var tunerCurveApps: [[0, 100], [40, 100], [70, 50], [90, 20], [100, 10]]
            property real motionSpeed: 1
            property string motionBehind: "still"  // full, slow, still
            property string motionBattery: "slow"  // same, slow, still
            property bool motionGames: true        // rest while a game fills the screen
            property real readingsEvery: 1         // seconds
            property string terminal: "kitty"
        }
    }
}
