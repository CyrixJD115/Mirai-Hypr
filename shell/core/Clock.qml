pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property date now: clock.date
    readonly property int h: clock.hours
    readonly property int m: clock.minutes
    readonly property int s: clock.seconds
    readonly property string hour: String(Settings.o.clock24 ? h : (h % 12) || 12).padStart(2, "0")
    readonly property string minute: String(m).padStart(2, "0")
    readonly property string second: String(s).padStart(2, "0")
    SystemClock { id: clock; precision: SystemClock.Seconds }
}
