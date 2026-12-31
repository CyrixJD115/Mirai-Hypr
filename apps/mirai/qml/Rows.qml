import QtQuick
import Rt

// A page made from the settings' catalogue, and what the old Den has beyond it.
Column {
    id: root
    property var win
    readonly property var page: Rt.state.page
    spacing: 20
    width: parent?.width ?? 0
    function find(key) {
        for (let i = 0; i < cards.count; i++) {
            const row = cards.itemAt(i)?.find(key);
            if (row) { if (row.s.deep) cards.itemAt(i).open = true; return row }
        }
        return null;
    }
    Frame { // the frame that is set up here, as it will look
        visible: root.page.name === "Hologram"
        a: root.win.part(1)
        width: parent.width; height: 74
        Column {
            x: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 5
            Words { caps: true; text: "This window is the sample"; color: Look.second }
            Words { text: Look.motion ? "Opens in " + Look.opening + " ms · " + Look.o.theme : "Motion is off · " + Look.o.theme; color: Look.dim }
        }
        Press { anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } words: "Replay"; glyph: "\u{F044E}"; tone: "main"; enabled: Look.motion; onClicked: root.win.arrive() }
    }
    Loader { active: root.page.name === "Terminal"; visible: active; width: parent.width; sourceComponent: Terminal { win: root.win } }
    Column {
        visible: root.page.kind === "everything"
        width: parent.width; spacing: 8
        Entry { id: filter; objectName: "filter"; width: parent.width; implicitHeight: 44; live: true; size: 15; hint: "blur, cursor, tearing…"; input.onTextEdited: Rt.call("filter", input.text) }
        Words { color: Look.dim; font.pixelSize: 12; text: filter.input.text.trim() ? (root.page.sections[0]?.rows.length ?? 0) + " found" : root.page.total ? root.page.total + " options. The ones you changed come first; type to find any other." : "Hyprland does not answer, so its options cannot be listed." }
    }
    Repeater {
        id: cards
        model: root.page.sections.length
        Section {
            required property int index
            win: root.win
            section: root.page.sections[index] ?? { name: "", rows: [] }
            small: root.page.kind === "everything"
            a: root.win.part(2 + index * 2)
        }
    }
    Frame {
        visible: root.page.kind === "old" || root.page.kind === "part"
        a: root.win.part(2 + cards.count * 2)
        width: parent.width; height: Math.max(words.height, 40) + 36
        Column {
            id: words
            x: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 5
            width: parent.width - open.width - 60
            Words { text: root.page.kind === "old" ? "This page is not here yet" : "There is more to this page"; font.pixelSize: 14 }
            Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; color: Look.dim; font.pixelSize: 11; text: root.page.kind === "old" ? "Mirai Den Legacy still has it. What you change there shows here as well." : "What is more than a row of settings is still in Mirai Den Legacy." }
        }
        Press { id: open; objectName: "old"; anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } words: "Open Legacy"; tone: "main"; onClicked: root.win.old(root.page.name) }
    }
}
