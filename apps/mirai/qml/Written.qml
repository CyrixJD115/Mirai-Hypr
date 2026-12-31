import QtQuick

// Words that come in as they are written. When others take their place, what is
// different is erased first.
Item {
    id: root
    property string text: ""
    property alias color: shown.color
    property alias font: shown.font
    property alias elide: shown.elide
    property alias title: shown.title
    property alias size: shown.size
    property var full: []
    property int n: 0
    /// The room of all of it, so that nothing beside it moves with every letter.
    implicitWidth: Math.ceil(all.advanceWidth) + 1
    implicitHeight: shown.implicitHeight || all.height
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    TextMetrics { id: all; font: shown.font; text: root.full.join("") }
    Words { id: shown; width: parent.width; text: root.n >= root.full.length ? root.full.join("") : root.full.slice(0, root.n).join("") }
    onTextChanged: change()
    Component.onCompleted: change()
    function change() {
        const to = Array.from(text);
        writing.stop();
        if (!Look.motion) { full = to; n = to.length; return }
        let same = 0;
        while (same < to.length && same < full.length && to[same] === full[same]) same++;
        const keep = Math.min(same, n);
        // Told now, because what they count changes on the way.
        erase.to = keep; erase.duration = time(n - keep);
        write.to = to.length; write.duration = time(to.length - keep);
        writing.start();
    }
    function time(letters) { return Math.min(Look.slow, letters * Look.quick * 0.12) }
    SequentialAnimation {
        id: writing
        NumberAnimation { id: erase; target: root; property: "n" }
        ScriptAction { script: root.full = Array.from(root.text) }
        NumberAnimation { id: write; target: root; property: "n" }
    }
}
