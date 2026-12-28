import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    reads: true
    implicitWidth: opt("width"); implicitHeight: col.height
    Column {
        id: col
        width: parent.width
        spacing: 8
        Title { width: parent.width; text: Sys.netName; tone: root.tone; side: Array.isArray(Readings.r.links) ? Readings.r.links.length + " connections" : "" }
        Row {
            spacing: 16
            Repeater {
                model: [["down", "south"], ["up", "north"]]
                Column {
                    id: way
                    required property var modelData
                    required property int index
                    width: (col.width - 16) / 2; spacing: 4
                    Label { width: parent.width; text: (way.index ? "↑ " : "↓ ") + Readings.show(way.modelData[0]); font.pixelSize: 14; track: 0; color: Theme.fg }
                    Spark { width: parent.width; height: root.opt("height"); reading: way.modelData[0]; tone: way.index ? Theme.amber : root.tone }
                }
            }
        }
    }
}
