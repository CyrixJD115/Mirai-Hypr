import QtQuick
import Rt
import ".."

// Every kind of widget, by what it is for, and how many of each are there already.
Column {
    id: root
    property var win
    property var o
    spacing: 10
    Words { caps: true; text: root.o.game ? "Add to the Game Bar" : "Add to the desktop"; color: Look.dim }
    Note { visible: !root.o.groups.length; busy: !root.o.seen; text: root.o.seen ? "There are no widgets here." : "Reading the widgets…" }
    Repeater {
        id: groups
        model: root.o.groups.length
        Fold {
            id: group
            required property int index
            readonly property var g: root.o.groups[index] ?? { name: "", all: [] }
            shown: g.all.some(k => k.fits)
            Row {
                width: root.width
                Words { width: 104; topPadding: 9; elide: Text.ElideRight; text: group.g.name; color: Look.dim; font.pixelSize: 11 }
                Flow {
                    width: parent.width - 104; spacing: 4; bottomPadding: 4
                    Repeater {
                        model: group.g.all.length
                        Press {
                            required property int index
                            readonly property var one: group.g.all[index] ?? { name: "", title: "", symbol: "", help: "", count: 0, fits: false, own: false }
                            objectName: "add " + one.name
                            symbol: one.symbol || "widgets"; words: one.title + (one.count ? " " + one.count : "")
                            tone: one.count ? "main" : "quiet"
                            hint: (one.own ? "Yours" : "") + (one.own && one.help ? " · " : "") + one.help
                            opacity: one.fits ? 1 : 0.25
                            Behavior on opacity { NumberAnimation { duration: Look.quick } }
                            onClicked: root.win.ask("widgets.add", one.name).then(id => { if (id) root.added(id) })
                        }
                    }
                }
            }
        }
    }
    signal added(string id)
    Words { visible: root.o.seen && root.o.groups.length > 0 && !root.o.groups.some(g => g.all.some(k => k.fits)); text: "No kind of widget by that name."; color: Look.dim; font.pixelSize: 12 }
    Repeater {
        model: root.o.broken.length
        Field {
            required property int index
            readonly property var one: root.o.broken[index] ?? { name: "", why: "" }
            title: one.name; tone: Look.danger; help: one.why
            Press { objectName: "broken " + parent.parent.one.name; glyph: "\u{F024B}"; words: "Its folder"; onClicked: root.win.ask("widgets.folder", parent.parent.one.name) }
        }
    }
}
