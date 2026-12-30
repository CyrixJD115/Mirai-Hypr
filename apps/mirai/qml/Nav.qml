import QtQuick
import Rt

// The list on the left, as in the old Den.
Rectangle {
    id: root
    property var win
    readonly property string here: Rt.state.page?.name ?? ""
    color: Look.fade(Look.ink, 0.38)
    width: 208
    // Where each name stands; the pill goes there.
    readonly property var rows: {
        const all = []; let y = 0;
        for (const group of Rt.state.nav) {
            if (group.name) { all.push({ y: y, name: group.name, head: true }); y += 29 }
            for (const one of group.items) { all.push({ y: y, name: one.name, glyph: one.glyph, old: one.old, head: false }); y += 33 }
        }
        return all;
    }
    readonly property real spot: rows.find(r => !r.head && r.name === here)?.y ?? 0
    // Search and `mirai-den PAGE` lead to pages out of sight.
    function reveal() { if (list.height > 60 && (spot < list.contentY || spot + 33 > list.contentY + list.height)) list.contentY = Math.max(0, Math.min(list.contentHeight - list.height, spot - list.height * 0.6)) }
    onSpotChanged: reveal()

    Emblem { x: root.width - 50 - width / 2; y: 50 - height / 2; width: 34; height: 34 }
    Column {
        x: 28; y: 26; spacing: 4
        Words { text: Rt.state.title.toLowerCase(); font { pixelSize: 30; weight: Font.Light } }
        Words { caps: true; text: "Den"; color: Look.second }
    }
    DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }

    Flickable {
        id: list
        anchors { top: parent.top; topMargin: 98; bottom: tools.top; bottomMargin: 8; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 }
        contentHeight: root.rows.length ? root.rows[root.rows.length - 1].y + 33 : 0
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onHeightChanged: { contentY = Math.max(0, Math.min(contentY, contentHeight - height)); root.reveal() }
        Behavior on contentY { enabled: !list.moving; NumberAnimation { duration: Look.quick } }
        Rectangle {
            width: parent.width; height: 33
            y: root.spot
            Behavior on y { enabled: Look.motion; SpringAnimation { spring: 4.2; damping: 0.42; epsilon: 0.3 } }
            radius: Look.round(13)
            color: Look.fade(Look.accent, 0.11)
            border { width: 1; color: Look.fade(Look.accent, 0.35) }
        }
        Repeater {
            model: root.rows.length
            Tap {
                id: one
                required property int index
                readonly property var row: root.rows[index]
                readonly property bool on: !row.head && row.name === root.here
                objectName: row.head ? "" : "nav " + row.name
                enabled: !row.head
                y: row.y; width: list.width; height: row.head ? 29 : 33
                Accessible.name: row.name
                onClicked: root.win.go(row.name)
                Words { visible: one.row.head; x: 14; anchors { bottom: parent.bottom; bottomMargin: 3 } caps: true; text: one.row.name; color: Look.fade(Look.second, 0.8) }
                Row {
                    visible: !one.row.head
                    x: 14; spacing: 11
                    anchors.verticalCenter: parent.verticalCenter
                    // What only the old Den has is a little quieter.
                    opacity: one.row.old && !one.hot && !one.on ? 0.62 : 1
                    Words { width: 20; text: one.row.glyph ?? ""; font.pixelSize: 16; color: name.color }
                    Words { id: name; text: one.row.name; color: one.on ? Look.accent : one.hot ? Look.fg : Look.dim; Behavior on color { ColorAnimation { duration: Look.quick } } }
                }
            }
        }
    }
    Row {
        id: tools
        anchors { bottom: parent.bottom; bottomMargin: 14; horizontalCenter: parent.horizontalCenter }
        spacing: 4
        Press { objectName: "find"; glyph: "\u{F0349}"; hint: "Search everything · Ctrl K"; onClicked: root.win.over = "find" }
        Press { objectName: "undo"; glyph: "\u{F054C}"; enabled: Rt.state.undo !== ""; hint: "Undo: " + (Rt.state.undo || "nothing") + " · Ctrl Z"; onClicked: root.win.step(true) }
        Press { objectName: "redo"; glyph: "\u{F044E}"; enabled: Rt.state.redo !== ""; hint: "Redo: " + (Rt.state.redo || "nothing") + " · Ctrl Shift Z"; onClicked: root.win.step(false) }
        Press { objectName: "past"; glyph: "\u{F02DA}"; hint: "What was changed · Ctrl H"; onClicked: root.win.over = "past" }
    }
}
