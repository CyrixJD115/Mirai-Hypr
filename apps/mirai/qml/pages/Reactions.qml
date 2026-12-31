import QtQuick
import Rt
import ".."

// What the desktop does by itself: one sentence to fill in, and those there are.
Page {
    id: root
    readonly property var o: Rt.state.sentence ?? ({ kinds: [], themes: [], engines: [], trusts: [] })
    readonly property var verbs: [["run", "run", "notify-send hello"], ["theme", "put on", "a theme"], ["notify", "tell me", "Time to stretch"], ["agent", "ask", "tidy my Downloads folder"]]
    /// The key by which each step holds its words.
    readonly property var holds: ({ run: "command", theme: "name", notify: "words", agent: "task" })

    // ---- the sentence ----
    property string id_: ""             // one that is there already and is changed
    property string on: ""
    property string about: ""
    property string verb: "run"
    property string words: ""
    property var more: ({ "with": o.engines[0]?.[0] ?? "claude", trust: "safe" })
    property string open: ""
    property string heard: ""           // what a time is understood as
    property bool wrong: false
    readonly property var kind: o.kinds.find(k => k.id === on) ?? null
    readonly property var few: kind?.words.length ? kind.words : null
    readonly property bool ready: !!kind && !wrong && words.trim() !== "" && (!kind.needs || about.trim() !== "")
    function pick(what) { open = open === what ? "" : what }
    function choose(name) {
        if (name !== on) about = "";
        on = name;
        open = "";
        Qt.callLater(() => { if (kind && !few) detail.input.forceActiveFocus() });
    }
    onKindChanged: hear()
    onAboutChanged: hear()
    function hear() {
        heard = ""; wrong = false;
        if (!kind?.needs || about.trim() === "") return;
        Rt.latest("reactions.hear", [on, about], "hear").then(a => { wrong = !!a.wrong; heard = a.wrong ? a.wrong : a.next ? "The next time is " + a.next + "." : "" }, () => {});
    }
    readonly property string missing: !kind ? "Choose when." : kind.needs && about.trim() === "" ? "Say " + (on === "time" ? "at which time" : "at how many percent") + ": " + kind.hint + "." : words.trim() === "" ? (verb === "theme" ? "Choose a theme." : verb === "agent" ? "Say what the agent shall do." : verb === "notify" ? "Say what you want to be told." : "Say which command.") : ""
    // Without the cursor in it Ctrl+Z is about the reactions again, not about a word.
    function clear() { root.forceActiveFocus(); id_ = ""; on = ""; about = ""; verb = "run"; words = ""; open = "" }
    function save() {
        if (!ready) { if (!kind) open = "kind"; else if (kind.needs && about.trim() === "") detail.input.forceActiveFocus(); else if (verb === "theme") open = "theme"; else what.input.forceActiveFocus(); return }
        const step = Object.assign({ "do": verb }, verb === "agent" ? more : {});
        step[holds[verb]] = words.trim();
        win.ask("reactions.save", { id: id_, on: on, about: about, step: step }).then(said => { if (said) { clear(); win.say(said, false, true) } });
    }
    function edit(r) {
        const s = r.edit;
        id_ = r.key; on = r.on; about = r.about; verb = s["do"]; words = s[holds[verb]];
        if (verb === "agent") { const rest = Object.assign({}, s); delete rest["do"]; delete rest.task; more = rest }
        open = "";
        win.show("sentence");
    }
    function find(key) { return key === "sentence" ? form : null }

    Card {
        id: form
        readonly property var line: ({ light: () => { glow.restart() } })
        a: root.win.part(1)
        gap: 12
        SequentialAnimation { id: glow; PropertyAction { target: form; property: "lit"; value: 1 } PauseAnimation { duration: Look.slow } PropertyAction { target: form; property: "lit"; value: 0 } }
        Flow {
            id: sentence
            width: parent.width; spacing: 8
            component Said: Words { height: 34; verticalAlignment: Text.AlignVCenter; font.pixelSize: 18 }
            Said { text: "When" }
            SentenceBlank { objectName: "kind"; choice: true; of: "something happens"; text: root.kind?.says ?? ""; open: root.open === "kind"; onClicked: root.pick("kind") }
            Said { visible: text; text: root.kind?.link ?? "" }
            SentenceBlank { id: detail; objectName: "about"; visible: !!root.kind && !root.few; most: Math.min(320, sentence.width); of: root.kind?.any ?? ""; text: root.about; onWritten: words => root.about = words; onDone: root.save() }
            SentenceBlank { objectName: "which"; visible: !!root.few; choice: true; of: ""; text: root.few?.find(w => w[0] === root.about)?.[1] ?? ""; open: root.open === "which"; onClicked: root.pick("which") }
            Said { text: "then" }
            SentenceBlank { objectName: "verb"; choice: true; of: ""; text: root.verbs.find(v => v[0] === root.verb)?.[1] ?? ""; open: root.open === "verb"; onClicked: root.pick("verb") }
            SentenceBlank { objectName: "engine"; visible: root.verb === "agent"; choice: true; of: ""; text: root.o.engines.find(e => e[0] === root.more["with"])?.[1] ?? root.more["with"] ?? ""; open: root.open === "engine"; onClicked: root.pick("engine") }
            Said { visible: root.verb === "agent"; text: "to" }
            SentenceBlank { id: what; objectName: "what"; visible: root.verb !== "theme"; most: sentence.width; of: root.verbs.find(v => v[0] === root.verb)?.[2] ?? ""; text: root.words; onWritten: words => root.words = words; onDone: root.save() }
            SentenceBlank { objectName: "theme"; visible: root.verb === "theme"; choice: true; of: "a theme"; text: root.o.themes.find(t => t[0] === root.words)?.[1] ?? root.words; open: root.open === "theme"; onClicked: root.pick("theme") }
            Said { visible: root.verb === "agent"; text: "and trust it" }
            SentenceBlank { objectName: "trust"; visible: root.verb === "agent"; choice: true; of: ""; text: root.o.trusts.find(t => t[0] === root.more.trust)?.[1] ?? ""; open: root.open === "trust"; onClicked: root.pick("trust") }
            move: Transition { NumberAnimation { properties: "x,y"; duration: Look.quick; easing.type: Easing.OutCubic } }
        }
        Column { // what there is to choose from
            width: parent.width
            component Tray: Fold { property string of; property alias all: pills.of; property alias value: pills.value; signal chosen(var one); id: tray; shown: root.open === of; Pills { id: pills; objectName: "tray " + tray.of; most: tray.width; onChosen: one => tray.chosen(one) } }
            Tray { of: "kind"; all: root.o.kinds.map(k => [k.id, k.name]); value: root.on; onChosen: one => root.choose(one) }
            Tray { of: "which"; all: root.few ?? []; value: root.about; onChosen: one => { root.about = one; root.open = "" } }
            Tray { of: "verb"; all: root.verbs.map(v => [v[0], v[1]]); value: root.verb; onChosen: one => { root.verb = one; root.words = ""; root.open = one === "theme" ? "theme" : ""; if (one !== "theme") Qt.callLater(() => what.input.forceActiveFocus()) } }
            Tray { of: "theme"; all: root.o.themes; value: root.words; onChosen: one => { root.words = one; root.open = "" } }
            Tray { of: "engine"; all: root.o.engines; value: root.more["with"]; onChosen: one => { root.more = Object.assign({}, root.more, { "with": one }); root.open = "" } }
            Tray { of: "trust"; all: root.o.trusts.map(t => [t[0], t[1]]); value: root.more.trust; onChosen: one => { root.more = Object.assign({}, root.more, { trust: one }); root.open = "" } }
        }
        Item {
            width: parent.width; height: Math.max(hint.height, 32)
            Words {
                id: hint
                objectName: "heard"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - buttons.width - 20
                wrapMode: Text.WordWrap; lineHeight: 1.25; font.pixelSize: 11
                color: root.wrong || root.verb === "agent" && root.more.trust === "trust" ? Look.danger : Look.dim
                text: root.wrong ? root.heard : root.missing || root.heard || (root.verb === "agent" ? (root.o.trusts.find(t => t[0] === root.more.trust)?.[2] ?? "") + ". " + (root.more.trust === "trust" ? "Nobody may be there to stop it." : "When nobody answers, the answer is no.") : root.verb === "run" ? "It runs in a shell. $DEN_WHAT and $DEN_TITLE say what it was about." : "")
            }
            Row {
                id: buttons
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 6
                Press { objectName: "leave"; visible: root.id_ !== "" || root.on !== "" || root.words !== ""; words: root.id_ ? "Leave it" : "Clear"; onClicked: root.clear() }
                Press { objectName: "add"; words: root.id_ ? "Change it" : "Add"; glyph: root.id_ ? "\u{F012C}" : "\u{F0415}"; tone: "main"; enabled: root.ready; onClicked: root.save() }
            }
        }
    }

    Card {
        name: list.count ? "What it does by itself" : ""
        a: root.win.part(3)
        gap: 6
        Note { visible: list.count === 0; text: "Nothing yet. For example:" }
        Repeater {
            model: list.count === 0 ? root.examples : []
            Press {
                required property var modelData
                required property int index
                objectName: "example " + index
                glyph: "\u{F0415}"; words: modelData.says
                onClicked: { root.clear(); root.on = modelData.on; root.about = modelData.about; root.verb = modelData.verb; root.words = modelData.words; root.open = modelData.verb === "theme" ? "theme" : "" }
            }
        }
        KeyedList {
            id: list
            objectName: "reactions"
            model: Rt.lists.reactions
            delegate: Item {
                id: one
                required property var model
                readonly property bool changing: root.id_ === model.key
                width: ListView.view.width; height: words.height + 24
                Rectangle { anchors { fill: parent; leftMargin: -8; rightMargin: -8 } radius: Look.round(10); color: Look.fade(Look.accent, one.changing ? 0.08 : 0); Behavior on color { ColorAnimation { duration: Look.quick } } }
                Rectangle { visible: one.model.index > 0; width: parent.width; height: 1; color: Look.fade(Look.line, 0.22) }
                Column {
                    id: words
                    y: 12; width: parent.width - side.width - 18; spacing: 5
                    opacity: one.model.off ? 0.5 : 1
                    Behavior on opacity { NumberAnimation { duration: Look.quick } }
                    Words { visible: text; width: parent.width; elide: Text.ElideRight; caps: true; text: one.model.name; color: Look.second; font.pixelSize: 10 }
                    Words { objectName: "when"; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; font.pixelSize: 14; text: "When " + one.model.when }
                    Words { objectName: "does"; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; font.pixelSize: 12; lineHeight: 1.2; text: "then " + one.model.does; color: Look.dim }
                    Words { visible: one.model.next !== "" && !one.model.off; width: parent.width; elide: Text.ElideRight; font.pixelSize: 11; color: Look.fade(Look.accent, 0.8); text: one.model.next === "over" ? "Its time is over" : "Next " + one.model.next }
                }
                Row {
                    id: side
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Press { objectName: "edit " + one.model.key; visible: !!one.model.edit; glyph: "\u{F03EB}"; hint: "Change it"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.edit(one.model) }
                    Toggle { objectName: "switch " + one.model.key; on: !one.model.off; Accessible.name: one.model.when; anchors.verticalCenter: parent.verticalCenter; onClicked: root.win.ask("reactions.off", [one.model.key, on]) }
                    Press { objectName: "remove " + one.model.key; glyph: "\u{F0A7A}"; hint: "Remove it"; tone: "danger"; anchors.verticalCenter: parent.verticalCenter; onClicked: { if (one.changing) root.clear(); root.win.ask("reactions.remove", one.model.key).then(done => { if (done !== null) root.win.say("Reaction removed.", false, true) }) } }
                }
            }
        }
    }
    readonly property var examples: [
        { says: "When the battery falls to 20 %, tell me", on: "battery", about: "20", verb: "notify", words: "Plug in the charger" },
        { says: "When it is evening, put on a dark theme", on: "time", about: "20:00", verb: "theme", words: "" },
        { says: "When a window of kitty opens, run a command", on: "window-open", about: "kitty", verb: "run", words: "" },
    ]
}
