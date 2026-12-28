import QtQuick
import qs.core     // Theme (colours, font), Settings, Clock, Sys, Live, Audio
import qs.parts    // Label, Ring, Trace, Surface, TextButton
import qs.addons   // BarAddon

// Shown in the bar, on every screen. Saved changes show at once.
// `opt("key")` reads what addon.json offers.
BarAddon {
    id: root
    implicitWidth: words.implicitWidth

    Label { id: words; anchors.centerIn: parent; text: root.opt("words"); color: Theme.neon; font.pixelSize: 12 }
    TapHandler { onTapped: words.text = words.text === root.opt("words") ? "!" : root.opt("words") }
}
