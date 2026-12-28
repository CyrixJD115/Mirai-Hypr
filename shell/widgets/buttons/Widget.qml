import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.widgets

Base {
    id: root
    implicitWidth: Math.max(74, grid.width); implicitHeight: Math.max(30, grid.height)
    Grid {
        id: grid
        columns: root.opt("columns"); spacing: 6
        Repeater {
            model: [1, 2, 3, 4, 5, 6, 7, 8].filter(i => root.opt("name" + i))
            Toggle { required property int modelData; symbol: root.opt("sign" + modelData) || "bolt"; text: root.opt("name" + modelData); tone: root.tone; onClicked: Quickshell.execDetached(["sh", "-c", root.opt("run" + modelData)]) }
        }
    }
}
