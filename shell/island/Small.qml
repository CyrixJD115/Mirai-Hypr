import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.core
import qs.parts
import qs.services as II
import qs.modules.common.widgets

// The closed island.
Row {
    id: root
    required property var island
    readonly property bool acting: island.cfg.activities
    readonly property bool timer: acting && II.TimerService.pomodoroRunning
    readonly property bool watch: acting && II.TimerService.stopwatchRunning
    readonly property bool busy: Live.hasSong || Live.power || (acting && (Paw.filming || Paw.left > 0)) || timer || watch || tasks.length > 0 || Live.listening || Live.writing || II.SongRec.running
    readonly property var tasks: acting ? Live.tasks : []
    spacing: 14
    height: 32

    component Part: Row { height: 32; spacing: 8 }
    component Words: Label { height: 32; color: Theme.fg; font.pixelSize: 12; track: 0.4 }
    component Sign: MaterialSymbol { height: 32; verticalAlignment: Text.AlignVCenter; iconSize: 17; fill: 1; color: Theme.neon }

    Part { // workspaces
        id: places
        visible: root.island.inBar && root.island.cfg.workspaces
        spacing: 6
        readonly property int here: Hyprland.monitorFor(root.island.modelData)?.activeWorkspace?.id ?? 1
        readonly property var used: Hyprland.workspaces.values.map(w => w.id)
        Repeater {
            model: Math.min(10, Math.max(5, places.here, ...places.used.filter(i => i > 0)))
            Item {
                required property int index
                readonly property bool on: places.here === index + 1
                width: on ? 22 : 8; height: 32
                Behavior on width { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack } }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 8; radius: 4
                    color: parent.on ? Theme.neon : places.used.includes(parent.index + 1) ? Theme.dim : Qt.alpha(Theme.steel, 0.7)
                    Behavior on color { ColorAnimation { duration: Theme.slow } }
                }
                MouseArea { anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: Ui.goTo(parent.index + 1) }
            }
        }
    }
    Part {
        visible: root.acting && Paw.left > 0
        Sign { text: "timer"; color: Theme.rose }
        Words { text: "In " + Paw.left; color: Theme.rose }
    }
    Part {
        visible: root.acting && Paw.filming
        readonly property bool rolls: !Paw.paused && !Paw.finishing
        Rectangle { visible: parent.rolls; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 5; color: Theme.rose; opacity: 0.625 + 0.375 * Math.cos(blink.t * Math.PI / 0.7); Pulse { id: blink; wanted: Paw.filming && !Paw.paused && !Paw.finishing } }
        Sign { visible: Paw.paused && !Paw.finishing; text: "pause"; color: Theme.dim }
        Ring { visible: Paw.finishing; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; thickness: 3; value: Paw.done }
        Words { text: Paw.finishing ? "Making the film" : Live.span(Paw.seconds); color: parent.rolls ? Theme.rose : Theme.dim }
    }
    Part {
        visible: Live.listening || Live.writing
        Sign { text: Live.writing ? "edit_note" : "mic"; color: Live.writing ? Theme.neon : Theme.rose; opacity: Live.listening ? 0.675 + 0.325 * Math.cos(breath.t * Math.PI / 0.6) : 1; Pulse { id: breath; wanted: Live.listening } }
        Words { text: Live.writing ? "Writing" : "Listening"; color: Live.writing ? Theme.fg : Theme.rose }
    }
    Part {
        visible: II.SongRec.running
        Sign { text: "graphic_eq" }
        Words { text: II.SongRec.monitorSourceString === "input" ? "Matching mic" : "Matching audio"; color: Theme.neon }
    }
    Part {
        visible: root.timer
        Sign { text: II.TimerService.pomodoroBreak ? "coffee" : "timer" }
        Words { text: Live.span(II.TimerService.pomodoroSecondsLeft) }
    }
    Part {
        visible: root.watch
        Sign { text: "avg_pace" }
        Words { text: Live.span(II.TimerService.stopwatchTime / 100) }
    }
    Part {
        visible: root.tasks.length > 0
        readonly property var t: root.tasks[root.tasks.length - 1] ?? null
        Ring { visible: (parent.t?.at ?? -1) >= 0; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; thickness: 3; value: (parent.t?.at ?? 0) / 100 }
        Sign { visible: (parent.t?.at ?? -1) < 0; text: "progress_activity"; rotation: 327 * turning.t % 360; Pulse { id: turning; wanted: root.tasks.length > 0 } }
        Words { text: (parent.t?.title ?? "") + (root.tasks.length > 1 ? "  +" + (root.tasks.length - 1) : ""); width: Math.min(implicitWidth, 200) }
        Words { visible: (parent.t?.at ?? -1) >= 0; text: Math.round(parent.t?.at ?? 0) + "%"; color: Theme.neon }
    }
    Part {
        visible: Live.hasSong
        ClippingRectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 22; height: 22; radius: 11; color: Qt.alpha(Theme.steel, 0.6)
            Image { anchors.fill: parent; source: Live.player?.trackArtUrl ?? ""; sourceSize: Qt.size(66, 66); fillMode: Image.PreserveAspectCrop; asynchronous: true }
            // Turns in step with the bars: an animation of its own would draw every frame of every screen.
            id: disc
            readonly property bool turning: Live.playing && Settings.o.motion
            Connections { target: Live; enabled: disc.turning; function onBarsChanged() { disc.rotation = (disc.rotation + 2) % 360 } }
            Timer { interval: 60; repeat: true; running: disc.turning && Live.hasSong && !Live.bars.length; onTriggered: disc.rotation = (disc.rotation + 3) % 360 }
        }
        Words { text: Live.player?.trackTitle || "Playing"; width: Math.min(implicitWidth, 170) }
        Bars { visible: Live.bars.length > 0 && !root.island.tucked; anchors.verticalCenter: parent.verticalCenter; height: 18 }
    }
    Part {
        visible: Live.power
        Sign { text: II.Battery.isPluggedIn ? "bolt" : "power_off"; color: II.Battery.isPluggedIn ? Theme.mint : Theme.dim }
        Words { text: II.Battery.isPluggedIn ? "Charging" : "On battery"; color: II.Battery.isPluggedIn ? Theme.mint : Theme.fg }
    }
    Part {
        visible: root.island.inBar
        Words { text: Clock.hour + ":" + Clock.minute; font.pixelSize: 14; color: Theme.neon }
        Words { text: Qt.formatDate(Clock.now, "ddd d MMM"); color: Theme.dim; font.pixelSize: 11 }
    }
    Part {
        visible: root.island.inBar && II.Battery.available
        spacing: 4
        Sign { text: II.Battery.isPluggedIn ? "bolt" : "battery_android_full"; color: II.Battery.isLowAndNotCharging ? Theme.rose : Theme.dim; iconSize: 15 }
        Words { text: Math.round(II.Battery.percentage * 100) + "%"; font.pixelSize: 11; color: II.Battery.isLowAndNotCharging ? Theme.rose : Theme.dim }
    }
}
