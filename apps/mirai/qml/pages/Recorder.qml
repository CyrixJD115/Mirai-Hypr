import QtQuick
import Rt
import ".."

// Listens to keys instead of Hyprland, and says whose they are. It ends with the
// keys, with Escape, after a while, and as soon as nobody looks at it.
FocusScope {
    id: root
    property var win
    /// The shortcut that wants the keys; nothing for a new one.
    property string wants: ""
    property string what: ""            // what it does, in small words
    property bool ending: true          // asks before it hands them over
    readonly property bool listening: phase === "listening"
    property string phase: ""           // listening, heard
    property var got: ({ keys: "", caps: [], owner: "" })
    property var held: []
    property int down: 0                // still pressed: a held Return must not press a button
    property bool alone: true           // Hyprland is silent
    property string note: ""
    readonly property int most: 10      // seconds; Hyprland waits 12
    property real rest: 1
    signal heard(var got)
    signal keep(string keys)
    signal gone()

    implicitHeight: stage.height
    height: implicitHeight
    function begin() {
        got = { keys: "", caps: [], owner: "" }; held = []; note = ""; down = 0; rest = 1;
        phase = "listening";
        ear.forceActiveFocus(Qt.OtherFocusReason);
        Rt.call("keys.listen", true).then(ok => alone = ok, e => alone = false);
        limit.restart();
    }
    /// Without keys. Whoever opened it folds it away.
    function stop() {
        if (listening) Rt.call("keys.listen", false).catch(() => {});
        const was = phase;
        phase = ""; limit.stop();
        if (was) gone();
    }
    Component.onDestruction: if (listening) Rt.call("keys.listen", false).catch(() => {})
    // Hyprland may take the focus away and give it back in the same moment.
    Timer { running: root.listening && !root.win.active; interval: 200; onTriggered: root.stop() }
    SequentialAnimation {
        id: limit
        NumberAnimation { target: root; property: "rest"; from: 1; to: 0; duration: root.most * 1000 }
        ScriptAction { script: if (root.listening) root.stop() }
    }

    readonly property var signs: ({ [Qt.Key_Meta]: "Super", [Qt.Key_Super_L]: "Super", [Qt.Key_Super_R]: "Super", [Qt.Key_Control]: "Ctrl", [Qt.Key_Alt]: "Alt", [Qt.Key_Shift]: "⇧" })
    function with_(mods) { return [[Qt.MetaModifier, "Super"], [Qt.ControlModifier, "Ctrl"], [Qt.AltModifier, "Alt"], [Qt.ShiftModifier, "⇧"]].filter(m => mods & m[0]).map(m => m[1]) }
    function press(event) {
        const sign = signs[event.key];
        if (sign) { held = [...with_(event.modifiers).filter(s => s !== sign), sign]; return }
        held = with_(event.modifiers);
        if (event.key === Qt.Key_Escape && !held.length) { stop(); return }
        const place = event.nativeScanCode, key = event.key;
        down = key;
        Rt.call("keys.press", [{ key: key, scan: place, mods: event.modifiers }, wants]).then(r => {
            if (!listening) return;
            if (!r) { note = "Hyprland has no name for this key"; return }
            got = r; phase = "heard"; limit.stop();
            heard(r);
            ready();
        }, e => { note = e.message });
    }

    /// Once nothing is pressed any more, Return keeps them.
    function ready() { if (phase === "heard" && !down && ending) yes.forceActiveFocus(Qt.OtherFocusReason) }

    Column {
        id: stage
        width: parent.width; spacing: 14
        Item {
            id: ear
            objectName: "ear"
            width: parent.width; height: 74
            focus: true
            Accessible.role: Accessible.StaticText
            Accessible.name: root.listening ? "Press the keys. Escape cancels." : root.got.caps.join(" + ")
            // Also what is a shortcut of this window.
            Keys.onShortcutOverride: event => event.accepted = root.listening
            Keys.onPressed: event => {
                if (root.listening) { event.accepted = true; if (!event.isAutoRepeat) root.press(event) }
                else if (root.down) event.accepted = event.isAutoRepeat || event.key === root.down;
            }
            Keys.onReleased: event => {
                if (event.isAutoRepeat) return;
                const sign = root.signs[event.key];
                if (sign) root.held = root.held.filter(s => s !== sign);
                if (event.key === root.down) { root.down = 0; root.ready() }
            }
            Rectangle {
                anchors.fill: parent
                radius: Look.round(10)
                color: Look.fade(Look.accent, root.listening ? 0.05 : 0.02)
                border { width: 1; color: Look.fade(Look.accent, root.listening ? 0.55 : 0.22) }
                Behavior on color { ColorAnimation { duration: Look.quick } }
                Behavior on border.color { ColorAnimation { duration: Look.quick } }
            }
            Item { // how much time is left
                visible: opacity > 0
                opacity: root.listening ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Look.quick } }
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
                height: 2
                Rectangle { width: parent.width * (Look.motion ? root.rest : Math.ceil(root.rest * root.most) / root.most); height: 2; color: Look.fade(Look.accent, 0.7) }
            }
            Row { // each lights up while it is held
                anchors.centerIn: parent
                spacing: 14
                opacity: root.listening ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Look.quick } }
                Keycaps { caps: ["Super", "Ctrl", "Alt", "⇧"]; held: root.held; size: 14 }
                Words { anchors.verticalCenter: parent.verticalCenter; text: "and a key…"; color: Look.accent; font.pixelSize: 15 }
            }
            Keycaps {
                anchors.centerIn: parent
                objectName: "heard"
                caps: root.got.caps; size: 17; lit: true
                tone: root.got.owner ? Look.danger : Look.accent
                opacity: root.phase === "heard" ? 1 : 0
                visible: opacity > 0
                scale: root.phase === "heard" ? 1 : 0.92
                Behavior on opacity { NumberAnimation { duration: Look.quick } }
                Behavior on scale { NumberAnimation { duration: Look.slow; easing.type: Easing.OutCubic } }
            }
        }
        Item {
            width: parent.width; height: Math.max(said.height, buttons.height)
            Column {
                id: said
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - buttons.width - 16; spacing: 4
                Words {
                    objectName: "whose"
                    width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 12
                    color: root.phase === "heard" && root.got.owner ? Look.danger : Look.dim
                    text: root.phase === "heard" ? (root.got.owner ? `${root.got.owner} has these keys now. It will lose them.` : "Free to use.") : root.note ? root.note : root.alone ? "Escape alone cancels." : "Hyprland does not answer. It may act on these keys as well."
                }
                Words { visible: text; width: parent.width; elide: Text.ElideRight; mono: true; text: root.what; color: Look.fade(Look.dim, 0.7); font.pixelSize: 11 }
            }
            Row {
                id: buttons
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 4
                Press { objectName: "again"; words: "Again"; enabled: root.phase === "heard"; onClicked: root.begin() }
                Press { objectName: "cancel keys"; words: "Cancel"; onClicked: root.stop() }
                Press { id: yes; objectName: "keep keys"; visible: root.ending; words: root.got.owner ? "Take them" : "Keep"; glyph: "\u{F012C}"; tone: "main"; enabled: root.phase === "heard"; onClicked: root.keep(root.got.keys) }
            }
        }
    }
    Keys.onEscapePressed: event => { if (root.phase) root.stop(); else event.accepted = false }
}
