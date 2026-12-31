import QtQuick
import Rt

// What a page of its own begins with. What is in it stands one below the other.
// Whoever has `Sections` in it names them in `rows`, so that search finds them.
Column {
    id: root
    property var win
    property list<Sections> rows
    /// What stands on top instead, while the page shows something within it.
    property string name: ""
    property string large: ""
    width: parent?.width ?? 0
    spacing: 20
    /// The row of a setting: something with a `line` to light up, or null.
    function find(key) {
        for (const s of rows) { const row = s.find(key); if (row) return row }
        return null;
    }
}
