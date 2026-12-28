import QtQuick
import qs.core
import qs.parts
import qs.modules.common.widgets as C

// Action strip for the desktop. The library is loaded on demand.
Surface {
    id: root
    required property var canvas
    readonly property var selected: canvas.selected
    property bool library: false
    signal add(string kind)
    width: Math.min(canvas.width - 32, 910)
    height: 94 + (picker.item?.height ?? 0)
    function browse() {
        library = true
        picker.item?.start()
    }
    function closeLibrary() { library = false; canvas.forceActiveFocus() }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    Row {
        id: tools
        x: 18; y: 14; spacing: 5
        component Button: Glyph {
            size: 18
            required property string tip
            C.StyledToolTip { text: parent.tip }
        }
        Button { symbol: "add"; on: root.library; tip: "Browse widgets"; onClicked: root.library ? root.closeLibrary() : root.browse() }
        TextButton { text: "Add widget"; on: root.library; onClicked: root.library ? root.closeLibrary() : root.browse() }
        Button { symbol: "undo"; tip: "Undo widget edit · Ctrl+Z"; onClicked: Widgets.run(["undo"]) }
        Button { symbol: "redo"; tip: "Redo · Ctrl+Shift+Z"; onClicked: Widgets.run(["redo"]) }
        Button { symbol: "auto_awesome_mosaic"; tip: "Tidy unlocked widgets"; onClicked: root.canvas.tidy() }
        Rectangle { width: 1; y: 4; height: 22; color: Qt.alpha(Theme.neon, 0.3) }
        Label {
            visible: width > 0
            width: Math.max(0, root.width - 575); height: 30; leftPadding: 10
            text: root.selected?.wid ?? root.canvas.screenName
            color: Theme.neon
        }
        Button { symbol: "tune"; tip: "Settings · Enter"; enabled: !!root.selected; onClicked: root.selected.settings() }
        Button { symbol: root.selected?.e.locked ? "lock" : "lock_open"; tip: "Lock position"; enabled: !!root.selected; on: root.selected?.e.locked ?? false; onClicked: Widgets.set(root.selected.wid, "locked", !on) }
        Button { symbol: "content_copy"; tip: "Duplicate · Ctrl+D"; enabled: !!root.selected; onClicked: Widgets.run(["copy", root.selected.wid]) }
        Button { symbol: "delete"; danger: true; tip: "Remove · Delete"; enabled: !!root.selected; onClicked: Widgets.run(["remove", root.selected.wid]) }
    }
    TextButton { anchors.right: parent.right; anchors.rightMargin: 14; y: 14; text: "Done"; on: true; onClicked: Widgets.editing = false }
    Label {
        x: 24; y: 52; height: 24; width: parent.width - 48
        color: Widgets.problem ? Theme.rose : Theme.dim
        track: 0
        text: Widgets.problem || (root.library ? "Click to add a copy on this screen. The number shows how many are already here."
            : root.selected ? "Arrow keys move 1 px · Shift moves 10 px · Scroll to resize · Right-click for more"
            : "Choose a widget or press Tab to select one. Drag to move, scroll to resize.")
    }
    Loader {
        id: picker
        active: root.library
        x: 22; y: 82; width: parent.width - 44
        sourceComponent: Catalog {
            screenName: root.canvas.screenName
            limit: Math.min(root.canvas.height - 160, 394)
            onDismiss: root.closeLibrary()
            onAdd: kind => { root.add(kind); root.closeLibrary() }
        }
    }
}
