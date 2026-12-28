import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: grid.width; implicitHeight: grid.height
    Grid {
        id: grid
        columns: root.opt("upright") ? 1 : 4
        spacing: 22
        component Gauge: Item {
            id: g
            property real value
            property string name
            width: 88; height: 108
            Ring { width: 88; height: 88; segments: 26; thickness: 4; value: g.value; tone: g.value > 0.92 && g.name !== "Battery" ? Theme.rose : root.tone }
            Label { x: 0; width: 88; height: 88; horizontalAlignment: Text.AlignHCenter; text: Math.round(g.value * 100); font.pixelSize: 24; font.weight: Font.Light; track: 0; color: Theme.fg }
            Label { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } text: g.name.toUpperCase(); font.pixelSize: 9; track: 2 }
        }
        Gauge { name: "CPU"; value: Sys.cpu }
        Gauge { name: "Memory"; value: Sys.mem }
        Gauge { name: "Disk"; value: Sys.disk }
        Gauge { visible: Sys.hasBattery && root.opt("battery"); name: "Battery"; value: Sys.charge }
    }
}
