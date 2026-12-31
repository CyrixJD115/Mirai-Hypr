import QtQuick
import Rt
import ".."

// How things move: the effects of windows as films, whole styles, and every
// animation by itself.
Page {
    id: root
    readonly property var vortex: Rt.state.vortex
    readonly property var films: Rt.state.films ?? null
    readonly property var styles: Rt.state.styles
    readonly property var all: Rt.state.animations
    readonly property var one: Rt.state.animation
    rows: [own, other]
    Component.onCompleted: { win.ask("animations.look"); Qt.callLater(begin) }
    function edit(what) { win.ask("animations.edit", what) }
    function find(key) {
        const row = [own, other].map(s => s.find(key)).find(r => r);
        if (row) return row;
        if (key.startsWith("hypr:plugin:vortex:") && !vortex.on) { win.say("Turn on the window effects to change this."); return switched }
        return key.endsWith(":open_style") ? effects.item?.pair ?? null : key.endsWith(":close_style") ? effects.item?.each ?? null : null;
    }

    // ---- one clock for every film. It runs while one of them can be seen ----

    property int seen: 0
    property int still: 0           // of those, how many wait because of Pause
    function count(on, waits) { const n = on ? 1 : -1; seen += n; if (waits) still += n }
    property real begun: 0          // the films of all effects
    property real started: 0        // the one that is worn
    property real pausedAt: -1
    readonly property bool paused: pausedAt >= 0
    readonly property bool playing: Look.motion && (films?.fps ?? 0) > 0
    Pulse { id: beat; wanted: root.win.active && root.seen > (root.paused ? root.still : 0) }
    /// Seconds since then, as often as windows would draw them.
    function since(from) {
        const t = Math.max(0, (paused ? pausedAt : beat.now) - from), fps = Math.max(1, films?.fps ?? 60);
        return Math.floor(t * fps) / fps;
    }
    readonly property real played: since(begun)
    readonly property real worn: since(started)
    // They begin once the page is there, one after the other: the first picture of
    // the plugin's shader may take the graphics driver a moment.
    property bool here: false
    readonly property bool arrived: win.part(14) >= 1
    function begin() { if (here || !arrived) return; begun = started = beat.now; here = true }
    onArrivedChanged: begin()
    function pause() { if (paused) { const d = beat.now - pausedAt; begun += d; started += d; pausedAt = -1 } else pausedAt = beat.now }
    function replay() { if (paused) pause(); started = beat.now }
    function effect(style, opens, closes) { win.ask("animations.effect", [style, opens, closes]).then(good => { if (good) root.replay() }) }

    /// Films side by side, as many as fit.
    readonly property int across: Math.max(2, Math.min(5, Math.floor((width + 14) / 220)))

    // A film that can be chosen: the picture, what it is called, and what it is.
    component Tile: Frame {
        id: tile
        property string name: ""
        property string about: ""
        property bool on: false
        property bool effect: false
        property alias seen: sight.seen
        default property alias film: picture.data
        property alias more: foot.data
        signal chosen()
        small: true
        lit: on ? 1 : tap.hot ? 0.5 : 0
        height: 9 + 104 + 8 + words.height + (foot.visible ? 10 + foot.height : 0) + 10
        Sight { id: sight; onTurned: on => root.count(on, tile.effect) }
        Rectangle { anchors { fill: parent; margins: 1 } radius: Look.round(11); color: Look.fade(Look.accent, tile.on ? 0.09 : 0); Behavior on color { ColorAnimation { duration: Look.quick } } }
        Tap {
            id: tap
            objectName: "film " + tile.name
            x: 9; y: 9; width: parent.width - 18; height: 104 + 8 + words.height
            Accessible.name: tile.name + (tile.on ? ", chosen" : "")
            onClicked: tile.chosen()
            Item { id: picture; width: parent.width; height: 104 }
            Column {
                id: words
                x: 8; y: 112; width: parent.width - 16; spacing: 3
                Words { width: parent.width; elide: Text.ElideRight; caps: true; text: tile.name; color: tile.on || tap.hot ? Look.accent : Look.fg; Behavior on color { ColorAnimation { duration: Look.quick } } }
                Words { width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: tile.about; color: Look.dim; font.pixelSize: 10; height: implicitHeight }
            }
            Rectangle { anchors { fill: parent; margins: -5 } radius: Look.round(9); color: "transparent"; border { width: 1; color: Look.fade(Look.accent, tap.activeFocus ? 0.7 : 0) } }
        }
        Row { id: foot; visible: tile.effect; x: 9; y: 9 + 104 + 8 + words.height + 10; spacing: 2 }
    }

    // ---- the plugin ----

    Frame {
        a: root.win.part(1)
        width: parent.width; height: plugin.height + 32
        Flow {
            id: plugin
            x: 22; y: 16; width: parent.width - 44; spacing: 14
            Column {
                width: plugin.width - tools.width - 14 > 240 ? plugin.width - tools.width - 14 : plugin.width
                spacing: 4
                Words { text: "Window effects"; font.pixelSize: 14 }
                Words { objectName: "vortex says"; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; text: root.vortex.says; color: Look.dim; font.pixelSize: 11 }
            }
            Row {
                id: tools
                spacing: 10
                Press { visible: root.vortex.build; objectName: "rebuild"; anchors.verticalCenter: parent.verticalCenter; words: "Rebuild"; enabled: !root.vortex.busy; onClicked: root.win.ask("animations.rebuild").then(good => { if (good) root.win.say("Vortex works with this Hyprland.") }) }
                Press { objectName: "preview"; anchors.verticalCenter: parent.verticalCenter; glyph: "\u{F040A}"; words: "Preview"; tone: "main"; enabled: !root.vortex.busy; onClicked: root.win.ask("animations.preview") }
                Toggle { objectName: "vortex"; anchors.verticalCenter: parent.verticalCenter; on: root.vortex.on; enabled: !root.vortex.busy; opacity: enabled ? 1 : 0.5; Accessible.name: "Window effects"; onClicked: root.win.ask("animations.switch", !on) }
            }
        }
        Found { id: switched }
    }

    // ---- the effects ----

    Fold {
        shown: root.vortex.on && !!root.films
        Loader {
            id: effects
            width: parent.width
            // Not before there is something to show, and until it has folded away.
            active: !!root.films && (root.vortex.on || parent.parent.visible)
            sourceComponent: Column {
                readonly property Item pair: wornLight
                readonly property Item each: eachLight
                spacing: 20
                Card {
                    name: "Your windows"
                    a: root.win.part(2)
                    pad: 16
                    over: Found { id: wornLight }
                    Flow {
                        id: pair
                        readonly property bool wide: width > 620
                        width: parent.width; spacing: 22
                        Item {
                            width: pair.wide ? Math.round((pair.width - 22) * 0.55) : pair.width; height: 190
                            Sight { id: large; onTurned: on => root.count(on, true) }
                            Film { objectName: "worn film"; anchors.fill: parent; f: root.films; opens: root.films.opens; closes: root.films.closes; large: true; seen: large.seen; time: !root.playing ? f.still : seen && root.here ? root.worn : 0 }
                        }
                        Item {
                            width: pair.wide ? pair.width - 22 - Math.round((pair.width - 22) * 0.55) : pair.width
                            height: Math.max(said.height, pair.wide ? 190 : 0)
                            Column {
                                id: said
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; spacing: 11
                                Words {
                                    objectName: "phase"
                                    readonly property real t: root.worn % root.films.whole
                                    caps: true; color: Look.accent
                                    text: (!root.playing ? "Still" : root.paused ? "Paused" : [...root.films.phases].reverse().find(p => p[0] <= t)?.[1] ?? "") + "  \u00B7  " + Math.round(root.playing ? Math.min(root.films.fps, Look.o.fps) : 0) + " fps"
                                }
                                Repeater {
                                    model: 2
                                    Row {
                                        id: which
                                        required property int index
                                        spacing: 8
                                        Words { width: 58; anchors.verticalCenter: called.verticalCenter; caps: true; text: index ? "Closes" : "Opens"; color: Look.second }
                                        Written { id: called; objectName: index ? "closes" : "opens"; text: root.films.all.find(e => e.id === (which.index ? root.films.closes : root.films.opens))?.name ?? ""; font.pixelSize: 14 }
                                        Words { mono: true; anchors.verticalCenter: called.verticalCenter; text: Math.round(root.films.ms[index]) + " ms"; color: Look.dim; font.pixelSize: 11 }
                                    }
                                }
                                Row {
                                    spacing: 6
                                    Press { objectName: "replay"; tone: "main"; glyph: "\u{F044E}"; words: "Replay"; enabled: root.playing; onClicked: root.replay() }
                                    Press { objectName: "pause"; words: root.paused ? "Play" : "Pause"; enabled: root.playing; onClicked: root.pause() }
                                }
                                Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; text: "Select a picture for both, or choose Opens and Closes separately."; color: Look.dim; font.pixelSize: 11 }
                            }
                        }
                    }
                }
                Column {
                    width: parent.width; spacing: 9
                    Words { leftPadding: 18; caps: true; text: "Effects"; color: Look.second; opacity: Look.ramp(0.3, 0.8, root.win.part(3)) }
                    Item {
                        width: parent.width; height: grid.height
                        Grid {
                            id: grid
                            width: parent.width; columns: root.across; spacing: 14
                            Repeater {
                                model: root.films.all.length
                                Tile {
                                    id: film
                                    required property int index
                                    readonly property var e: root.films.all[index]
                                    readonly property bool opens: root.films.opens === e.id
                                    readonly property bool closes: root.films.closes === e.id
                                    effect: true
                                    a: root.win.part(3 + index)
                                    width: Math.floor((grid.width - 14 * (grid.columns - 1)) / grid.columns)
                                    name: e.name; about: e.about; on: opens || closes
                                    onChosen: root.effect(e.id, true, true)
                                    Film { anchors.fill: parent; f: root.films; opens: film.e.id; closes: film.e.id; seen: film.seen; time: !root.playing ? f.still : seen && root.here ? Math.max(0, root.played - film.index * 0.22) : 0 }
                                    more: [
                                        Press { objectName: "opens " + film.e.name; words: "Opens"; tone: film.opens ? "main" : "quiet"; onClicked: root.effect(film.e.id, true, false) },
                                        Press { objectName: "closes " + film.e.name; words: "Closes"; tone: film.closes ? "main" : "quiet"; onClicked: root.effect(film.e.id, false, true) }
                                    ]
                                }
                            }
                        }
                        Found { id: eachLight }
                    }
                }
            }
        }
    }
    Sections { id: own; win: root.win; from: 5; only: ["Vortex"]; without: ["hypr:plugin:vortex:open_style", "hypr:plugin:vortex:close_style"] }

    // ---- whole styles ----

    Column {
        width: parent.width; spacing: 9
        Item {
            width: parent.width; height: 32
            opacity: Look.ramp(0.3, 0.8, root.win.part(4))
            Words { x: 18; anchors.verticalCenter: parent.verticalCenter; caps: true; text: "Styles"; color: Look.second }
            Row {
                anchors.right: parent.right; spacing: 2
                Press { objectName: "slower"; words: "Slower"; onClicked: root.edit({ scale: 1.25 }) }
                Press { objectName: "faster"; words: "Faster"; onClicked: root.edit({ scale: 0.8 }) }
            }
        }
        Grid {
            id: sets
            width: parent.width; columns: root.across; spacing: 14
            Repeater {
                model: root.styles.all.length
                Tile {
                    id: set
                    required property int index
                    readonly property var s: root.styles.all[index]
                    a: root.win.part(5 + index)
                    width: Math.floor((sets.width - 14 * (sets.columns - 1)) / sets.columns)
                    name: s.name; about: s.about; on: root.all.worn === index
                    onChosen: root.edit({ style: index })
                    Sample { anchors.fill: parent; film: set.s.film; whole: root.styles.whole; turn: root.styles.turn; time: !Look.motion ? 1 : set.seen ? beat.now + set.index * 0.37 : 0 }
                }
            }
        }
    }

    // ---- one by one ----

    Card {
        id: single
        name: "One by one"
        a: root.win.part(9)
        pad: 16
        readonly property bool wide: room > 620
        over: Sight { id: near; onTurned: on => root.count(on, false) }

        // There and back again, as fast as it is, with a rest at both ends.
        readonly property real length: root.one.on ? Math.max(0.01, root.one.time / 10) : 0.01
        readonly property real trip: 0.3 + length + 0.55
        readonly property real t: Look.motion && near.seen ? beat.now % (trip * 2) : 0.3 + length
        readonly property bool back: t >= trip
        readonly property real way: Math.max(0, Math.min(1, ((back ? t - trip : t) - 0.3) / length))
        readonly property real come: curve.read(way)

        Flow {
            id: both
            width: parent.width; spacing: single.wide ? 26 : 16
            Grid { // which
                id: list
                columns: single.wide ? 1 : 2
                width: single.wide ? Math.max(180, Math.min(290, single.room * 0.32)) : parent.width
                Repeater {
                    model: root.all.list.length
                    Tap {
                        id: leaf
                        required property int index
                        readonly property var l: root.all.list[index]
                        readonly property bool on: root.all.chosen === l.leaf
                        objectName: "leaf " + l.leaf
                        width: list.width / list.columns; height: 35
                        Accessible.name: l.name + ", " + l.says
                        Accessible.role: Accessible.RadioButton
                        onClicked: root.win.ask("animations.choose", l.leaf)
                        Keys.onUpPressed: nextItemInFocusChain(false).forceActiveFocus(Qt.BacktabFocusReason)
                        Keys.onDownPressed: nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocusReason)
                        Rectangle { anchors.fill: parent; radius: Look.round(12); color: Look.fade(Look.accent, leaf.on ? 0.13 : leaf.hot ? 0.06 : 0); border { width: 1; color: Look.fade(Look.accent, leaf.activeFocus ? 0.6 : 0) } Behavior on color { ColorAnimation { duration: Look.quick } } }
                        Words { x: 13; width: parent.width - 26 - time.width - 8; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: leaf.l.name; color: leaf.on ? Look.accent : leaf.l.says === "off" ? Look.fade(Look.dim, 0.6) : Look.fg }
                        Words { id: time; mono: true; anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter } text: leaf.l.says; color: Look.dim; font.pixelSize: 11 }
                    }
                }
            }
            Column { // how
                id: editor
                width: single.wide ? parent.width - list.width - both.spacing : parent.width
                spacing: 14
                Item {
                    width: parent.width; height: 24
                    Written { anchors.verticalCenter: parent.verticalCenter; text: root.one.name; color: Look.accent; font { family: Look.mono; pixelSize: 11; letterSpacing: 1.4; capitalization: Font.AllUppercase } }
                    Toggle { objectName: "leaf on"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } on: root.one.on; Accessible.name: root.one.name; onClicked: root.edit({ on: !on }) }
                }
                Flow {
                    id: stage
                    readonly property bool wide: width > 500
                    width: parent.width; spacing: 14
                    opacity: root.one.on ? 1 : 0.45
                    Behavior on opacity { NumberAnimation { duration: Look.quick } }
                    Item {
                        width: stage.wide ? Math.round(stage.width * 0.36) : stage.width; height: stage.wide ? 210 : 120
                        Rectangle { anchors.fill: parent; radius: Look.round(12); color: Look.fade(Look.ink, 0.35); border { width: 1; color: Look.fade(Look.line, 0.35) } }
                        Act { objectName: "act"; anchors { fill: parent; margins: 6 } leaf: root.one.leaf; style: root.one.style; how: root.one.how; v: single.back ? 1 - single.come : single.come }
                    }
                    Bezier {
                        id: curve
                        objectName: "bezier"
                        width: stage.wide ? stage.width - 14 - Math.round(stage.width * 0.36) : stage.width; height: 210
                        way: root.one.way; bezier: root.one.curve?.bezier ?? null; low: root.all.low; high: root.all.high
                        at: single.way
                        light: Look.motion && root.one.on ? Math.min(1, single.way * 12, (single.trip - (single.back ? single.t - single.trip : single.t)) * 6) : 0
                        onHandle: (i, x, y) => root.win.latest("handle", () => root.win.ask("animations.handle", [i, x, y]))
                    }
                }
                Level { objectName: "takes"; name: "Takes"; label: 80; range: root.all.time; value: root.one.time; says: v => Math.round(v * 100) + " ms"; onMoved: v => root.win.latest("takes", () => root.win.ask("animations.edit", { time: v })) }
                Flow {
                    width: parent.width; spacing: 2
                    Repeater {
                        model: root.all.curves.length
                        Press { required property int index; readonly property var c: root.all.curves[index]; objectName: "curve " + c[1]; words: c[1]; tone: JSON.stringify(c[0]) === JSON.stringify(root.one.curve) ? "main" : "quiet"; onClicked: root.edit({ curve: c[0] }) }
                    }
                }
                Fold {
                    id: spring
                    shown: !!root.one.curve?.spring
                    readonly property var now: root.one.curve?.spring
                    property var last: now ?? [0, 0]
                    onNowChanged: if (now) last = now
                    function send(k, d) { root.win.latest("spring", () => root.win.ask("animations.edit", { curve: { spring: [k, d] } })) }
                    Column {
                        width: parent.width; spacing: 6
                        Level { objectName: "stiffness"; name: "Stiffness"; label: 80; range: root.all.stiffness; value: spring.last[0]; onMoved: v => spring.send(v, spring.last[1]) }
                        Level { objectName: "damping"; name: "Damping"; label: 80; range: root.all.damping; value: spring.last[1]; onMoved: v => spring.send(spring.last[0], v) }
                    }
                }
                Fold { shown: !!root.one.curve?.bezier; Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; text: "Drag the two handles, or move them with the arrow keys. Above the upper line it overshoots."; color: Look.dim; font.pixelSize: 11 } }
                Pills { visible: root.one.hows.length > 0; most: parent.width; of: root.one.hows; value: root.one.style; onChosen: v => root.edit({ how: v }) }
            }
        }
    }
    Sections { id: other; win: root.win; from: 11; but: ["Vortex"] }
}
