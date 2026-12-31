import QtQuick
import Rt
import ".."

// Who may help, and with what: what goes on now, a task, how far each is trusted
// and what they did.
Page {
    id: root
    readonly property var o: Rt.state.agents ?? ({ who: "", names: [], mode: null, modes: [], acts: [], engines: null })
    readonly property var here: Rt.state.agentsHere ?? []
    readonly property bool busy: asks.count + work.count > 0
    readonly property color amber: Look.tone("amber")
    /// The clock on the page; quick only while something counts.
    property real now: Date.now() / 1000
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: root.win.active && work.count > 0; onTriggered: root.now = Date.now() / 1000 }
    Timer { interval: 30000; repeat: true; triggeredOnStart: true; running: root.win.active && work.count === 0; onTriggered: root.now = Date.now() / 1000 }
    // A program that is gone takes nothing back.
    Timer { interval: 5000; repeat: true; running: root.win.active && root.busy; onTriggered: Rt.call("agents.look").catch(() => {}) }
    Component.onCompleted: Rt.call("agents.engines").catch(() => {})

    function ago(at) {
        const s = Math.max(0, now - at);
        return s < 60 ? "just now" : s < 3600 ? Math.floor(s / 60) + " min ago" : s < 86400 ? Math.floor(s / 3600) + " h ago" : Math.floor(s / 86400) + " d ago";
    }
    function lasts(at) { const s = Math.max(0, Math.floor(now - at)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
    function title(id) { return here.find(a => a.id === id)?.title ?? id }
    function plain(name) { return name.length > 26 ? name.slice(0, 25) + "…" : name }

    // ---- trust: what gets free without having been said is asked about ----

    function trust(wish) {
        win.ask("agents.trust", wish).then(a => {
            if (!a) return;
            if (a.said) win.say(a.said, false, true);
            if (!a.frees) return;
            const list = acts => acts.map(t => t.toLowerCase()).join(", ");
            const words = a.frees.map(([who, acts]) => (who ? who + ": " : "") + list(acts)).join(". ");
            win.confirm({ title: "Trust " + (wish.who || "them") + " further?", text: "This then happens without asking you first: " + words + ".", yes: "Trust " + (wish.who ? "it" : "them"), no: "Leave it", danger: true })
                .then(yes => { if (yes) trust(Object.assign({}, wish, { sure: true })) });
        });
    }

    // ---- what goes on ----

    Column {
        width: parent.width
        // Not by whether they are seen: what is in it is not while it is not.
        visible: root.busy || asks.height > 1 || workCard.a > 0
        spacing: 14
        KeyedList {
            id: asks
            model: Rt.lists["agent-asks"]
            spacing: 10
            delegate: Frame {
                id: ask
                required property string key
                required property string agent
                required property string wants
                required property string what
                a: root.win.part(1)
                width: ListView.view.width; height: question.height + 36
                tone: root.amber; lit: 1
                Column {
                    id: question
                    x: 20; y: 18; width: parent.width - 40; spacing: 10
                    Row {
                        spacing: 10
                        Glyph { text: "\u{F02D7}"; color: root.amber; size: 17; anchors.verticalCenter: parent.verticalCenter }
                        Words { text: root.plain(ask.agent) + " asks"; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter }
                        Words { caps: true; text: ask.wants; color: root.amber; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Words { objectName: "ask"; width: parent.width; text: ask.what; wrapMode: Text.WrapAnywhere; maximumLineCount: 14; elide: Text.ElideRight; lineHeight: 1.25; color: Look.fg }
                    Flow {
                        width: parent.width; spacing: 6
                        Press { objectName: "allow"; words: "Allow"; glyph: "\u{F012C}"; tone: "main"; onClicked: root.win.ask("agents.answer", [ask.key, "yes"]) }
                        Press { objectName: "always"; words: "Always allow this"; hint: root.plain(ask.agent) + " is not asked about it again"; onClicked: root.win.ask("agents.answer", [ask.key, "always"]) }
                        Press { objectName: "refuse"; words: "No"; tone: "danger"; onClicked: root.win.ask("agents.answer", [ask.key, "no"]) }
                    }
                }
            }
        }
        Fold {
            id: workCard
            shown: work.count > 0
            Card {
                a: root.win.part(1)
                name: "At work"
                KeyedList {
                    id: work
                    model: Rt.lists["agent-work"]
                    spacing: 14
                    delegate: Item {
                        id: job
                        required property var model
                        required property string key
                        required property int steps
                        width: ListView.view.width; height: Math.max(says.height, 34)
                        Column {
                            id: says
                            width: parent.width - stop.width - time.width - 34; spacing: 5
                            anchors.verticalCenter: parent.verticalCenter
                            Words { objectName: "work"; width: parent.width; text: job.model.task; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; font.pixelSize: 14 }
                            Written { width: parent.width; elide: Text.ElideRight; color: Look.accent; font.pixelSize: 11; text: root.title(job.model.with) + " · " + (job.steps > 0 ? job.steps + (job.steps === 1 ? " step · " : " steps · ") + job.model.step.replace(/_/g, " ") : "thinking") }
                        }
                        Words { id: time; anchors { right: stop.left; rightMargin: 14; verticalCenter: parent.verticalCenter } mono: true; font.pixelSize: 15; text: root.lasts(job.model.at); color: Look.dim }
                        Press { id: stop; objectName: "stop"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } words: "Stop"; glyph: "\u{F04DB}"; tone: "danger"; onClicked: root.win.ask("agents.stop", job.key) }
                    }
                }
            }
        }
    }

    // ---- a task ----

    AgentTask { page: root; win: root.win; a: root.win.part(2) }

    // ---- how far ----

    Card {
        name: "How far you trust them"
        a: root.win.part(4)
        gap: 10
        Flow {
            visible: root.o.names.length > 0
            width: parent.width; spacing: 4
            Words { height: 32; verticalAlignment: Text.AlignVCenter; rightPadding: 8; text: "For"; color: Look.dim }
            Press { objectName: "who"; words: "Everyone"; tone: root.o.who === "" ? "main" : "quiet"; onClicked: root.win.ask("agents.pick", "") }
            Repeater {
                model: root.o.names.length
                Press {
                    required property int index
                    readonly property var one: root.o.names[index] ?? ({ name: "", own: false })
                    objectName: "who " + one.name
                    words: root.plain(one.name); glyph: one.own ? "\u{F0493}" : ""
                    hint: one.own ? "Has rules of its own" : "As everyone"
                    tone: root.o.who === one.name ? "main" : "quiet"
                    onClicked: root.win.ask("agents.pick", one.name)
                }
            }
        }
        Column {
            width: parent.width; spacing: 6
            Pills {
                id: modes
                objectName: "modes"
                most: parent.width
                of: [...(root.o.who ? [[null, "As everyone"]] : []), ...root.o.modes.map(m => [m[0], m[1]])]
                value: root.o.mode
                onChosen: one => root.trust({ who: root.o.who, mode: one })
            }
            Written {
                width: parent.width; elide: Text.ElideRight; font.pixelSize: 12
                color: root.o.mode === "trust" ? Look.danger : Look.dim
                text: root.o.modes.find(m => m[0] === root.o.mode)?.[2] ?? "What holds for everyone, except where you say something else below"
            }
        }
        Rectangle { width: parent.width; height: 1; color: Look.fade(Look.line, 0.35) }
        Column {
            width: parent.width
            Repeater {
                model: root.o.acts.length
                Item {
                    id: act
                    required property int index
                    readonly property var it: root.o.acts[index] ?? ({ act: "", title: "", help: "", chosen: null, bare: "ask", now: "ask" })
                    readonly property bool tight: width < 540
                    width: parent.width
                    height: (tight ? names.height + 40 : Math.max(names.height, 30)) + 18
                    Glyph {
                        id: lamp
                        y: 9 + Math.max(0, (names.height - height) / 2)
                        text: ({ allow: "\u{F012C}", ask: "\u{F02D7}", deny: "\u{F073A}" })[act.it.now] ?? ""
                        color: say.hue(act.it.now); size: 17
                        Accessible.name: ({ allow: "is free", ask: "asks", deny: "never" })[act.it.now] ?? ""
                        Behavior on color { ColorAnimation { duration: Look.quick } }
                    }
                    Column {
                        id: names
                        x: 32; y: 9; spacing: 3
                        width: parent.width - x - (act.tight ? 0 : say.width + 18)
                        Words { width: parent.width; text: act.it.title; font.pixelSize: 14; elide: Text.ElideRight }
                        Words { width: parent.width; text: act.it.help; color: Look.dim; font.pixelSize: 11; wrapMode: Text.WordWrap; lineHeight: 1.2 }
                    }
                    AgentSay {
                        id: say
                        objectName: "say " + act.it.act
                        x: act.tight ? 32 : parent.width - width
                        y: act.tight ? names.y + names.height + 9 : (parent.height - height) / 2
                        chosen: act.it.chosen; bare: act.it.bare
                        onSay: what => root.trust({ who: root.o.who, act: act.it.act, say: what })
                    }
                }
            }
        }
        Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.fade(Look.dim, 0.8); font.pixelSize: 11; text: "This steers agents that come through Den, and writes down what they do. It is not a cage: an agent that may run commands on this computer can go around it." }
    }

    // ---- who ----

    Card {
        name: "Who has the desktop's tools"
        a: root.win.part(6)
        readonly property var there: (root.o.engines ?? []).filter(e => e.installed && e.connected !== null)
        readonly property var gone: (root.o.engines ?? []).filter(e => !e.installed)
        id: who
        Note { visible: root.o.engines === null; text: "Looking for agents…"; busy: true }
        Note { visible: root.o.engines !== null && !who.there.length; text: "There is no agent on this computer yet."; more: "Install Claude Code, Codex or another one, then connect it here." }
        Repeater {
            model: who.there.length
            Field {
                id: engine
                required property int index
                readonly property var e: who.there[index] ?? ({ id: "", title: "", connected: false })
                property bool pending: false
                title: e.title
                help: pending ? "One moment…" : e.connected ? "Can use this desktop, by your rules above" : "Does not know this desktop yet"
                function connect(on) {
                    pending = true;
                    root.win.ask("agents.connect", [e.id, on]).then(words => { pending = false; if (words) root.win.say(words) });
                }
                Press {
                    objectName: "connect " + engine.e.id
                    enabled: !engine.pending
                    words: engine.e.connected ? "Disconnect" : "Connect"; tone: engine.e.connected ? "quiet" : "main"
                    onClicked: {
                        if (engine.e.id !== "hermes" || engine.e.connected) { engine.connect(!engine.e.connected); return }
                        root.win.confirm({ title: "Give it to Hermes?", text: "Every chat of Hermes then has your desktop, also those from a messenger. What it may do you set above, as “Hermes”.", yes: "Connect", danger: true }).then(yes => { if (yes) engine.connect(true) });
                    }
                }
            }
        }
        Words { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.fade(Look.dim, 0.8); font.pixelSize: 11; text: (who.gone.length ? "Not on this computer: " + who.gone.map(e => e.title).join(", ") + ". " : "") + "Other agents: let them start “den mcp”. Every one can also use the den command." }
    }

    // ---- what they did ----

    Card {
        id: past
        name: "What they did"
        a: root.win.part(8)
        gap: 10
        property string sort: "did"
        readonly property int many: did.count + runs.count + changes.count
        Note { visible: past.many === 0; text: "Nothing yet."; more: "Every step that an agent takes on your desktop is written down here." }
        Pills { visible: past.many > 0; objectName: "sorts"; most: parent.width; of: [["did", "Steps"], ["runs", "Answers"], ["changes", "Changes"]]; value: past.sort; onChosen: one => past.sort = one }
        Fold {
            shown: past.sort === "did" && past.many > 0
            Column {
                width: parent.width
                Note { visible: did.count === 0; text: "No steps yet." }
                KeyedList {
                    id: did
                    objectName: "did"
                    model: Rt.lists["agent-did"]
                    delegate: Item {
                        id: step
                        required property var model
                        readonly property bool good: model.end === "done"
                        readonly property string why: model.end.startsWith("failed: ") ? model.end.slice(8) : ""
                        readonly property bool tight: width < 540
                        width: ListView.view.width; height: words.height + 10
                        Accessible.role: Accessible.StaticText
                        Accessible.name: model.agent + ": " + model.what + ", " + model.end
                        Words { id: at; y: 5; width: 86; text: root.ago(step.model.at); color: Look.fade(Look.dim, 0.75); font.pixelSize: 11 }
                        Words { id: by; visible: !step.tight; x: 92; y: 5; width: 118; text: step.model.agent; color: Look.dim; font.pixelSize: 11; elide: Text.ElideRight }
                        Column {
                            id: words
                            y: 4; x: step.tight ? 92 : 218; width: parent.width - x - end.width - 12; spacing: 2
                            Words { width: parent.width; text: step.model.what; font.pixelSize: 12; elide: Text.ElideRight; maximumLineCount: 1 }
                            Words { visible: text; width: parent.width; text: step.why; color: Look.dim; font.pixelSize: 11; elide: Text.ElideRight; maximumLineCount: 1 }
                        }
                        Words { id: end; anchors.right: parent.right; y: 5; text: step.why ? "failed" : step.model.end; color: step.good ? Look.fade(Look.dim, 0.75) : Look.danger; font.pixelSize: 11 }
                    }
                }
            }
        }
        Fold {
            shown: past.sort === "runs"
            Column {
                width: parent.width
                Note { visible: runs.count === 0; text: "No task has been given yet." }
                KeyedList {
                    id: runs
                    model: Rt.lists["agent-runs"]
                    delegate: Tap {
                        id: run
                        required property var model
                        property bool whole: false
                        width: ListView.view.width; height: answer.height + 18
                        Accessible.name: model.task
                        onClicked: whole = !whole
                        Rectangle { anchors { fill: parent; leftMargin: -8; rightMargin: -8 } radius: Look.round(8); color: Look.fade(Look.accent, run.hot ? 0.06 : 0); Behavior on color { ColorAnimation { duration: Look.quick } } }
                        Column {
                            id: answer
                            y: 9; width: parent.width; spacing: 4
                            Words { width: parent.width; text: run.model.task; font.pixelSize: 13; wrapMode: Text.Wrap; maximumLineCount: run.whole ? 20 : 1; elide: Text.ElideRight }
                            Words { objectName: "answer"; width: parent.width; text: run.model.words || "It said nothing."; color: run.model.ok ? Look.dim : Look.danger; font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.2; maximumLineCount: run.whole ? 200 : 2; elide: Text.ElideRight }
                            Words { width: parent.width; elide: Text.ElideRight; color: Look.fade(Look.dim, 0.75); font.pixelSize: 11; text: [root.title(run.model.with), root.ago(run.model.at), run.model.ok ? run.model.seconds + " s" : "did not work"].join(" · ") }
                        }
                    }
                }
            }
        }
        Fold {
            shown: past.sort === "changes"
            Column {
                width: parent.width
                Note { visible: changes.count === 0; text: "They changed nothing that could be taken back."; }
                KeyedList {
                    id: changes
                    model: Rt.lists["agent-changes"]
                    delegate: Item {
                        id: change
                        required property var model
                        width: ListView.view.width; height: 36
                        Words { anchors.verticalCenter: parent.verticalCenter; width: 86; text: root.ago(change.model.at); color: Look.fade(Look.dim, 0.75); font.pixelSize: 11 }
                        Words { anchors.verticalCenter: parent.verticalCenter; x: 92; width: parent.width - x - back.width - 12; text: change.model.name; font.pixelSize: 12; elide: Text.ElideRight }
                        Press { id: back; objectName: "take back"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } words: "Undo"; glyph: "\u{F054C}"; onClicked: root.win.ask("back", [change.model.of, change.model.at]).then(words => { if (words) root.win.say(words) }) }
                    }
                }
            }
        }
    }
}
