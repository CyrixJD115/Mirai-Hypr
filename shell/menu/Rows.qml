import QtQuick
import qs.core
import qs.parts
import qs.modules.common.widgets

// One column of a menu.
Column {
    id: root
    property var rows: []
    property int over: -1 // lit, by the pointer or the keys
    onRowsChanged: if (over >= rows.length) over = -1
    function can(i) { const r = rows[i]; return !!r && !r.line && !r.off }
    /// The next one that can be taken, and round again.
    function step(by) {
        const n = rows.length
        for (let k = 1; k <= n; k++) { const i = ((over < 0 ? (by > 0 ? -1 : 0) : over) + by * k + n * n) % n; if (can(i)) { over = i; return } }
    }
    function seek(text) { const i = rows.findIndex((r, i) => can(i) && String(r.label).toLowerCase().startsWith(text)); if (i >= 0) over = i }
    function topOf(i) { let y = 0; for (let k = 0; k < i; k++) y += rows[k].line ? 13 : 33; return y }
    property bool nested: false
    signal pick(var row)
    signal hover(var row, real y)
    width: 236
    Repeater {
        model: root.rows
        Item {
            id: one
            required property var modelData
            required property int index
            readonly property bool rule: !!modelData.line
            readonly property bool lit: root.over === index || (root.over < 0 && area.containsMouse)
            width: root.width; height: rule ? 13 : 33
            opacity: modelData.off ? 0.35 : 1
            Rectangle { visible: one.rule; anchors.centerIn: parent; width: parent.width - 24; height: 1; color: Qt.alpha(Theme.neon, 0.22) }
            Item {
                visible: !one.rule
                anchors.fill: parent
                Rectangle { // runs in from the left like the bars in a terminal
                    x: 6; y: 2; height: parent.height - 4
                    width: one.lit ? parent.width - 12 : 0
                    color: Qt.alpha(one.modelData.danger ? Theme.rose : Theme.neon, 0.16)
                    Rectangle { width: 3; height: parent.height; visible: parent.width > 3; color: one.modelData.danger ? Theme.rose : Theme.neon }
                    Behavior on width { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
                }
                MaterialSymbol { id: sign; x: 18; anchors.verticalCenter: parent.verticalCenter; text: one.modelData.glyph ?? (one.modelData.checked ? "check" : ""); iconSize: 17; color: one.modelData.danger ? Theme.rose : one.lit || one.modelData.checked ? Theme.neon : Theme.dim }
                Rectangle { visible: !!one.modelData.color; x: 20; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; color: one.modelData.color ?? "transparent" }
                Label { anchors { left: parent.left; leftMargin: 46; right: end.left; rightMargin: 6; verticalCenter: parent.verticalCenter } text: one.modelData.label ?? ""; font.pixelSize: 12; track: 0.4; color: one.modelData.danger ? Theme.rose : one.lit || one.modelData.checked ? Theme.fg : Qt.alpha(Theme.fg, 0.78) }
                Label { id: end; anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } text: one.modelData.sub ? "›" : one.modelData.toggle ? (one.modelData.on ? "ON" : "OFF") : one.modelData.checked && one.modelData.glyph ? "✓" : ""; font.pixelSize: one.modelData.sub ? 16 : 10; color: one.modelData.on || one.lit ? Theme.neon : Theme.dim }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                enabled: !one.rule && !one.modelData.off
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onExited: if (root.over === one.index) root.over = -1
                onEntered: { root.over = one.index; Sounds.play("hover"); root.hover(one.modelData, one.y) }
                onClicked: { Sounds.play("toggle" in one.modelData ? one.modelData.on ? "off" : "on" : "press"); root.pick(one.modelData) }
            }
        }
    }
}
