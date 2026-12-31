import QtQuick
import Rt

// The settings of the page that is open, section by section.
Column {
    id: root
    property var win
    /// Where in the order of the page the first of them arrives.
    property int from: 2
    /// Only these sections, or all but those: for a page that puts them in several places.
    property var only: null
    property var but: []
    /// Settings that the page shows in another way.
    property var without: []
    property bool small: false
    /// Something more in each row, see `Line`.
    property Component beside: null
    readonly property alias count: cards.count
    readonly property var page: Rt.state.page
    readonly property var shown: {
        const mine = (page.sections ?? []).filter(s => (only === null || only.includes(s.name)) && !but.includes(s.name));
        if (!without.length) return mine;
        const left = mine.map(s => { const rows = s.rows.filter(r => !without.includes(r.key)); return { name: s.name, rows: rows, deep: rows.filter(r => r.deep).length } });
        return left.filter(s => s.rows.length);
    }
    width: parent?.width ?? 0
    spacing: 20
    visible: cards.count > 0
    function find(key) {
        for (let i = 0; i < cards.count; i++) {
            const row = cards.itemAt(i)?.find(key);
            if (row) { if (row.s.deep) cards.itemAt(i).open = true; return row }
        }
        return null;
    }
    Repeater {
        id: cards
        model: root.shown.length
        Section {
            required property int index
            win: root.win
            section: root.shown[index] ?? { name: "", rows: [] }
            small: root.small; beside: root.beside
            a: root.win.part(root.from + index * 2)
        }
    }
}
