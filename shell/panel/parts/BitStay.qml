import QtQuick

// Keeps what leaves a list until it has folded up: `slots` are
// { key, item, leaving }, for a ScriptModel with objectProp "key".
QtObject {
    id: root
    required property var values
    required property string key
    property var slots: []
    property bool settled: false
    onValuesChanged: gather()
    Component.onCompleted: { gather(); Qt.callLater(() => root.settled = true) }
    function gather() {
        const now = Array.from(values).map(v => ({ key: v[root.key], item: v, leaving: false }));
        if (settled) slots.forEach((s, i) => { if (!now.some(n => n.key === s.key)) now.splice(Math.min(i, now.length), 0, { key: s.key, item: null, leaving: true }) });
        slots = now;
    }
    // Several may be done in the same moment, and callLater keeps only the last call.
    property var gone: []
    function forget(name) { gone.push(name); Qt.callLater(sweep) }
    function sweep() { const out = gone; gone = []; slots = slots.filter(s => !s.leaving || !out.includes(s.key)) }
}
