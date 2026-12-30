import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.parts
import qs.widgets as W

// Shows whichever menu or sheet is asked for, above everything on its screen.
PanelWindow {
    id: root
    readonly property bool wanted: Menus.rows.length > 0 || Menus.sheet !== ""
    screen: Quickshell.screens.find(s => s.name === Menus.screen) ?? Quickshell.screens[0]
    visible: wanted || !panel.gone || !sheet.gone
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "furarchy-menu"
    WlrLayershell.keyboardFocus: wanted ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: root.wanted ? all : null }

    Item {
        id: all
        anchors.fill: parent
        focus: true
        // Arrows, Enter and the first letters. Right goes into what a row has more of.
        property bool inSide: false
        property string typed: ""
        Timer { id: pause; interval: 900; onTriggered: all.typed = "" }
        readonly property Item column: inSide && side.shown ? list : main
        function reveal() {
            const c = column, f = c === main ? long : more, y = c.topOf(c.over)
            if (c.over >= 0) f.contentY = Math.max(0, Math.min(f.contentHeight - f.height, Math.max(y + 40 - f.height, Math.min(f.contentY, y - 7))))
        }
        function unfold() { const r = main.rows[main.over]; if (r) main.hover(r, main.topOf(main.over)); return !!r?.sub }
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { if (inSide && side.shown) { inSide = false; panel.sub = [] } else Menus.close() }
            else if (!Menus.rows.length) return
            else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) column.step(1)
            else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) column.step(-1)
            else if (e.key === Qt.Key_Left) { if (column === main) return; inSide = false; panel.sub = []; return }
            else if ([Qt.Key_Right, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key) && (e.key !== Qt.Key_Space || !typed)) {
                const r = column.rows[column.over]
                if (!r || !column.can(column.over)) return
                if (column === main && r.sub) { unfold(); inSide = true; list.over = -1; list.step(1) }
                else if (e.key !== Qt.Key_Right) { Sounds.play("press"); root.pick(r) }
            } else if (e.text && e.text.charCodeAt(0) > 31 && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { typed += e.text.toLowerCase(); pause.restart(); column.seek(typed) }
            else return
            e.accepted = true
            reveal()
        }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: Menus.close() }

        Holo {
            id: panel
            sound: "menu"
            property var rows: []
            property var sub: []
            property real subY: 0
            shown: Menus.rows.length > 0
            open: 0
            width: 248; height: Math.min(root.height - 32, head.height + main.height + 22)
            x: Math.max(16, Math.min(root.width - width - 16, Menus.at.x + 4))
            y: Math.max(16, Math.min(root.height - height - 16, Menus.at.y + 4))
            Connections {
                target: Menus
                function onRowsChanged() { if (Menus.rows.length) panel.rows = Menus.rows }
                function onShownTimesChanged() { panel.sub = []; long.contentY = 0; main.over = -1; list.over = -1; all.inSide = false; all.typed = ""; panel.open = 0; panel.move(); all.forceActiveFocus() }
            }
            MouseArea { anchors.fill: parent } // clicks beside a row stay here
            Item {
                id: head
                x: 6; width: parent.width - 12; height: 40
                Label { x: 14; anchors.verticalCenter: parent.verticalCenter; text: Menus.title.toUpperCase(); track: 2.5; font.pixelSize: 11; color: Theme.neon }
                Trace { anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: 10 } }
            }
            Flickable {
                id: long
                x: 6; y: head.height + 6; width: parent.width - 12; height: parent.height - y - 14
                contentHeight: main.height; clip: true
                Rows {
                    id: main
                    rows: panel.rows
                    onHover: (row, y) => { panel.sub = row.sub ? (typeof row.sub === "function" ? row.sub() : row.sub) : []; panel.subY = y - long.contentY; side.of = row }
                    onPick: row => root.pick(row)
                }
            }
        }
        Holo {
            id: side
            sound: "menu"
            property var of: null
            property var rows: []
            shown: panel.shown && panel.sub.length > 0
            open: 0
            onShownChanged: if (shown) rows = panel.sub
            Connections { target: panel; function onSubChanged() { if (panel.sub.length) side.rows = panel.sub } }
            readonly property bool toRight: panel.x + panel.width + 6 + width < root.width - 16
            width: 248; height: Math.min(root.height - 32, list.height + 20)
            x: toRight ? panel.x + panel.width + 6 : panel.x - width - 6
            y: Math.max(16, Math.min(root.height - height - 16, panel.y + long.y + panel.subY - 10))
            Flickable {
                id: more
                anchors { fill: parent; margins: 6; topMargin: 10; bottomMargin: 10 }
                contentHeight: list.height; clip: true
                Rows { id: list; nested: true; rows: side.rows; onPick: row => root.pick(row) }
            }
        }
        Sheet {
            id: sheet
            sound: "panel"
            shown: Menus.sheet !== ""
            open: 0
            readonly property bool toRight: Menus.beside.x + Menus.beside.width + width + 40 < root.width
            x: toRight ? Menus.beside.x + Menus.beside.width + 24 : Math.max(16, Menus.beside.x - width - 24)
            y: Math.max(56, Math.min(root.height - height - 24, Menus.beside.y))
            limit: root.height - 90
        }
    }
    function pick(row) {
        if (row.sub || !row.run) return
        row.run()
        if (row.keep) { Qt.callLater(() => { Menus.again(); if (panel.sub.length && side.of?.label) { const now = Menus.rows.find(r => r.label === side.of.label); if (now?.sub) panel.sub = typeof now.sub === "function" ? now.sub() : now.sub } }) }
        else if (Menus.sheet === "") Menus.close()
    }
}
