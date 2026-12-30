import QtQuick
import Rt

// The panels: where they are, what stands in them, and every option of the one
// that is chosen. The catalog says which options there are.
Column {
    id: root
    property var win
    readonly property var o: Rt.state.panels ?? ({ all: [], screens: [] })
    readonly property var catalog: Rt.state.catalog
    readonly property var home: o.all[o.home] ?? null
    readonly property var part: home?.parts.find(q => q.key === o.picked) ?? null
    readonly property var sort: part ? kind(part.sort) : null
    readonly property var me: part ?? home
    property bool adding: false
    spacing: 20
    width: parent?.width ?? 0

    function kind(name) { return catalog?.parts?.find(k => k.name === name) ?? { name: name, title: name, symbol: "extension", options: [], help: "This part is not in the catalog", category: "" } }
    function pick(id) { win.ask("pick", id) }
    function set(key, value) { const id = me.key; win.latest(id + "/" + key, () => win.panel({ do: "set", id: id, key: key, value: value }, true)) }
    function find(key) {
        for (let i = 0; i < groups.count; i++) { const row = groups.itemAt(i)?.find(key); if (row) return row }
        return rest.item?.find(key) ?? null;
    }

    // ---- no panels yet ----
    Frame {
        visible: root.o.problem !== "" || !root.o.all.length
        a: root.win.part(1)
        width: parent.width; height: none.height + 40
        Column {
            id: none
            x: 20; y: 20; width: parent.width - 40; spacing: 12
            Words { text: root.o.problem ? "The catalog of panels cannot be read" : "There are no panels yet"; font.pixelSize: 14 }
            Words { width: parent.width; wrapMode: Text.WordWrap; color: Look.dim; font.pixelSize: 11; text: root.o.problem || "They can be made from the bar and the dock as you had set them, or you begin with an empty one." }
            Row {
                visible: !root.o.problem; spacing: 8
                Press { objectName: "adopt"; words: "From my bar and dock"; tone: "main"; onClicked: root.win.ask("adopt") }
                Press { words: "An empty one"; onClicked: root.win.panel({ do: "add", name: "Panel" }) }
            }
        }
    }

    // ---- the plan ----
    Column {
        visible: root.o.all.length > 0
        width: parent.width; spacing: 9
        Words { leftPadding: 18; caps: true; text: root.o.screens.length > 1 ? "Your screens" : "Your screen"; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.win.part(1)) }
        Frame {
            a: root.win.part(1)
            width: parent.width; height: plan.height + tabs.height + 48
            Plan { id: plan; objectName: "plan"; x: 18; y: 18; width: parent.width - 36; win: root.win; onPicked: id => root.pick(id) }
            Flow {
                id: tabs
                x: 14; y: plan.y + plan.height + 12; width: parent.width - 28; spacing: 4
                Repeater {
                    model: root.o.all.length
                    Press {
                        required property int index
                        readonly property var p: root.o.all[index]
                        objectName: "panel " + p?.key
                        words: p?.name ?? ""
                        tone: root.o.home === index ? "main" : "quiet"
                        hint: p?.within ? "In a drawer" : p?.on.length ? "On " + p.on.join(", ") : "On no screen now"
                        onClicked: root.pick(p.key)
                    }
                }
                Press { objectName: "new"; glyph: "\u{F0415}"; words: "New"; onClicked: root.win.panel({ do: "add", name: "Panel" }) }
                Repeater { // whole arrangements, where there are several
                    model: root.o.profiles?.length > 1 ? root.o.profiles.length : 0
                    Press {
                        required property int index
                        readonly property string name: root.o.profiles[index] ?? ""
                        objectName: "profile " + name
                        words: name; hint: "Go to this profile"; symbol: "switch_account"
                        tone: root.o.profile === name ? "main" : "quiet"
                        onClicked: root.win.ask("profile", name)
                    }
                }
                Press { objectName: "edit"; symbol: "edit"; words: "Edit on the desktop"; onClicked: root.win.ask("edit") }
            }
            Words { visible: !root.o.seen; anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 12 } text: "Hyprland does not answer: this screen is made up"; color: Look.dim; font.pixelSize: 10 }
        }
    }

    // ---- the parts of the chosen one ----
    Column {
        visible: !!root.home
        width: parent.width; spacing: 9
        Words { leftPadding: 18; caps: true; text: "What stands in it"; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.win.part(3)) }
        Frame {
            a: root.win.part(3)
            width: parent.width; height: strip.height + 36
            Column {
                id: strip
                x: 18; y: 18; width: parent.width - 36; spacing: 12
                Item {
                    width: parent.width; height: 32
                    Entry { width: Math.min(260, parent.width - 230); value: root.home?.name ?? ""; hint: "Name"; onDone: words => root.win.panel({ do: "set", id: root.home.key, key: "name", value: words }) }
                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        Press { objectName: "add"; glyph: root.adding ? "\u{F0143}" : "\u{F0415}"; words: "Add a part"; tone: root.adding ? "main" : "quiet"; onClicked: root.adding = !root.adding }
                        Press { objectName: "copy panel"; glyph: "\u{F018F}"; hint: "Another panel like it"; onClicked: root.win.panel({ do: "copy", id: root.home.key }) }
                        Press { objectName: "remove panel"; glyph: "\u{F0A7A}"; hint: "Remove this panel"; tone: "danger"; onClicked: root.win.remove(root.home.key) }
                    }
                }
                Fold {
                    shown: root.adding
                    Loader { active: parent.parent.visible; width: parent.width; sourceComponent: Adder { page: root } }
                }
                Chips { page: root; width: parent.width }
                Words { visible: !root.home?.parts.length; text: "Nothing yet. Add a part."; color: Look.dim }
                Words { visible: root.home?.parts.length > 1; text: "Drag to move, or Alt with the arrow keys."; color: Look.fade(Look.dim, 0.7); font.pixelSize: 10 }
            }
        }
    }

    // ---- the options ----
    readonly property var ofPanel: (catalog?.panel ?? []).filter(o => !(home?.within && o.outer)) // a drawer is where its panel is
    readonly property var options: part ? [...(sort?.options ?? []).map(o => Object.assign({ section: sort.title }, o)), ...(catalog?.part ?? [])] : home ? ofPanel : []
    readonly property var names: [...new Set(options.map(o => o.section))]
    Item {
        visible: !!root.me
        width: parent.width; height: 34
        opacity: Look.ramp(0.3, 0.8, root.win.part(5))
        Row {
            x: 18; spacing: 10; anchors.verticalCenter: parent.verticalCenter
            Text { visible: !!root.part; text: root.sort?.symbol ?? ""; color: Look.accent; font { family: Look.symbols; pixelSize: 22 } anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.verticalCenter: parent.verticalCenter; spacing: 1
                Words { text: root.sort ? root.sort.title : root.home?.name ?? ""; font.pixelSize: 16 }
                Words { text: root.sort ? root.sort.help : "The panel itself"; color: Look.dim; font.pixelSize: 10 }
            }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 2
            Press { visible: !!root.part; words: "The panel"; glyph: "\u{F0143}"; onClicked: root.pick(root.home.key) }
            Press { objectName: "as made"; visible: enabled; enabled: (root.me?.set.length ?? 0) > 0; glyph: "\u{F0450}"; hint: "All of it back to the default"; onClicked: root.win.panel({ do: "reset", id: root.me.key }) }
            Press { objectName: "copy part"; visible: !!root.part; glyph: "\u{F018F}"; hint: "Another one beside it"; onClicked: root.win.panel({ do: "copy", id: root.part.key }) }
            Press { objectName: "remove part"; visible: !!root.part; glyph: "\u{F0A7A}"; tone: "danger"; hint: "Remove it"; onClicked: root.win.remove(root.part.key) }
        }
    }
    Repeater {
        id: groups
        model: root.names.length
        Column {
            id: group
            required property int index
            readonly property string name: root.names[index] ?? ""
            readonly property var mine: root.options.filter(o => o.section === name)
            function find(key) { for (let i = 0; i < lines.count; i++) if (lines.itemAt(i)?.key === key) return lines.itemAt(i); return null }
            width: root.width; spacing: 9
            visible: mine.length > 0
            Words { leftPadding: 18; caps: true; text: group.name; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.win.part(6 + group.index)) }
            Frame {
                a: root.win.part(6 + group.index)
                width: parent.width; height: inside.height + 14
                Column {
                    id: inside
                    x: 7; y: 7; width: parent.width - 14
                    Repeater {
                        id: lines
                        model: group.mine.length
                        Fold {
                            id: fold
                            required property int index
                            readonly property var s: group.mine[index] ?? ({ key: "" })
                            readonly property string key: s.key
                            readonly property alias line: line
                            shown: !s.when || root.me?.v[s.when[0]] === s.when[1]
                            Column {
                                width: parent.width
                                Line {
                                    id: line
                                    s: fold.s; v: root.me?.v[fold.key]; changed: root.me?.set.includes(fold.key) ?? false
                                    onChosen: value => root.set(fold.key, value)
                                    onReset: root.win.panel({ do: "reset", id: root.me.key, key: fold.key })
                                }
                                Fold { // which ones, when they are chosen by hand
                                    shown: !root.part && fold.key === "where" && root.home?.v.where === "chosen"
                                    Row {
                                        x: 18; height: 40; spacing: 4
                                        Repeater {
                                            model: root.o.screens.length
                                            Press {
                                                required property int index
                                                readonly property string name: root.o.screens[index]?.name ?? ""
                                                readonly property bool on: root.home?.screens.includes(name) ?? false
                                                words: name; tone: on ? "main" : "quiet"
                                                onClicked: root.win.panel({ do: "set", id: root.home.key, key: "screens", value: on ? root.home.screens.filter(n => n !== name) : [...root.home.screens, name] })
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Words {
        visible: (root.me?.rules ?? 0) > 0
        leftPadding: 18; color: Look.dim; font.pixelSize: 11
        text: root.me?.rules === 1 ? "A rule changes some of this by itself. Edit it on the desktop." : `${root.me?.rules} rules change some of this by themselves. Edit them on the desktop.`
    }
    // What holds for all panels is an ordinary page of settings.
    Loader {
        id: rest
        width: parent.width
        sourceComponent: Column {
            width: root.width; spacing: 20
            function find(key) { for (let i = 0; i < cards.count; i++) { const row = cards.itemAt(i)?.find(key); if (row) { if (row.s.deep) cards.itemAt(i).open = true; return row } } return null }
            Repeater {
                id: cards
                model: Rt.state.page.sections.length
                Section { required property int index; win: root.win; section: Rt.state.page.sections[index] ?? { name: "", rows: [] }; a: root.win.part(10 + index) }
            }
        }
    }
}
