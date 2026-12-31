import QtQuick
import Rt
import ".."

// A task for an agent, now or at a time, as a sentence; and what is planned.
Card {
    id: root
    property var win
    property var page
    readonly property var here: page.here
    property string engine: "claude"
    property string trust: "safe"
    property string task: ""
    property bool later: false
    property string when: ""
    property string open: ""            // which of its choices are shown
    readonly property bool ready: task.trim() !== "" && (!later || when.trim() !== "")
    readonly property var trusts: [["ask", "only look", "Only looking is free; it asks for the rest"], ["safe", "do safe things", "Looks, changes settings and moves windows freely; it asks for the rest"], ["trust", "do anything", "It does everything, also outside Den, without asking you"]]
    readonly property bool some: here.length > 0
    // The best that is there, once that is known.
    onHereChanged: if (some && !here.some(a => a.id === engine)) engine = here[0].id
    function pick(what) { open = open === what ? "" : what }
    function give() {
        if (!ready) { (task.trim() === "" ? what : time).input.forceActiveFocus(); return }
        const plan = later;
        win.ask("agents.give", { task: task, with: engine, trust: trust, when: later ? when : "" }).then(words => {
            if (words === null) return;
            page.forceActiveFocus();
            task = ""; when = ""; open = "";
            win.say(plan ? words : "It is at work.");
        });
    }
    name: "Give a task"
    gap: 12
    Note { visible: !root.some; text: "There is no agent on this computer yet."; more: "Once one is here, you can give it something to do, now or at a time." }
    Flow {
        id: sentence
        visible: root.some
        width: parent.width; spacing: 8
        component Said: Words { height: 34; verticalAlignment: Text.AlignVCenter; font.pixelSize: 18 }
        Said { text: "Ask" }
        SentenceBlank { objectName: "engine"; choice: true; of: "somebody"; text: root.page.title(root.engine); open: root.open === "engine"; onClicked: root.pick("engine") }
        Said { text: "to" }
        SentenceBlank { id: what; objectName: "task"; wide: true; most: sentence.width; of: "tidy my Downloads folder"; text: root.task; onWritten: words => root.task = words; onDone: root.give() }
        SentenceBlank { objectName: "later"; choice: true; of: "now"; text: root.later ? "at a time" : "now"; open: root.open === "later"; onClicked: root.pick("later") }
        SentenceBlank { id: time; objectName: "time"; visible: root.later; most: Math.min(300, sentence.width); of: "14:30, mon-fri 9:00, every 2h"; text: root.when; onWritten: words => root.when = words; onDone: root.give() }
        Said { text: "and it may" }
        SentenceBlank { objectName: "trust"; choice: true; of: ""; text: root.trusts.find(t => t[0] === root.trust)?.[1] ?? ""; open: root.open === "trust"; onClicked: root.pick("trust") }
        move: Transition { NumberAnimation { properties: "x,y"; duration: Look.quick; easing.type: Easing.OutCubic } }
    }
    Column {
        visible: root.some
        width: parent.width
        Fold { shown: root.open === "engine"; Pills { objectName: "engines"; most: parent.width; of: root.here.map(a => [a.id, a.title]); value: root.engine; onChosen: one => { root.engine = one; root.open = "" } } }
        Fold { shown: root.open === "later"; Pills { objectName: "times"; most: parent.width; of: [[false, "Now"], [true, "At a time"]]; value: root.later; onChosen: one => { root.later = one; root.open = ""; if (one) Qt.callLater(() => time.input.forceActiveFocus()) } } }
        Fold { shown: root.open === "trust"; Pills { objectName: "trusts"; most: parent.width; of: root.trusts.map(t => [t[0], t[1]]); value: root.trust; onChosen: one => { root.trust = one; root.open = "" } } }
    }
    Item {
        visible: root.some
        width: parent.width; height: Math.max(means.height, 32)
        Words {
            id: means
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - go.width - 20
            wrapMode: Text.WordWrap; lineHeight: 1.25; font.pixelSize: 11
            color: root.trust === "trust" ? Look.danger : Look.dim
            text: (root.trusts.find(t => t[0] === root.trust)?.[2] ?? "") + (root.later && root.trust !== "trust" ? ". When nobody answers, the answer is no." : ".")
        }
        Press { id: go; objectName: "give"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } words: root.later ? "Plan it" : "Start"; glyph: root.later ? "\u{F0954}" : "\u{F040A}"; tone: "main"; enabled: root.ready; onClicked: root.give() }
    }
    Fold {
        shown: plans.count > 0
        Column {
            width: parent.width; spacing: 8
            Rectangle { width: parent.width; height: 1; color: Look.fade(Look.line, 0.35) }
            Words { caps: true; text: "Planned"; color: Look.second; topPadding: 6 }
            KeyedList {
                id: plans
                objectName: "plans"
                model: Rt.lists["agent-plans"]
                delegate: Item {
                    id: plan
                    required property var model
                    readonly property bool over: model.next === ""
                    readonly property bool quiet: model.off || over
                    width: ListView.view.width; height: words.height + 16
                    Column {
                        id: words
                        y: 8; width: parent.width - buttons.width - 16; spacing: 3
                        Words { width: parent.width; text: plan.model.task; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; color: plan.quiet ? Look.dim : Look.fg; Behavior on color { ColorAnimation { duration: Look.quick } } }
                        Words { width: parent.width; elide: Text.ElideRight; color: Look.dim; font.pixelSize: 11; text: [plan.model.when, plan.model.off ? "off" : plan.over ? "over" : "next " + plan.model.next, root.page.title(plan.model.with), "may " + (root.trusts.find(t => t[0] === plan.model.trust)?.[1] ?? "")].join(" · ") }
                        Words { visible: plan.model.missed !== ""; width: parent.width; elide: Text.ElideRight; color: Look.tone("amber"); font.pixelSize: 11; text: "Missed " + plan.model.missed + ": the computer was off or asleep" }
                    }
                    Row {
                        id: buttons
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Press { objectName: "do it now"; glyph: "\u{F040A}"; hint: "Do it now"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.win.ask("agents.plan", [plan.model.key, "now"]) }
                        Toggle { objectName: "plan on"; visible: !plan.over; on: !plan.model.off; Accessible.name: plan.model.task; anchors.verticalCenter: parent.verticalCenter; onClicked: root.win.ask("agents.plan", [plan.model.key, on ? "off" : "on"]) }
                        Press { objectName: "forget"; glyph: "\u{F0A7A}"; hint: "Forget it"; tone: "danger"; anchors.verticalCenter: parent.verticalCenter; onClicked: root.win.ask("agents.plan", [plan.model.key, "forget"]).then(words => { if (words) root.win.say(words, false, true) }) }
                    }
                }
            }
        }
    }
}
