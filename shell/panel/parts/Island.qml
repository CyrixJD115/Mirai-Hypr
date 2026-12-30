import QtQuick
import qs.panel
import qs.modules.common

// Room for the island. It is a window of its own, and comes to where this is.
Part {
    wanted: !vertical && Config.options.island.enable
    implicitWidth: opt("width")
    implicitHeight: 1
}
