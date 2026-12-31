import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.core
import qs.parts
import qs.services as II
import qs.modules.common.widgets

// The opened island: the song, timers, and how the computer is doing.
Column {
    id: root
    spacing: 18
    property bool compact: false
    readonly property var p: Live.player
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { Sys.sample(); if (root.p?.isPlaying) root.p.positionChanged() } }

    Loader {
        active: !root.compact && !!root.p
        visible: active
        width: root.width
        sourceComponent: Row {
            spacing: 18
            ClippingRectangle {
                width: 92; height: 92; radius: 18; color: Qt.alpha(Theme.steel, 0.35)
                Image { anchors.fill: parent; source: root.p?.trackArtUrl ?? ""; sourceSize: Qt.size(184, 184); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                MaterialSymbol { anchors.centerIn: parent; visible: !root.p?.trackArtUrl; text: "music_note"; iconSize: 34; color: Theme.dim }
            }
            Column {
                width: root.width - 110
                Label { width: parent.width; text: root.p?.trackTitle || "Unknown"; color: Theme.fg; font.pixelSize: 16; track: 0 }
                Label { width: parent.width; text: root.p?.trackArtist || root.p?.identity || ""; font.pixelSize: 12; track: 0; topPadding: 3 }
                Item {
                    width: parent.width; height: 40
                    PlaybackControls { anchors.verticalCenter: parent.verticalCenter }
                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 20
                        Label {
                            visible: (root.p?.length ?? 0) > 0
                            height: 30; track: 0
                            text: Live.span(root.p?.position ?? 0) + " / " + Live.span(root.p?.length ?? 0)
                        }
                        Bars { height: 30; bar: 4 }
                    }
                }
                TrackProgress { width: parent.width; height: 14; visible: duration > 0 }
            }
        }
    }

    Item {
        width: parent.width; height: 86
        Row {
            id: gauges
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.compact ? 8 : 16
            component Gauge: Item {
                property alias value: ring.value
                property string name
                width: root.compact ? 52 : 60; height: width + 16
                Ring { id: ring; width: parent.width - 4; height: width; anchors.horizontalCenter: parent.horizontalCenter; segments: 20; thickness: 3; tone: value > 0.9 && parent.name !== "Power" ? Theme.rose : Theme.neon }
                Label { anchors.centerIn: ring; text: Math.round(ring.value * 100) + "%"; color: Theme.fg; font.pixelSize: 12; track: 0 }
                Label { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } text: parent.name; font.pixelSize: 11 }
            }
            Gauge { name: "CPU"; value: Sys.cpu }
            Gauge { name: "Memory"; value: Sys.mem }
            Gauge { name: "Disk"; value: Sys.disk }
            Gauge { visible: Sys.hasBattery; name: "Power"; value: Sys.charge }
        }
        Column {
            anchors {
                left: gauges.right; leftMargin: root.compact ? 20 : 32
                right: actions.left; rightMargin: 16
                verticalCenter: parent.verticalCenter
            }
            visible: width >= 105
            spacing: 6
            Repeater {
                model: II.SongRec.running ? [
                    ["graphic_eq", "Listening…"],
                    [II.SongRec.monitorSourceString === "input" ? "mic" : "volume_up", II.SongRec.sourceName],
                    ["music_note", II.SongRec.providerName]
                ] : [
                    ["computer", Sys.host],
                    [Sys.wired ? "lan" : "wifi", Sys.netName],
                    ["schedule", "Up " + Sys.uptime]
                ]
                Row {
                    required property var modelData
                    width: parent.width; spacing: 10
                    MaterialSymbol { text: parent.modelData[0]; color: Theme.neon; iconSize: 17 }
                    Label { width: parent.width - 28; height: 19; text: parent.modelData[1]; track: 0; font.pixelSize: 12 }
                }
            }
        }
        Column {
            id: actions
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            TextButton { anchors.right: parent.right; size: 11; on: II.TimerService.pomodoroRunning; text: (on ? "Pause focus  " : "Focus  ") + Live.span(II.TimerService.pomodoroSecondsLeft); onClicked: II.TimerService.togglePomodoro() }
            TextButton { anchors.right: parent.right; size: 11; on: II.TimerService.stopwatchRunning; text: (on ? "Stop  " : "Stopwatch  ") + Live.span(II.TimerService.stopwatchTime / 100); onClicked: II.TimerService.toggleStopwatch() }
            TextButton { anchors.right: parent.right; size: 11; visible: Paw.film !== null && !Paw.finishing; text: Paw.paused ? "Go on filming" : "Hold the film"; onClicked: Paw.hold() }
            TextButton { anchors.right: parent.right; size: 11; visible: Paw.left > 0 || (Paw.filming && !Paw.finishing); danger: true; text: Paw.left > 0 ? "Call it off  " + Paw.left : "Stop recording  " + Live.span(Paw.seconds); onClicked: Paw.stop() }
            TextButton { anchors.right: parent.right; size: 11; visible: !Paw.filming && Paw.left === 0; text: "Screenshot"; onClicked: IslandState.capture("copy") }
        }
    }
}
