import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import qs.services as II
import Quickshell.Services.UPower

Base {
    id: root
    reads: true
    readonly property real remains: II.Battery.isPluggedIn ? II.Battery.timeToFull : II.Battery.timeToEmpty
    implicitWidth: 270; implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 8
        Title { width: parent.width; text: "Power"; tone: root.tone; side: !Sys.hasBattery ? "" : II.Battery.isCharging ? "charging" : II.Battery.isPluggedIn ? "plugged in" : "on battery" }
        Item {
            width: parent.width; height: 40
            Label { id: big; text: Sys.hasBattery ? Math.round(Sys.charge * 100) : "AC"; font.pixelSize: 34; font.weight: Font.Light; track: 0; color: Readings.alarm("battery") ? Theme.rose : Theme.fg }
            Column {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                Label { anchors.right: parent.right; text: Readings.show("watts"); font.pixelSize: 13; track: 0; color: Theme.amber }
                Label { anchors.right: parent.right; visible: text; text: root.remains > 60 ? Math.floor(root.remains / 3600) + "h " + Math.floor(root.remains / 60 % 60) + "m " + (II.Battery.isPluggedIn ? "to full" : "left") : Readings.r.health ? "health " + Math.round(Readings.r.health * 100) + "%" : ""; font.pixelSize: 10; track: 0 }
            }
        }
        Spark { width: parent.width; height: 26; reading: "watts"; tone: Theme.amber }
        Row {
            visible: root.opt("modes"); spacing: 6
            Repeater {
                model: [[PowerProfile.PowerSaver, "energy_savings_leaf", "Saver"], [PowerProfile.Balanced, "balance", "Balanced"], [PowerProfile.Performance, "bolt", "Full"]].filter(p => p[0] !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
                Toggle { required property var modelData; width: 86; symbol: modelData[1]; text: modelData[2]; on: PowerProfiles.profile === modelData[0]; tone: root.tone; onClicked: PowerProfiles.profile = modelData[0] }
            }
        }
    }
}
