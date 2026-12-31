pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.core
import qs.parts

// What agents do right now, what they ask, what is planned and what they did.
// All of it comes from `den agent board`, which is only read while this is seen.
FocusScope {
    id: root
    property bool seen: false
    property var board: ({ asks: [], working: [], plans: [], runs: [], did: [], changes: [], agents: [] })
    property bool ready: false
    property string problem
    // The form.
    property string engine: "claude"
    property string trust: "safe"
    property bool later: false
    property string open // the run whose whole answer is shown
    property real now: Date.now()
    readonly property var trusts: [["safe", "Safe", "Settings and windows freely; it asks for the rest"], ["ask", "Ask", "Only looking is free; it asks for the rest"], ["trust", "Full", "It may do anything, without asking"]]
    signal chat()

    function focusPage() { task.forceActiveFocus() }
    function den(...words) {
        root.problem = "";
        // A Process of its own for each: two buttons may be pressed quickly.
        caller.createObject(root, { command: ["den", "agent", ...words], running: true });
    }
    /// For what goes on for long, also when the shell is started again.
    function launch(...words) { root.problem = ""; Quickshell.execDetached(["den", "agent", ...words]) }
    function give() {
        const words = task.text.trim();
        if (words === "") return task.forceActiveFocus();
        const how = ["--with", root.engine, "--trust", root.trust];
        if (root.later) {
            if (when.text.trim() === "") return when.forceActiveFocus();
            root.den("plan", when.text.trim(), ...how, "--", words);
        } else {
            root.launch("run", "--tell", ...how, "--", words);
            task.clear();
        }
    }
    function ago(at) {
        const s = Math.max(0, root.now / 1000 - at);
        return s < 60 ? "just now" : s < 3600 ? Math.floor(s / 60) + " min ago" : s < 86400 ? Math.floor(s / 3600) + " h ago" : Math.floor(s / 86400) + " d ago";
    }
    function lasts(at) {
        const s = Math.max(0, Math.floor(root.now / 1000 - at));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    function title(id) { return root.board.agents.find(a => a.id === id)?.title ?? id }

    Component {
        id: caller
        Process {
            id: call
            stderr: StdioCollector { id: errors }
            onExited: code => {
                if (code !== 0) root.problem = errors.text.trim().replace(/^den: /, "");
                else if (call.command[2] === "plan") { task.clear(); when.clear() }
                call.destroy();
            }
        }
    }
    Process {
        command: ["den", "agent", "board", "follow"]
        running: root.seen
        stdout: SplitParser {
            onRead: line => {
                if (line === "") return;
                try { root.board = JSON.parse(line); root.ready = true } catch (e) { root.problem = "Den said something unclear: " + e.message }
            }
        }
        onExited: code => { if (root.seen && code !== 0) root.problem = "Den could not tell what agents do. Build and install it again." }
    }
    Timer { interval: 1000; repeat: true; running: root.seen; triggeredOnStart: true; onTriggered: root.now = Date.now() }
    // The best that is there, once that is known.
    onBoardChanged: if (board.agents.length > 0 && !board.agents.some(a => a.id === engine)) engine = board.agents[0].id

    component Says: Label { Layout.fillWidth: true; track: 0; wrapMode: Text.Wrap; font.pixelSize: 12; color: Theme.fg }
    component Small: Label { track: 0; font.pixelSize: 11; elide: Text.ElideRight }
    component Input: Controls.TextField {
        Layout.fillWidth: true
        color: Theme.fg; placeholderTextColor: Theme.dim; selectionColor: Theme.neon; selectedTextColor: Theme.bg
        font { family: Appearance.font.family.main; pixelSize: 12 }
        padding: 9
        background: Rectangle { radius: 6; color: Qt.alpha(Theme.neon, 0.04); border.color: Qt.alpha(Theme.neon, parent.activeFocus ? 0.5 : 0.17) }
    }
    component Choice: CodexButton { implicitHeight: 26; implicitWidth: Math.max(44, contentItem.implicitWidth + 16) }

    Flickable {
        id: flick
        anchors { fill: parent; leftMargin: 10; rightMargin: 10; bottomMargin: 10 }
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded; width: 5 }

        ColumnLayout {
            id: column
            width: flick.width
            spacing: 10

            CodexCard {
                visible: root.problem !== ""
                accent: Theme.rose
                Says { text: root.problem; color: Theme.rose }
            }

            Repeater {
                model: root.board.asks
                CodexCard {
                    id: ask
                    required property var modelData
                    accent: Theme.amber
                    title: modelData.agent + " asks"
                    detail: modelData.wants
                    Says { text: ask.modelData.what; maximumLineCount: 12; elide: Text.ElideRight }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        CodexButton { text: "Allow"; accent: Theme.mint; selected: true; onClicked: root.den("answer", ask.modelData.id, "yes") }
                        CodexButton { text: "Always allow this agent"; accent: Theme.amber; onClicked: root.den("answer", ask.modelData.id, "always") }
                        CodexButton { text: "No"; accent: Theme.rose; onClicked: root.den("answer", ask.modelData.id, "no") }
                    }
                }
            }

            Repeater {
                model: root.board.working
                CodexCard {
                    id: work
                    required property var modelData
                    accent: Theme.mint
                    title: root.title(modelData.with) + " is at work"
                    detail: root.lasts(modelData.at)
                    Says { text: work.modelData.task; maximumLineCount: 3; elide: Text.ElideRight }
                    RowLayout {
                        Layout.fillWidth: true
                        Small { Layout.fillWidth: true; color: Theme.dim; text: work.modelData.steps > 0 ? work.modelData.steps + (work.modelData.steps === 1 ? " step · " : " steps · ") + work.modelData.step.replace(/_/g, " ") : "Thinking…" }
                        CodexButton { text: "Stop"; accent: Theme.rose; onClicked: root.den("stop", work.modelData.id) }
                    }
                }
            }

            CodexCard {
                title: "Give a task"
                detail: root.later ? "Later" : "Now"
                Input { id: task; focus: true; placeholderText: "What shall it do?"; onAccepted: root.give() }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: root.board.agents
                        Choice { required property var modelData; text: modelData.title; selected: root.engine === modelData.id; onClicked: root.engine = modelData.id }
                    }
                }
                Says { visible: root.ready && root.board.agents.length === 0; color: Theme.amber; text: "There is no agent on this computer yet. Mirai's installer can add one." }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: root.trusts
                        Choice { required property var modelData; text: modelData[1]; accent: modelData[0] === "trust" ? Theme.amber : Theme.neon; selected: root.trust === modelData[0]; onClicked: root.trust = modelData[0] }
                    }
                }
                Small { Layout.fillWidth: true; wrapMode: Text.Wrap; color: root.trust === "trust" ? Theme.amber : Theme.dim; text: (root.trusts.find(t => t[0] === root.trust) ?? ["", "", ""])[2] + (root.later && root.trust !== "trust" ? ". When nobody answers, the answer is no" : "") }
                RowLayout {
                    visible: root.later
                    Layout.fillWidth: true
                    Input { id: when; placeholderText: "14:30, mon-fri 9:00, every 2h, 2027-01-30 9:00"; onAccepted: root.give() }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Choice { text: "Now"; selected: !root.later; onClicked: root.later = false }
                    Choice { text: "At a time"; selected: root.later; onClicked: { root.later = true; when.forceActiveFocus() } }
                    Item { Layout.fillWidth: true }
                    CodexButton { text: root.later ? "Plan it" : "Start"; accent: Theme.mint; selected: true; enabled: task.text.trim() !== "" && (!root.later || when.text.trim() !== ""); onClicked: root.give() }
                }
            }

            CodexCard {
                visible: root.board.plans.length > 0
                title: "Planned"
                detail: root.board.plans.filter(p => !p.off && p.next !== "").length + " to come"
                Repeater {
                    model: root.board.plans
                    ColumnLayout {
                        id: plan
                        required property var modelData
                        readonly property bool over: modelData.next === ""
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Says { text: plan.modelData.task; maximumLineCount: 2; elide: Text.ElideRight; color: plan.modelData.off || plan.over ? Theme.dim : Theme.fg }
                            Glyph { symbol: "play_arrow"; size: 16; Accessible.name: "Do it now"; onClicked: root.launch("now", plan.modelData.id) }
                            Glyph { visible: !plan.over; symbol: plan.modelData.off ? "toggle_off" : "toggle_on"; on: !plan.modelData.off; size: 16; Accessible.name: plan.modelData.off ? "Switch on" : "Switch off"; onClicked: root.den(plan.modelData.off ? "on" : "off", plan.modelData.id) }
                            Glyph { symbol: "delete"; danger: true; size: 16; Accessible.name: "Forget it"; onClicked: root.den("forget", plan.modelData.id) }
                        }
                        Small { Layout.fillWidth: true; color: Theme.dim; text: [plan.modelData.when, plan.modelData.off ? "off" : plan.over ? "over" : "next " + plan.modelData.next, root.title(plan.modelData.with), plan.modelData.trust].join(" · ") }
                        Small { visible: plan.modelData.missed !== ""; Layout.fillWidth: true; color: Theme.amber; text: "Missed " + plan.modelData.missed + ": the computer was off or asleep" }
                    }
                }
            }

            CodexCard {
                visible: root.board.changes.length > 0
                title: "What they changed"
                Repeater {
                    model: root.board.changes.slice(0, 6)
                    RowLayout {
                        id: change
                        required property var modelData
                        Layout.fillWidth: true
                        Small { Layout.fillWidth: true; color: Theme.fg; font.pixelSize: 12; text: change.modelData.name }
                        Small { color: Theme.dim; text: root.ago(change.modelData.at) }
                        Choice { text: "Undo"; accent: Theme.amber; onClicked: root.den("back", change.modelData.id, String(change.modelData.at)) }
                    }
                }
            }

            CodexCard {
                visible: root.board.runs.length > 0
                title: "Done"
                Repeater {
                    model: root.board.runs.slice(0, 8)
                    ColumnLayout {
                        id: run
                        required property var modelData
                        readonly property string key: modelData.at + modelData.by
                        readonly property bool whole: root.open === key
                        Layout.fillWidth: true
                        spacing: 2
                        Says { text: run.whole ? run.modelData.task : run.modelData.task.split("\n")[0]; maximumLineCount: run.whole ? 20 : 1; elide: Text.ElideRight }
                        Says { color: run.modelData.ok ? Theme.dim : Theme.amber; text: run.modelData.words || "It said nothing."; textFormat: Text.PlainText; maximumLineCount: run.whole ? 200 : 2; elide: Text.ElideRight }
                        Small { Layout.fillWidth: true; color: Theme.dim; opacity: 0.8; text: [root.title(run.modelData.with), root.ago(run.modelData.at), run.modelData.ok ? run.modelData.seconds + " s" : "did not work"].join(" · ") }
                        TapHandler { onTapped: root.open = run.whole ? "" : run.key }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
            }

            CodexCard {
                visible: root.board.did.length > 0
                title: "Step by step"
                Repeater {
                    model: root.board.did.slice(0, 15)
                    RowLayout {
                        id: step
                        required property var modelData
                        readonly property bool fine: modelData.end === "done"
                        Layout.fillWidth: true
                        spacing: 8
                        Small { Layout.preferredWidth: 90; color: Theme.dim; text: step.modelData.agent }
                        Small { Layout.fillWidth: true; color: Theme.fg; textFormat: Text.PlainText; text: step.modelData.what }
                        Small { color: step.fine ? Theme.dim : Theme.amber; text: step.fine ? root.ago(step.modelData.at) : step.modelData.end.split(":")[0] }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Small { Layout.fillWidth: true; color: Theme.dim; text: "What each may do: Den → Agents" }
                Choice { text: "Rules"; onClicked: Quickshell.execDetached(["den", "open", "agents"]) }
                Choice { text: "Chat"; onClicked: root.chat() }
            }
        }
    }
}
