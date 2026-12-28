import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets
import Quickshell.Widgets

Base {
    id: root
    implicitWidth: line.width; implicitHeight: line.height
    Row {
        id: line
        spacing: 16
        Repeater {
            model: String(root.opt("list")).split(",").map(a => DesktopEntries.heuristicLookup(a.trim())).filter(a => a)
            HoloIcon {
                required property var modelData
                implicitSize: root.opt("size"); mipmap: true
                source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                lit: over.hovered ? 1 : 0
                scale: over.hovered ? 1.15 : 1
                Behavior on scale { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutBack } }
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: modelData.execute() }
            }
        }
    }
}
