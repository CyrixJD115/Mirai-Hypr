import QtQuick

// Supply options and live bindings before Component.onCompleted. A plugin
// can start a timer, choose its layout or read its saved state immediately.
Loader {
    id: root
    required property var entry
    readonly property var about: Widgets.types[entry?.kind] ?? null
    required property string surface
    required property string screenName
    property bool still: false
    property bool barOpen: true
    property bool arranging: false
    property real availableWidth: 0
    // In a panel: where its options are kept, and that nobody can see it now.
    property var change: null
    property bool away: false
    readonly property QtObject widgetContext: QtObject {
        readonly property string surface: root.surface
        readonly property string screenName: root.screenName
        readonly property bool barOpen: root.barOpen
        readonly property bool arranging: root.arranging
        readonly property real availableWidth: root.availableWidth
        readonly property var change: root.change
        readonly property bool away: root.away
    }
    readonly property string problem: !active || !entry || !Widgets.catalogReady ? ""
        : !about ? "Missing plugin · " + entry.kind
        : about.broken || (status === Loader.Error ? entry.kind + " · Cannot open Widget.qml. Check qs log." : "")
    readonly property string address: !about || about.broken ? "" :
        "file://" + about.folder.split("/").map(encodeURIComponent).join("/") + "/Widget.qml?v=" + (Widgets.revisions[about.name] ?? 0)
        + (surface === "compact" ? "&id=" + encodeURIComponent(entry.id) : "")
    // Plugins can contribute actions to the standard menu on any surface.
    function actionRows() {
        const plugin = item
        if (!Array.isArray(plugin?.actions)) return []
        return plugin.actions.filter(a => a && typeof a.label === "string" && typeof a.run === "function").map(a => ({
            label: a.label, glyph: a.glyph || "bolt", off: a.enabled === false,
            run: () => { if (item && item === plugin) a.run() }
        }))
    }
    function loadSource() {
        if (!address) { source = ""; return }
        setSource(address, {
            entry: Qt.binding(() => root.entry ?? ({})),
            about: Qt.binding(() => root.about ?? ({})),
            still: Qt.binding(() => root.still)
        })
    }
    onAddressChanged: loadSource()
}
