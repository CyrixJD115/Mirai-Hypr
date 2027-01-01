import QtQuick
import Rt
import "../den"

// The film that was made: to look at, to cut at both ends, and to keep as what is wanted.
FocusScope {
    id: root
    property var win
    property Studio studio
    readonly property var o: Rt.state.reel ?? ({ file: "", name: "", bytes: 0, seconds: 0, kind: "" })
    readonly property var can: Rt.state.can ?? ({})
    property var strip: []
    property real from: 0
    property real to: o.seconds
    readonly property bool cut: from > 0.05 || to < o.seconds - 0.05
    readonly property bool still: o.kind === "gif"
    property string working: ""     // what is being made of it
    property real done: 0
    property real a: 0
    focus: true
    Behavior on a { NumberAnimation { duration: Look.opening * 1.3 } }
    function part(i) { return Look.opening ? Math.max(0, Math.min(1, root.a * 1.45 - i * 0.15)) : 1 }
    Component.onCompleted: { win.width = 900; win.height = 660; a = 1; forceActiveFocus(); look() }
    onOChanged: look()
    property string looked: ""
    function look() {
        if (!o.file || o.file === looked) return;
        looked = o.file; from = 0; to = Qt.binding(() => o.seconds); strip = [];
        if (can.ffmpeg && o.seconds > 0) asked = Rt.latest("film.strip", [o.file, 9], "strip");
    }
    property var asked: null
    Connections { target: Rt; function onProgress(request, data) { if (request === root.asked) root.strip = data; else if (request === root.making) root.done = data } }
    property var making: null
    function time(s) { return Math.floor(s / 60) + ":" + (s % 60).toFixed(1).padStart(4, "0") }
    function bytes(n) { return n >= 1e9 ? (n / 1e9).toFixed(2) + " GB" : n >= 1e6 ? (n / 1e6).toFixed(1) + " MB" : Math.round(n / 1e3) + " kB" }
    function make(what, name, args, then) {
        if (working) return;
        working = what; done = 0;
        making = Rt.call(name, args);
        making.then(r => { working = ""; if (then) then(r) }, e => { working = ""; win.say(e.message, true) });
    }
    function turn(kind) { make(kind.toUpperCase(), "film.turn", [o.file, kind], file => { win.say("Saved as " + file); last = file }) }
    property string last: ""
    function crop() { make("Cut", "film.cut", [o.file, from, to], file => win.say("Saved as " + file)) }
    function trash() {
        win.confirm({ title: "Throw the film away?", text: o.name + " goes to the trash.", yes: "Throw away", no: "Keep it", danger: true }).then(yes => { if (yes) win.ask("trash", o.file).then(() => win.leave()) });
    }
    Keys.onPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier, p = player.item;
        if (event.key === Qt.Key_Escape) win.close();
        else if (event.key === Qt.Key_Space) p?.toggle();
        else if (event.key === Qt.Key_Left) p?.seek(p.at - (event.modifiers & Qt.ShiftModifier ? 5 : 1));
        else if (event.key === Qt.Key_Right) p?.seek(p.at + (event.modifiers & Qt.ShiftModifier ? 5 : 1));
        else if (event.key === Qt.Key_I && p) from = Math.min(p.at, to - 0.2);
        else if (event.key === Qt.Key_O && p) to = Math.max(p.at, from + 0.2);
        else if (ctrl && event.key === Qt.Key_C) copy();
        else if (event.key === Qt.Key_Delete) trash();
        else return;
        event.accepted = true;
    }
    function copy() { win.ask("film.copy", o.file).then(() => win.say("The film is copied")) }

    Backdrop { anchors.fill: parent; pulse: Pulse { wanted: false } goal: Qt.vector4d(48, 44, 17, 0.9); Component.onCompleted: enter() }
    Item {
        anchors { left: parent.left; right: buttons.left; top: parent.top }
        height: 84
        DragHandler { target: null; onActiveChanged: if (active) root.Window.window.startSystemMove() }
        Column {
            x: 92; y: 24; spacing: 5; width: parent.width - 100
            Small { width: parent.width; elide: Text.ElideMiddle; text: root.o.name; px: 18; font.weight: Font.Light }
            Small { mono: true; color: Look.dim; text: root.time(root.o.seconds) + " · " + root.bytes(root.o.bytes) }
        }
    }
    Row {
        id: buttons
        anchors { right: parent.right; top: parent.top; margins: 10 }
        Key { objectName: "close"; glyph: "\u{F0156}"; words: "Close"; key: "Esc"; onClicked: root.win.close() }
    }
    Frame {
        id: view
        a: root.part(0)
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: track.top; leftMargin: 28; rightMargin: 28; topMargin: 90; bottomMargin: 16 }
        Loader {
            id: player
            anchors { fill: parent; margins: 8 }
            active: !root.still && root.o.file !== ""
            source: "Player.qml"
            onLoaded: { item.source = Qt.binding(() => "file://" + encodeURI(root.o.file).replace(/#/g, "%23").replace(/[?]/g, "%3F")); item.from = Qt.binding(() => root.from); item.to = Qt.binding(() => root.to) }
        }
        AnimatedImage { anchors { fill: parent; margins: 8 } visible: root.still; source: root.still && root.o.file ? "file://" + root.o.file : ""; fillMode: Image.PreserveAspectFit; playing: Look.motion }
        // Without a player, or as long as it has nothing: a picture out of the film.
        Image { anchors { fill: parent; margins: 8 } visible: !root.still && !(player.item?.there ?? false); source: root.strip.length ? "file://" + root.strip[0] : ""; fillMode: Image.PreserveAspectFit }
        Tap {
            id: go
            objectName: "play"
            anchors.fill: parent
            Accessible.name: player.item?.playing ? "Pause" : "Play"
            onClicked: { root.forceActiveFocus(); if (player.item?.there) player.item.toggle(); else root.win.ask("film.play", root.o.file) }
            Frame {
                anchors.centerIn: parent; width: 72; height: 72; small: true; solid: 0.8; lit: go.hot ? 1 : 0
                a: root.a > 0.9 && !(player.item?.playing ?? false) && !root.still ? 1 : 0
                Behavior on a { NumberAnimation { duration: Look.opening * 0.5 } }
                Glyph { anchors.centerIn: parent; text: "\u{F040A}"; size: 34; color: Look.accent }
            }
        }
    }

    // ---- where it begins and ends ----

    Item {
        id: track
        anchors { left: parent.left; right: parent.right; bottom: foot.top; leftMargin: 40; rightMargin: 40; bottomMargin: 14 }
        height: root.can.ffmpeg && root.o.seconds > 0 ? 82 : 0
        visible: height > 0
        opacity: root.part(1)
        readonly property real k: width / Math.max(0.01, root.o.seconds)
        Row {
            Repeater {
                model: 9
                Rectangle {
                    required property int index
                    width: track.width / 9; height: 52; color: Look.fade(Look.line, 0.12); clip: true
                    Image { anchors.fill: parent; source: root.strip[index] ? "file://" + root.strip[index] : ""; fillMode: Image.PreserveAspectCrop; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.slow } } }
                }
            }
        }
        MouseArea { width: parent.width; height: 52; preventStealing: true; function go(x) { player.item?.seek(Math.max(0, Math.min(root.o.seconds, x / track.k))) } onPressed: m => go(m.x); onPositionChanged: m => go(m.x) }
        Rectangle { width: root.from * track.k; height: 52; color: Look.ink; opacity: 0.72 }
        Rectangle { x: root.to * track.k; width: track.width - x; height: 52; color: Look.ink; opacity: 0.72 }
        Rectangle { x: root.from * track.k; width: (root.to - root.from) * track.k; height: 52; color: "transparent"; border { width: 2; color: Look.accent } }
        Rectangle { visible: player.item?.there ?? false; x: Math.min(track.width - 2, (player.item?.at ?? 0) * track.k); y: -4; width: 2; height: 60; color: Look.fg }
        component End: Rectangle {
            id: end
            property real value
            property string name
            signal moved(real v)
            x: value * track.k - width / 2; y: -3; width: 12; height: 58; radius: Look.round(6)
            color: grab.containsMouse || grab.pressed || activeFocus ? Look.accent : Look.mix(Look.bg, Look.accent, 0.55)
            Behavior on color { ColorAnimation { duration: Look.quick } }
            Rectangle { anchors.centerIn: parent; width: 2; height: 18; radius: 1; color: Look.ink }
            activeFocusOnTab: true
            Accessible.role: Accessible.Slider; Accessible.name: name
            Keys.onLeftPressed: moved(value - 0.1)
            Keys.onRightPressed: moved(value + 0.1)
            MouseArea { id: grab; objectName: end.name; anchors { fill: parent; margins: -6 } hoverEnabled: true; preventStealing: true; cursorShape: Qt.SizeHorCursor; onPositionChanged: m => { if (pressed) { const v = mapToItem(track, m.x, 0).x / track.k; end.moved(v); player.item?.seek(v) } } }
        }
        End { name: "begin"; value: root.from; onMoved: v => root.from = Math.max(0, Math.min(root.to - 0.2, v)) }
        End { name: "end"; value: root.to; onMoved: v => root.to = Math.min(root.o.seconds, Math.max(root.from + 0.2, v)) }
        Item {
            y: 58; width: parent.width; height: 24
            Small { mono: true; anchors.verticalCenter: parent.verticalCenter; color: Look.dim; text: root.time(root.from) }
            Small { mono: true; anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter } color: root.cut ? Look.accent : Look.dim; text: root.cut ? root.time(root.to - root.from) + " stay" : player.item?.there ? root.time(player.item.at) : "" }
            Small { mono: true; anchors { right: parent.right; verticalCenter: parent.verticalCenter } color: Look.dim; text: root.time(root.to) }
        }
    }

    // ---- where it goes ----

    Item {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 28; rightMargin: 28; bottomMargin: 14 }
        height: 46
        opacity: root.part(2)
        Row {
            visible: root.working === ""
            anchors.verticalCenter: parent.verticalCenter; spacing: 4
            Repeater {
                model: root.can.ffmpeg ? ["mp4", "webm", "gif"].filter(k => k !== root.o.kind) : []
                Press { required property string modelData; objectName: "as " + modelData; words: "As " + modelData; onClicked: root.turn(modelData) }
            }
            Press { objectName: "cut"; visible: root.cut; glyph: "\u{F0190}"; words: "Cut it"; tone: "main"; onClicked: root.crop() }
        }
        Row {
            visible: root.working !== ""
            anchors.verticalCenter: parent.verticalCenter; spacing: 14
            Small { px: 13; anchors.verticalCenter: parent.verticalCenter; text: root.working }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 180; height: 4; radius: 2; color: Look.fade(Look.line, 0.6); Rectangle { width: parent.width * root.done; height: 4; radius: 2; color: Look.accent; Behavior on width { NumberAnimation { duration: Look.quick } } } }
            Small { mono: true; px: 12; color: Look.dim; anchors.verticalCenter: parent.verticalCenter; text: Math.round(root.done * 100) + "%" }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 4
            Press { objectName: "trash"; glyph: "\u{F0A7A}"; hint: "Throw it away · Del"; tone: "danger"; onClicked: root.trash() }
            Press { objectName: "folder"; glyph: "\u{F0DCF}"; words: "Folder"; onClicked: root.win.ask("folder", root.last || root.o.file) }
            Press { objectName: "copy"; glyph: "\u{F018F}"; words: "Copy"; tone: "main"; onClicked: root.copy() }
        }
    }
}
