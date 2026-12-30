import QtQuick
import qs.core

// What every widget starts from: its entry in the list, its options and its
// colour. Give it an implicitWidth and implicitHeight.
Item {
    property var entry: ({})
    property var about: ({})
    readonly property var host: parent?.widgetContext ?? null
    property var actions: [] // [{ label, glyph, enabled, run }]
    // Persist only declared options, using the same undoable edits as the sheet.
    function updateOption(key, value) {
        if (!entry.id || !about.options?.some(o => o.key === key)) return false
        if (host?.change) { host.change(key, value); return true } // one in a panel
        Widgets.set(entry.id, key, value)
        return true
    }
    property bool still: false // hidden behind windows: don't animate
    property bool reads: false // shows numbers of this computer
    property bool hears: false // shows the sound
    // They are only looked up while somebody can see them.
    readonly property bool seen: !host?.away && (!still || Settings.o.motionBehind !== "still")
    property int asked: 0
    function ask() { const now = (reads && seen ? 1 : 0) + (hears && seen ? 2 : 0); Readings.users += (now & 1) - (asked & 1); Live.listeners += (now >> 1) - (asked >> 1); asked = now }
    onReadsChanged: ask()
    onHearsChanged: ask()
    onSeenChanged: ask()
    Component.onCompleted: ask()
    Component.onDestruction: { Readings.users -= asked & 1; Live.listeners -= asked >> 1 }
    readonly property color tone: colorOf(entry.tone)
    readonly property var set: entry.set ?? ({})
    function opt(key) { return set[key] ?? about.options?.find(o => o.key === key)?.default }
    function colorOf(name) {
        const named = { accent: Theme.neon, second: Theme.peri, text: Theme.fg, amber: Theme.amber, red: Theme.rose, green: Theme.mint, violet: Theme.violet }
        return named[name] ?? (String(name).startsWith("#") ? name.length === 9 ? "#" + name.slice(7) + name.slice(1, 7) : name : Theme.neon)
    }
}
