import QtQuick
import qs.core

// Goes behind what end-4 drew on a plain rectangle; the rectangle itself is
// then see-through (Look.behind).
Holo {
    anchors.fill: parent
    z: -1
    visible: Settings.o.hologram
    body: 0.97
}
