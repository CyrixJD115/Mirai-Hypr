import QtQuick
import Rt
import ".."

// Theme Studio: a theme while it is being made. The whole window wears it, so
// its colours are those of the window, `Look.o.draft` has all of them.
Column {
    id: root
    property var win
    readonly property var o: Rt.state.studio ?? last
    // What was shown stays while the page leaves.
    property var last: ({ name: "", title: "", logo: "", cover: "", effect: "", pictures: 0, checks: [], turn: { hue: 0, color: 1, depth: 0 }, changed: false, ready: false, back: "", main: [], terminal: [], effects: [], harmonies: [] })
    readonly property var c: Look.o.draft ?? ({})
    readonly property bool narrow: width < 680
    property string chosen: "accent"
    readonly property string now: (c[chosen] ?? "#808080").slice(0, 7)
    readonly property var checks: { const all = {}; for (const c of o.checks) all[c.key] = c; return all }
    readonly property var hard: o.checks.filter(c => !c.good)
    /// What says that a colour cannot be read, and the way out, must not be in that colour.
    readonly property color sure: Look.mix(Look.bg, Look.bg.hslLightness < 0.5 ? Qt.color("#ffffff") : Qt.color("#000000"), 0.75)
    function ink(key, color) { return (checks[key]?.now ?? 9) < 2.5 ? sure : color }
    readonly property color quiet: ink("dark_foreground", Look.dim)
    width: parent?.width ?? 0
    spacing: 20

    function act(op) { return win.ask("studio.do", op) }
    /// While something is dragged only the latest counts.
    function drag(op) { win.latest("studio " + op.do, () => act(op)) }
    function nameOf(key) { return (o.main.concat(o.terminal).find(m => m[0] === key) ?? ["", ""])[1] }

    component Sure: Binding { property string by: "accent"; property: "ink"; value: root.sure; when: (root.checks[by]?.now ?? 9) < 2.5 }
    Sure { target: out; by: out.hot ? "accent" : "dark_foreground" }
    Sure { target: keep }
    Sure { target: fix }

    // ---- coming, saving and leaving ----

    Component.onCompleted: { win.holding = leave; title.input.forceActiveFocus(Qt.OtherFocusReason) }
    Component.onDestruction: if (win) win.holding = null
    function leave(next, stay) {
        const win = root.win;
        const on = () => {
            win.holding = null;
            if (stay) { win.after = next; win.turn(() => win.ask("studio.close")) } else next();
        };
        if (!o.changed) { on(); return }
        win.confirm({ title: "Leave without saving?", text: "What you changed on \u201C" + (o.title.trim() || "this theme") + "\u201D would be lost.", yes: "Leave", no: "Go on", danger: true }).then(yes => { if (yes) on() });
    }
    function cancel() { if (o.back) win.go(o.back); else leave(() => {}, true) }
    readonly property bool can: o.ready && !code.wrong
    function save() {
        const win = root.win;
        if (!can) { win.say(code.wrong ? "This code is no colour. It looks like #00E0F0." : "Give the theme a name first.", true); if (!code.wrong) title.input.forceActiveFocus(Qt.TabFocusReason); return }
        win.ask("studio.save").then(name => {
            if (!name) return;
            win.holding = null;
            win.turn(() => win.ask("studio.close"));
            win.say("Wearing " + name + ".", false, true);
        });
    }
    Shortcut { sequence: "Ctrl+S"; enabled: !root.win.over; onActivated: root.save() }
    Shortcut { sequence: "Escape"; enabled: !root.win.over && !root.win.telling; onActivated: root.cancel() }

    /// Undo belongs to the theme, also while something is typed.
    function back(event) {
        const undo = event.matches(StandardKey.Undo);
        if (undo || event.matches(StandardKey.Redo) || event.key === Qt.Key_Y && event.modifiers === Qt.ControlModifier) { win.step(undo); event.accepted = true }
    }

    // ---- what is always in sight: the name, and the way out ----

    Item {
        id: strip
        z: 5
        readonly property bool floating: plate.y > 0
        width: parent.width; height: 60
        readonly property Flickable flick: { let p = root.parent; while (p && !(p instanceof Flickable)) p = p.parent; return p }
        readonly property real at: { let y = 0; for (let p = strip; p && p !== flick?.contentItem; p = p.parent) y += p.y; return y }
        Rectangle { // what goes by behind it is not to be read
            x: -46; y: plate.y - 14; width: parent.width + 92; height: 104
            opacity: strip.floating ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Look.quick } }
            gradient: Gradient { GradientStop { position: 0; color: Look.ink } GradientStop { position: 0.7; color: Look.ink } GradientStop { position: 1; color: Look.fade(Look.ink, 0) } }
        }
        Frame {
            id: plate
            a: root.win.part(1)
            y: Math.max(0, Math.min(root.height - 60, (strip.flick?.contentY ?? 0) + 14 - strip.at))
            width: parent.width; height: 60
            solid: 0.97
            Mark { id: mark; x: 14; y: 13; logo: root.o.logo }
            Entry {
                id: title
                objectName: "title"
                anchors { left: mark.right; leftMargin: 12; right: ways.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                live: true; size: 15; implicitHeight: 36
                hint: "Call it something…"
                input.maximumLength: 80
                input.Accessible.name: "Name of the theme"
                input.onTextEdited: root.drag({ do: "title", to: input.text })
                // Taken back, or a wave of the hand from elsewhere.
                readonly property string told: root.o.title
                onToldChanged: if (told !== input.text && !(input.activeFocus && root.win.underway["studio title"] !== undefined)) input.text = told
                Component.onCompleted: input.text = root.o.title
                input.onAccepted: root.save()
                input.Keys.onPressed: event => root.back(event)
            }
            Row {
                id: ways
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 6
                Press { id: out; objectName: "cancel"; words: "Cancel"; hint: "Esc"; Accessible.name: "Cancel"; onClicked: root.cancel() }
                Press { id: keep; objectName: "save"; words: root.narrow ? "Save" : "Save and apply"; glyph: root.narrow ? "" : "\u{F012C}"; tone: "main"; hint: "Ctrl S"; Accessible.name: "Save and apply"; enabled: root.can; onClicked: root.save() }
            }
        }
    }

    // ---- the colours, and a small desktop with them ----

    Item {
        width: parent.width
        height: root.narrow ? sight.height + 20 + colours.height : Math.max(colours.height, sight.height)
        Column {
            id: colours
            y: root.narrow ? sight.height + 20 : 0
            width: root.narrow ? parent.width : 238
            spacing: 6
            opacity: Look.ramp(0.1, 0.8, root.win.part(2))
            component Swatches: Flow {
                id: flow
                property var all: []
                width: colours.width
                readonly property int across: root.narrow ? 2 : 1
                Repeater {
                    model: flow.all.length
                    Tap {
                        id: one
                        required property int index
                        readonly property string key: flow.all[index]?.[0] ?? ""
                        readonly property string called: flow.all[index]?.[1] ?? ""
                        readonly property bool on: root.chosen === key
                        readonly property var check: root.checks[key] ?? null
                        objectName: "colour " + key
                        width: Math.floor(flow.width / flow.across); height: 33
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: on
                        Accessible.name: called + (check && !check.good ? ", hard to read" : "")
                        onClicked: root.choose(key)
                        Rectangle {
                            anchors { fill: parent; rightMargin: 2 }
                            radius: Look.round(11)
                            color: Look.fade(Look.accent, one.on ? 0.12 : one.hot ? 0.06 : 0)
                            border { width: 1; color: Look.fade(Look.accent, one.activeFocus ? 0.7 : one.on ? 0.3 : 0) }
                            Behavior on color { ColorAnimation { duration: Look.quick } }
                        }
                        Rectangle { id: ball; x: 9; anchors.verticalCenter: parent.verticalCenter; width: 21; height: 21; radius: Look.round(11); color: (root.c[one.key] ?? "#808080").slice(0, 7); border { width: 1.5; color: Look.fade(Look.fg, one.on ? 0.9 : 0.3) } }
                        Words { anchors { left: ball.right; leftMargin: 12; right: reads.left; rightMargin: 6; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: one.called; color: one.on ? root.ink("accent", Look.accent) : root.ink("foreground", Look.fg) }
                        Row { // how well it reads on the background
                            id: reads
                            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            Glyph { visible: one.check !== null && !one.check.good; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0026}"; color: root.sure; size: 12 }
                            Words { visible: one.check !== null; mono: true; anchors.verticalCenter: parent.verticalCenter; text: one.check?.now.toFixed(1) ?? ""; color: one.check?.good ? Look.fade(root.quiet, 0.75) : root.sure; font.pixelSize: 10 }
                        }
                    }
                }
            }
            Words { leftPadding: 9; caps: true; text: "Colours"; color: Look.second }
            Swatches { all: root.o.main }
            Item { width: 1; height: 4 }
            Words { leftPadding: 9; caps: true; text: "Terminal"; color: Look.second }
            Swatches { all: root.o.terminal }
        }
        Column {
            id: sight
            x: root.narrow ? 0 : 262
            width: parent.width - x
            spacing: 12
            Frame {
                bare: true
                a: root.win.part(2)
                width: parent.width; height: desk.height
                StudioDesk { id: desk; objectName: "desk"; width: parent.width; height: Math.max(290, Math.min(380, width * 0.56)); c: root.c; logo: root.o.logo; cover: root.o.cover; st: root.st }
            }
            Item { // at any place between modern and futuristic, only to look
                width: parent.width; height: 44
                opacity: Look.ramp(0.2, 0.9, root.win.part(3))
                Words { id: seen; width: parent.width - (mine.visible ? mine.width + 10 : 0); elide: Text.ElideRight; text: root.at < 0 ? "As your desktop is" : "Seen as: " + (root.st.name ?? ""); color: root.quiet; font.pixelSize: 11 }
                Press { id: mine; anchors { right: parent.right; verticalCenter: seen.verticalCenter } height: 22; visible: opacity > 0; opacity: root.at < 0 ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Look.quick } } glyph: "\u{F0450}"; hint: "As your desktop is"; onClicked: root.look(-1) }
                Words { id: modern; y: 24; text: "Modern"; font.pixelSize: 11; color: root.quiet }
                Words { id: future; y: 24; anchors.right: parent.right; text: "Futuristic"; font.pixelSize: 11; color: root.quiet }
                Slide { objectName: "place"; anchors { left: modern.right; right: future.left; leftMargin: 12; rightMargin: 12 } y: 22; from: 0; to: 100; step: 1; value: root.at < 0 ? root.st.at ?? 100 : root.at; Accessible.name: "Between modern and futuristic, only in this picture"; onMoved: v => root.look(v) }
            }
            Fold { // what is hard to read, and one press against it
                shown: root.hard.length > 0
                Frame {
                    small: true; tone: root.sure
                    width: parent.width; height: Math.max(48, warn.height + 24)
                    Glyph { id: sign; x: 14; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0026}"; color: root.sure; size: 17 }
                    Words { id: warn; objectName: "warning"; anchors { left: sign.right; leftMargin: 11; right: fix.left; rightMargin: 12; verticalCenter: parent.verticalCenter } wrapMode: Text.WordWrap; lineHeight: 1.2; font.pixelSize: 12; color: root.sure; property string kept: ""; text: kept; Binding on kept { when: root.hard.length > 0; value: "Hard to read on this background: " + root.hard.map(c => c.name.toLowerCase()).join(", ") + "."; restoreMode: Binding.RestoreNone } }
                    Press { id: fix; objectName: "repair"; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } words: root.narrow ? "Repair" : "Make it readable"; tone: "main"; onClicked: root.act({ do: "repair" }) }
                }
            }
        }
    }
    property real at: -1
    property var st: ({})
    function look(v) { at = v; win.latest("studio place", () => win.ask("studio.style", at < 0 ? null : at).then(s => { if (s && root) root.st = s })) }
    // The desktop's own place may change elsewhere.
    readonly property string place: ["hologram", "heavy", "grid", "glow", "line"].map(k => JSON.stringify(Look.o[k])).join()
    onPlaceChanged: look(at)

    // ---- one colour, and all together ----

    function choose(key) { chosen = key }
    onNowChanged: code.take()
    Grid {
        id: tuning
        width: parent.width
        columns: root.narrow ? 1 : 2
        columnSpacing: 20; rowSpacing: 20
        readonly property real one: root.narrow ? width : (width - 20) / 2
        Card {
            width: tuning.one
            a: root.win.part(4)
            Item {
                width: parent.width; height: 32
                Words { objectName: "chosen"; anchors { left: parent.left; right: code.left; rightMargin: 10; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; caps: true; text: root.nameOf(root.chosen); color: Look.accent }
                Entry {
                    id: code
                    objectName: "code"
                    property bool wrong: false
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 112; live: true; hint: "#00E0F0"
                    input.font.family: Look.mono
                    input.maximumLength: 7
                    input.color: wrong ? Look.danger : Look.fg
                    input.Accessible.name: "Code of the colour"
                    function take() { if (input.text.toUpperCase() !== root.now.toUpperCase() && !(input.activeFocus && wrong)) { input.text = root.now.toUpperCase(); wrong = false } }
                    Component.onCompleted: take()
                    input.onTextEdited: {
                        const good = /^#[0-9a-f]{6}$/i.test(input.text.trim());
                        wrong = !good;
                        if (good) root.act({ do: "color", key: root.chosen, to: input.text.trim() });
                    }
                    input.Keys.onPressed: event => root.back(event)
                    // Left half written, it goes back to what is worn.
                    Connections { target: code.input; function onActiveFocusChanged() { if (!code.input.activeFocus && code.wrong) { code.wrong = false; code.take() } } }
                }
            }
            Hues { objectName: "hues"; width: parent.width; value: root.now; onChosen: c => root.drag({ do: "color", key: root.chosen, to: c, dragged: true }) }
        }
        Card {
            width: tuning.one
            a: root.win.part(5)
            gap: 9
            Words { height: 32; verticalAlignment: Text.AlignVCenter; caps: true; text: "All together"; color: Look.accent }
            component Turned: Item {
                property string name: ""
                property string says: ""
                property string part: ""
                property alias from: bar.from
                property alias to: bar.to
                property alias step: bar.step
                property alias rest: bar.rest
                width: parent.width; height: 38
                Words { text: parent.name; font.pixelSize: 12 }
                Words { anchors.right: parent.right; text: parent.says; color: root.quiet; font.pixelSize: 11 }
                Slide {
                    id: bar
                    property real rest: 0
                    objectName: "turn " + parent.part
                    y: 19; width: parent.width
                    zero: rest
                    value: root.o.turn[parent.part] ?? rest
                    Accessible.name: parent.name
                    onMoved: v => root.drag({ do: "turn", to: Object.assign({}, root.o.turn, { [parent.part]: v }) })
                }
            }
            Turned { part: "hue"; name: "Turn the hue"; from: -180; to: 180; step: 1; says: Math.round(root.o.turn.hue) + "°" }
            Turned { part: "color"; name: "Colourful"; from: 0; to: 2; step: 0.02; rest: 1; says: Math.round(root.o.turn.color * 100) + " %" }
            Turned { part: "depth"; name: "Depth of the base"; from: -1; to: 1; step: 0.02; says: Math.abs(root.o.turn.depth) < 0.01 ? "as it is" : root.o.turn.depth > 0.99 ? "nearly black" : Math.round(Math.abs(root.o.turn.depth) * 100) + (root.o.turn.depth > 0 ? " % darker" : " % lifted") }
            Words { topPadding: 2; text: "A second colour that goes with the accent"; font.pixelSize: 12 }
            Flow {
                width: parent.width; spacing: 4
                Repeater {
                    model: root.o.harmonies.length
                    Press {
                        required property int index
                        readonly property var one: root.o.harmonies[index] ?? ["", ""]
                        objectName: "harmony " + one[0]
                        implicitHeight: 28; implicitWidth: label.implicitWidth + 20
                        Accessible.name: one[1]
                        onClicked: root.act({ do: "harmony", to: one[0] })
                        Words { id: label; anchors.centerIn: parent; text: parent.one[1]; font.pixelSize: 12; color: parent.ink }
                        Rectangle { z: -1; anchors.fill: parent; radius: Look.round(14); color: "transparent"; border { width: 1; color: Look.fade(Look.line, 0.6) } }
                    }
                }
            }
        }
    }

    // ---- logo, pictures and what moves over them ----

    Card {
        name: "Logo and wallpapers"
        a: root.win.part(6)
        Flow {
            width: parent.width; spacing: 6
            Press { objectName: "logo"; glyph: "\u{F03EB}"; words: "Choose logo"; onClicked: root.pick() }
            Press { objectName: "no logo"; visible: root.o.logo !== ""; glyph: "\u{F0450}"; words: "Reset"; hint: "Mirai's emblem"; Accessible.name: "Reset the logo"; onClicked: root.act({ do: "logo", to: "" }) }
            Press { objectName: "add"; glyph: "\u{F0415}"; words: "Add wallpapers"; onClicked: root.addPictures() }
            Press { objectName: "extract"; glyph: "\u{F03D8}"; words: root.reading ? "Looking…" : "Use cover colours"; enabled: root.o.cover !== "" && !root.reading; onClicked: { root.reading = true; root.win.ask("studio.extract").then(() => { if (root) root.reading = false }) } }
        }
        Tiles {
            visible: count > 0
            wish: 176; least: 2
            tall: card * 0.56
            model: Rt.lists.pictures
            delegate: Picture {
                id: shot
                required index
                required property string at
                required property bool cover
                objectName: "gallery " + index
                activeFocusOnTab: GridView.isCurrentItem || activeFocus
                width: GridView.view.cellWidth - 14; height: GridView.view.cellHeight - 14
                file: at; on: cover
                Accessible.role: Accessible.RadioButton
                Accessible.name: (cover ? "Cover, wallpaper " : "Set as cover, wallpaper ") + (index + 1)
                onClicked: root.act({ do: "cover", at: at })
                Keys.onDeletePressed: root.act({ do: "remove", at: at })
                Rectangle {
                    x: 6; y: 6; width: tag.implicitWidth + 16; height: 20; radius: Look.round(10); color: Look.fade(Look.ink, 0.8)
                    opacity: shot.cover ? 1 : shot.near
                    Words { id: tag; anchors.centerIn: parent; text: shot.cover ? "Cover" : "Set cover"; font.pixelSize: 10; color: shot.cover ? Look.accent : Look.fg }
                }
                Rectangle {
                    anchors { right: parent.right; top: parent.top; margins: 4 }
                    width: gone.width; height: gone.height; radius: Look.round(14); color: Look.fade(Look.ink, 0.8)
                    opacity: Math.max(shot.near, gone.hot ? 1 : 0)
                    Press { id: gone; objectName: "remove " + shot.index; activeFocusOnTab: shot.GridView.isCurrentItem || activeFocus; implicitWidth: 26; implicitHeight: 24; glyph: "\u{F0156}"; tone: hot ? "danger" : "quiet"; hint: "Remove"; Accessible.name: "Remove wallpaper " + (shot.index + 1); onClicked: root.act({ do: "remove", at: shot.at }) }
                }
            }
        }
        Note { visible: root.o.pictures === 0; text: "No wallpapers yet. The first one becomes the cover." }
        Column {
            width: parent.width; spacing: 8
            Words { text: "What moves over the wallpaper"; font.pixelSize: 12 }
            Pills { of: root.o.effects; value: root.o.effect; most: parent.width; onChosen: e => root.act({ do: "effect", to: e }) }
        }
    }
    property bool reading: false
    readonly property var kinds: [["Pictures", ["png", "jpg", "jpeg", "webp"]]]
    function pick() { win.choose({ title: "Choose a theme logo", filters: kinds }).then(all => { if (all.length && root) root.act({ do: "logo", to: all[0] }) }) }
    function addPictures() { win.choose({ title: "Add wallpapers", filters: kinds, many: true }).then(all => { if (all.length && root) root.act({ do: "add", all: all }) }) }
}
