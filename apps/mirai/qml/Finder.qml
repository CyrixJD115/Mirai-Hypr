import QtQuick
import Rt

Column {
    id: root
    property var win
    property var hits: []
    property int at: 0
    property int asked: 0
    width: parent.width
    spacing: 2
    function look(words) {
        const n = ++asked;
        Rt.call("search", words).then(all => { if (n === asked) { hits = all; at = 0 } });
    }
    function take(hit) {
        if (!hit) return;
        win.over = "";
        if (hit.wear) win.wear(hit.wear); else win.lead(hit);
    }
    Component.onCompleted: { look(""); words.input.forceActiveFocus() }
    Keys.onDownPressed: at = at >= hits.length - 1 ? 0 : at + 1
    Keys.onUpPressed: at = at === 0 ? Math.max(0, hits.length - 1) : at - 1
    Entry {
        id: words
        objectName: "words"
        width: parent.width; implicitHeight: 48
        live: true; size: 18; hint: "Search settings, pages and themes"
        input.onTextEdited: root.look(input.text)
        input.onAccepted: list.itemAt(root.at)?.press(40, 23)
    }
    Item { width: 1; height: 8 }
    Repeater {
        id: list
        model: root.hits.length
        Tap {
            id: hit
            required property int index
            readonly property var one: root.hits[index] ?? ({})
            readonly property bool on: root.at === index
            activeFocusOnTab: false
            objectName: "hit" + index
            width: root.width; height: 47
            Accessible.name: one.name ?? ""
            onClicked: root.take(one)
            Rectangle { anchors.fill: parent; radius: Look.round(12); color: Look.fade(Look.accent, hit.on ? 0.14 : hit.hovered ? 0.06 : 0); Behavior on color { ColorAnimation { duration: Look.quick } } }
            Column {
                x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 2; width: parent.width - 150
                Words { width: parent.width; elide: Text.ElideRight; text: hit.one.name ?? ""; font.pixelSize: 14; color: hit.on ? Look.accent : Look.fg }
                Words { width: parent.width; elide: Text.ElideRight; text: hit.one.place ?? ""; font.pixelSize: 10; color: Look.dim }
            }
            Words { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } width: Math.min(implicitWidth, 120); elide: Text.ElideRight; text: hit.one.value ?? ""; font.pixelSize: 12; color: Look.dim }
        }
    }
    Words { visible: root.hits.length === 0 && root.asked > 0; padding: 12; text: "Nothing by that name."; color: Look.dim }
}
