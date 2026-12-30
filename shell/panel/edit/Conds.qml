import QtQuick
import qs.core
import qs.parts
import qs.menu
import qs.panel

// Conditions that all have to hold: what, how, and with what it is compared.
Column {
    id: root
    property var conds: []
    property string more: "Add a condition"
    signal changed(var conds)
    readonly property var facts: Panels.catalog.facts ?? []
    function fact(key) { return facts.find(f => f.key === key) ?? null }
    function fresh(f) { return { what: f.key, how: f.ops[0][0], value: f.default } }
    function put(i, patch) { const all = JSON.parse(JSON.stringify(conds)); all[i] = Object.assign(all[i], patch); changed(all) }
    function menu(chosen, pick) { return facts.map(f => ({ label: f.title, glyph: f.symbol ?? "help", checked: f.key === chosen, run: () => pick(f) })) }
    spacing: 4
    Repeater {
        model: root.conds.length // by place, so that a field keeps the keyboard while one types
        Item {
            id: one
            required property int index
            readonly property var it: root.conds[index] ?? ({ what: "", how: "", value: "" })
            readonly property var about: root.fact(it.what)
            readonly property bool holds: Facts.holds(it)
            width: root.width
            height: value.y + value.height
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: Theme.slow } }
            Rectangle { x: 0; y: 2; width: 2; height: parent.height - 4; color: one.holds ? Theme.neon : Theme.steel; Behavior on color { ColorAnimation { duration: Theme.slow } } }
            Choose {
                id: what
                objectName: "cond:" + one.index
                x: 8; width: parent.width - 8 - bin.width - (how.visible ? how.width + 4 : 0)
                title: "When"; text: one.about?.title ?? one.it.what
                rows: () => root.menu(one.it.what, f => root.put(one.index, root.fresh(f)))
            }
            Choose {
                id: how
                visible: (one.about?.ops.length ?? 0) > 1
                anchors { right: bin.left; top: parent.top }
                title: "How"; text: one.about?.ops.find(o => o[0] === one.it.how)?.[1] ?? one.it.how
                rows: () => (one.about?.ops ?? []).map(o => ({ label: o[1], checked: o[0] === one.it.how, run: () => root.put(one.index, { how: o[0] }) }))
            }
            Glyph { id: bin; objectName: "cond-remove:" + one.index; anchors.right: parent.right; implicitWidth: 30; implicitHeight: 32; symbol: "close"; size: 15; onClicked: Qt.callLater(i => root.changed(root.conds.filter((_, k) => k !== i)), one.index) }
            Item {
                id: value
                x: 8; y: 34; width: parent.width - 8
                height: parts.visible ? 34 : Math.max(0, (field.item?.implicitHeight ?? 0) + field.y)
                Loader {
                    id: field
                    // These have their title above, and need none here.
                    y: ["text", "choice"].includes(one.about?.kind) ? -24 : 0
                    width: parent.width
                    active: !!one.about && !parts.visible
                    sourceComponent: Control { width: value.width; roomy: true; about: Object.assign({}, one.about, { title: one.about?.kind === "switch" ? "Yes" : "" }); value: one.it.value; onChanged: v => root.put(one.index, { value: v }) }
                }
                Choose { // a part, by its name
                    id: parts
                    visible: one.it.what === "pointed"
                    width: parent.width
                    title: "Part"
                    text: { const q = Panels.part(one.it.value); return q ? `${Edit.name(q)} · ${Panels.panel(Panels.home(q.id))?.name ?? ""}` : Panels.kind(one.it.value)?.title ?? (one.it.value || "Choose one") }
                    rows: () => Panels.layout.panels.filter(p => p.parts.length).map(p => ({ label: p.name, glyph: "space_dashboard", sub: p.parts.map(q => ({ label: Edit.name(q), glyph: Panels.kind(q.kind)?.symbol ?? "extension", checked: q.id === one.it.value, run: () => root.put(one.index, { value: q.id }) })) }))
                }
            }
        }
    }
    Choose { objectName: "cond-add"; width: root.width; symbol: "add"; faint: true; title: "When"; text: root.conds.length ? "And only when…" : root.more; rows: () => root.menu("", f => root.changed([...JSON.parse(JSON.stringify(root.conds)), root.fresh(f)])) }
}
