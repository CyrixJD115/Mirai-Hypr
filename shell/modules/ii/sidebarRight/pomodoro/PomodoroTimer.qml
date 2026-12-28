import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.parts as Parts
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    implicitHeight: contentColumn.implicitHeight
    implicitWidth: contentColumn.implicitWidth

    ColumnLayout {
        id: contentColumn
        anchors.fill: parent
        spacing: 0

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: true
            implicitWidth: height

            Parts.Ring {
                anchors.centerIn: parent
                // The tab briefly has no height during a collapse or switch.
                width: Math.max(24, parent.height - 16)
                height: width
                segments: 60
                thickness: 8
                value: TimerService.pomodoroSecondsLeft / Math.max(1, TimerService.pomodoroLapDuration)
                tone: Appearance.colors.colPrimary
            }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: {
                        let minutes = Math.floor(TimerService.pomodoroSecondsLeft / 60).toString().padStart(2, '0');
                        let seconds = Math.floor(TimerService.pomodoroSecondsLeft % 60).toString().padStart(2, '0');
                        return `${minutes}:${seconds}`;
                    }
                    font.pixelSize: 40
                    color: Appearance.m3colors.m3onSurface
                }
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: TimerService.pomodoroLongBreak ? Translation.tr("Long break") : TimerService.pomodoroBreak ? Translation.tr("Break") : Translation.tr("Focus")
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colSubtext
                }
            }

            Rectangle {
                radius: Appearance.rounding.small
                color: Qt.alpha(Appearance.colors.colPrimary, 0.12)
                border.color: Qt.alpha(Appearance.colors.colPrimary, 0.55)
                
                anchors {
                    right: parent.right
                    bottom: parent.bottom
                }
                implicitWidth: 36
                implicitHeight: implicitWidth

                StyledText {
                    id: cycleText
                    anchors.centerIn: parent
                    color: Appearance.colors.colPrimary
                    text: TimerService.pomodoroCycle + 1
                }
            }
        }

        // The Start/Stop and Reset buttons
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 10
            Layout.topMargin: 10

            TimerAction {
                symbol: TimerService.pomodoroRunning ? "pause" : "play_arrow"
                buttonText: TimerService.pomodoroRunning ? Translation.tr("Pause")
                    : TimerService.pomodoroSecondsLeft === TimerService.pomodoroLapDuration ? Translation.tr("Start") : Translation.tr("Resume")
                onClicked: TimerService.togglePomodoro()
            }
            TimerAction {
                symbol: "restart_alt"
                buttonText: Translation.tr("Reset")
                reset: true
                enabled: TimerService.pomodoroSecondsLeft < TimerService.pomodoroLapDuration || TimerService.pomodoroCycle > 0 || TimerService.pomodoroBreak
                onClicked: TimerService.resetPomodoro()
            }
        }
    }
}
