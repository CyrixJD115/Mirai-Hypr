import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II

Base {
    id: root
    readonly property var t: II.TimerService
    implicitWidth: 250; implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 12
        Title { width: parent.width; text: root.t.pomodoroLongBreak ? "Long break" : root.t.pomodoroBreak ? "Break" : "Focus"; tone: root.tone; side: "round " + (root.t.pomodoroCycle + 1) }
        Item {
            width: parent.width; height: 84
            Ring { id: ring; width: 84; height: 84; segments: 40; thickness: 2; value: root.t.pomodoroSecondsLeft / Math.max(1, root.t.pomodoroLapDuration); tone: root.t.pomodoroBreak ? Theme.mint : root.tone }
            Label { anchors.centerIn: ring; text: Math.round(ring.value * 100); font.pixelSize: 16; track: 0 }
            Label { x: 104; y: 4; text: Live.span(root.t.pomodoroSecondsLeft); font.pixelSize: 32; font.weight: Font.Light; track: 0; color: Theme.fg }
            Row { x: 98; y: 48; spacing: 4
                Glyph { symbol: root.t.pomodoroRunning ? "pause" : "play_arrow"; on: root.t.pomodoroRunning; tone: root.tone; onClicked: root.t.togglePomodoro() }
                Glyph { symbol: "replay"; onClicked: root.t.resetPomodoro() }
            }
        }
        Item {
            visible: root.opt("watch"); width: parent.width; height: 34
            Trace { width: parent.width; tone: root.tone; strength: 0.4 }
            Label { anchors.verticalCenter: parent.verticalCenter; text: Live.span(root.t.stopwatchTime / 100); font.pixelSize: 18; track: 0; color: root.t.stopwatchRunning ? Theme.amber : Theme.dim }
            Row { anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 4
                Glyph { size: 16; symbol: root.t.stopwatchRunning ? "pause" : "timer"; on: root.t.stopwatchRunning; tone: Theme.amber; onClicked: root.t.toggleStopwatch() }
                Glyph { size: 16; symbol: "replay"; onClicked: root.t.stopwatchReset() }
            }
        }
    }
}
