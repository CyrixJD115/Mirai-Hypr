import QtQuick
import qs.core
import qs.panel
import qs.modules.common

// What the small parts share: sizes that follow the panel, whether one points
// at them, and which way is along.
Part {
    id: root
    readonly property real unit: Math.max(0.8, Math.min(2.4, host.thick / 40)) * host.textScale
    readonly property real big: Math.round(Math.min(host.thick * 0.6, 15 * unit))
    readonly property real mid: Math.round(12.5 * unit)
    readonly property real small: Math.max(8, Math.round(10 * unit))
    /// Room for two lines, one above the other.
    readonly property bool deep: !vertical && host.thick >= 34 * host.textScale
    readonly property bool awake: host.awake
    readonly property alias pointed: pointer.hovered
    readonly property alias spot: pointer.point
    HoverHandler { id: pointer }

    // Details on hover, or on a click where Den says so.
    readonly property bool byClick: Config.options.bar.tooltips?.clickToShow ?? false
    property bool asked: false
    readonly property bool curious: byClick ? asked : pointed
    function ask() { asked = !asked }
    onPointedChanged: if (pointed) forget.stop(); else forget.restart()
    Timer { id: forget; interval: 600; onTriggered: root.asked = false }
}
