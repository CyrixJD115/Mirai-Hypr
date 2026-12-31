import QtQuick
import Quickshell
import qs.core
import qs.parts
import qs.menu
import qs.panel

// What a panel or a part does by itself: while the conditions of a rule hold, the
// options below them have other values. A line at its side says that it holds now.
Column {
    id: root
    required property var subject // the panel or part
    readonly property bool whole: !!subject && !!Panels.panel(subject.id)
    readonly property var rules: subject?.rules ?? []
    readonly property var options: whole ? Panels.catalog.panel.filter(o => !(subject.within && o.outer))
        : [...(Panels.kind(subject?.kind)?.options ?? []), ...Own.options(subject), ...Panels.catalog.part]
    readonly property var hiddenOpt: ({ key: "hidden", title: whole ? "Put the panel away" : "Put the part away", kind: "switch", default: false })
    function about(key) { return key === "hidden" ? hiddenOpt : options.find(o => o.key === key) ?? null }
    function value(key) { return key === "hidden" ? true : key.startsWith(Own.mark) ? Own.value(subject, key) : whole ? Panels.panelOpt(subject, key) : Panels.partOpt(subject, key) }
    function write(how) { const all = JSON.parse(JSON.stringify(rules)); how(all); Panels.setRules(subject.id, all) }
    /// The options there are, in the groups they have elsewhere.
    function menu(i) {
        const used = Object.keys(rules[i]?.set ?? {}), groups = [], out = []
        const row = o => ({ label: o.title, checked: used.includes(o.key), run: () => write(all => { all[i].set[o.key] = value(o.key) }) })
        for (const o of options) { const name = o.section ?? "Options"; let g = groups.find(g => g.name === name); if (!g) groups.push(g = { name: name, list: [] }); g.list.push(row(o)) }
        out.push(Object.assign(row(hiddenOpt), { glyph: "visibility_off" }), { line: true })
        for (const g of groups) out.push({ label: g.name, glyph: "tune", sub: g.list })
        return out
    }
    spacing: 10
    bottomPadding: 6

    Label {
        visible: !root.rules.length
        width: parent.width; wrapMode: Text.Wrap; track: 0.2
        text: root.whole ? "A rule sets this panel up otherwise while something holds: thinner on battery, away while a window has the whole screen, another colour at night."
            : "A rule sets this part up otherwise while something holds: away without music, seconds during work, in red when the processor is busy, or while the pointer is on another part."
    }
    Repeater {
        model: root.rules.length
        Rectangle {
            id: one
            radius: Style.between(0, 12)
            required property int index
            objectName: "rule:" + index
            readonly property var it: root.rules[index] ?? ({ when: [], set: {} })
            readonly property bool holds: it.when.length > 0 && Facts.hold(it.when)
            width: root.width; height: inside.height + 20
            color: Qt.alpha(Theme.neon, holds ? 0.07 : 0.02)
            border { width: 1; color: Qt.alpha(holds ? Theme.neon : Theme.steel, holds ? 0.6 : 0.8) }
            Behavior on color { ColorAnimation { duration: Theme.slow } }
            Behavior on border.color { ColorAnimation { duration: Theme.slow } }
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: Theme.slow } }
            Column {
                id: inside
                x: 10; y: 8; width: parent.width - 20
                spacing: 4
                Item {
                    width: parent.width; height: 28
                    Title { width: parent.width - 34; height: parent.height; text: one.holds ? "While · holds now" : "While"; tone: one.holds ? Theme.neon : Theme.dim }
                    Glyph { objectName: "rule-remove:" + one.index; anchors.right: parent.right; implicitWidth: 30; implicitHeight: 28; symbol: "delete"; size: 15; danger: true; onClicked: Qt.callLater(i => root.write(all => { all.splice(i, 1) }), one.index) }
                }
                Conds { width: parent.width; conds: one.it.when; onChanged: c => root.write(all => { all[one.index].when = c }) }
                Title { width: parent.width; height: 26; text: "It is"; tone: Theme.dim }
                Repeater {
                    model: ScriptModel { values: Object.keys(one.it.set) }
                    Item {
                        id: line
                        required property string modelData
                        readonly property var about: root.about(modelData)
                        width: inside.width; height: control.implicitHeight
                        Control { id: control; width: parent.width - 32; roomy: true; about: line.about ?? ({ title: line.modelData, kind: "" }); value: one.it.set[line.modelData]; onChanged: v => root.write(all => { all[one.index].set[line.modelData] = v }) }
                        Glyph { anchors.right: parent.right; implicitWidth: 28; implicitHeight: 32; symbol: "close"; size: 15; onClicked: Qt.callLater(k => root.write(all => { delete all[one.index].set[k] }), line.modelData) }
                    }
                }
                Choose { objectName: "rule-set:" + one.index; width: parent.width; symbol: "add"; faint: true; title: "What is otherwise"; text: "Change an option"; rows: () => root.menu(one.index) }
            }
        }
    }
    TextButton { objectName: "rule-add"; height: 34; width: parent.width; text: root.rules.length ? "Another rule" : "Add a rule"; size: 11; enabled: root.rules.length < 24; onClicked: root.write(all => { all.push({ when: [], set: {} }) }) }
}
