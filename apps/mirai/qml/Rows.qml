import QtQuick
import Rt

// A page made from the settings' catalogue, and what the old Den has beyond it.
Column {
    id: root
    property var win
    readonly property var page: Rt.state.page
    spacing: 20
    width: parent?.width ?? 0
    function find(key) { return scale.item?.find(key) ?? cards.find(key) }
    Loader { id: scale; active: root.page.name === "Hologram"; visible: active; width: parent.width; sourceComponent: StyleScale { win: root.win } }
    Loader { active: root.page.name === "Terminal"; visible: active; width: parent.width; sourceComponent: Terminal { win: root.win } }
    Loader { active: root.page.name === "Fyzen Explorer"; visible: active; width: parent.width; sourceComponent: Files { win: root.win } }
    Column {
        visible: root.page.kind === "everything"
        width: parent.width; spacing: 8
        Entry { id: filter; objectName: "filter"; width: parent.width; implicitHeight: 44; live: true; size: 15; hint: "blur, cursor, tearing…"; input.onTextEdited: Rt.call("filter", input.text) }
        Words { color: Look.dim; size: 12; text: filter.input.text.trim() ? (root.page.sections[0]?.rows.length ?? 0) + " found" : root.page.total ? root.page.total + " options. The ones you changed come first; type to find any other." : "Hyprland does not answer, so its options cannot be listed." }
    }
    Sections { id: cards; win: root.win; small: root.page.kind === "everything"; from: scale.active ? 5 : 2; but: scale.active ? ["Style"] : [] }
    Loader { active: root.page.name === "Hologram"; visible: active; width: parent.width; sourceComponent: Speech { win: root.win; a: root.win.part(cards.from + cards.count * 2) } }
    Frame {
        visible: root.page.kind === "old" || root.page.kind === "part"
        a: root.win.part(2 + cards.count * 2)
        width: parent.width; height: Math.max(words.height, 40) + 36
        Column {
            id: words
            x: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 5
            width: parent.width - open.width - 60
            Words { text: root.page.kind === "old" ? "This page is not here yet" : "There is more to this page"; size: 14 }
            Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; color: Look.dim; size: 11; text: root.page.kind === "old" ? "Mirai Den Legacy still has it. What you change there shows here as well." : "What is more than a row of settings is still in Mirai Den Legacy." }
        }
        Press { id: open; objectName: "old"; anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } words: "Open Legacy"; tone: "main"; onClicked: root.win.old(root.page.name) }
    }
}
