import QtQuick
import qs.core

// What every part in parts/ starts from. See docs/PANELS.md.
Item {
    id: root
    property var host: null
    property var me: ({ id: "", kind: "", set: {} })
    readonly property bool vertical: host?.vertical ?? false
    function opt(key) { return Panels.partOpt(me, key) }

    // For the slot it is in.
    property bool wanted: true
    property bool flexible: false
    property bool zooms: false
    property bool ownInput: false
    signal clicked(int button)
    signal scrolled(bool up)

    // From the slot.
    property real begin: 0
    property real zoom: 1
    property real room: Infinity // the most it may take along the panel

    readonly property color tone: ({ accent: Theme.neon, second: Theme.peri, text: Theme.fg, amber: Theme.amber, red: Theme.rose, green: Theme.mint, violet: Theme.violet })[opt("tone")] ?? Theme.neon
    readonly property real textScale: host?.textScale ?? 1
}
