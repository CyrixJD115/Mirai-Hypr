import QtQuick
import qs.panel

Part {
    flexible: opt("flexible")
    readonly property real wide: flexible ? 0 : opt("size")
    implicitWidth: vertical ? 1 : wide
    implicitHeight: vertical ? wide : 1
}
