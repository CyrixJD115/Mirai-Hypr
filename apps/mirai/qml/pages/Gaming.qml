import QtQuick
import Rt
import ".."

// How the computer stands while one plays, and what a game starts with.
Page {
    id: root
    readonly property var o: Rt.state.gaming
    /// The reading; nothing until there is one.
    readonly property var g: Rt.state.game ?? null
    rows: [mode, pacing, launch, bar]
    Watch { name: "gaming.watch"; wanted: root.win.active }
    property bool sought: false     // the curve, though it is off
    function find(key) {
        if (key !== "desktop:gameCurve") return [mode, pacing, launch, bar].map(s => s.find(key)).find(r => r) ?? null;
        sought = true;
        return heat;
    }
    component Small: Words { width: parent?.width ?? 0; wrapMode: Text.WordWrap; lineHeight: 1.25; color: Look.dim; font.pixelSize: 11 }

    // ---- now ----

    Card {
        a: root.win.part(1)
        pad: 20
        Note { visible: !root.g; text: "Reading displays and sensors\u2026"; busy: true }
        Flow {
            id: now
            visible: !!root.g
            readonly property var rings: root.g?.rings ?? []
            readonly property bool wide: width > 640
            width: parent.width; spacing: 24
            Row {
                id: gauges
                spacing: 18
                Repeater {
                    model: now.rings.length
                    Column {
                        id: gauge
                        required property int index
                        readonly property var r: now.rings[index] ?? ["", 0, "", false]
                        spacing: 7
                        Ring {
                            id: ring
                            objectName: "ring " + gauge.r[0]
                            property real shown: gauge.r[1]
                            Behavior on shown { enabled: Look.motion && sight.seen; NumberAnimation { duration: Look.slow; easing.type: Easing.InOutSine } }
                            Sight { id: sight }
                            width: 92; value: shown; danger: gauge.r[3]
                            Accessible.name: gauge.r[0] + " " + Math.round(gauge.r[1] * 100) + " %, " + gauge.r[2]
                            Column {
                                anchors.centerIn: parent
                                Words { mono: true; anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(ring.shown * 100); color: gauge.r[3] ? Look.danger : Look.fg; font { pixelSize: 22; weight: Font.Light } }
                                Words { width: 62; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: gauge.r[2]; color: Look.dim; font.pixelSize: 9 }
                            }
                        }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; caps: true; text: gauge.r[0]; color: Look.dim }
                    }
                }
            }
            Flow {
                id: facts
                readonly property int across: width > 420 ? 3 : width > 260 ? 2 : 1
                anchors.verticalCenter: undefined
                width: now.wide ? now.width - gauges.width - 24 : now.width
                topPadding: now.wide ? 14 : 0
                spacing: 14
                Repeater {
                    model: root.g?.readings.length ?? 0
                    Column {
                        id: fact
                        required property int index
                        readonly property var r: root.g?.readings[index] ?? ["", "", ""]
                        width: Math.floor((facts.width - 14 * (facts.across - 1)) / facts.across); spacing: 6
                        Words { caps: true; text: fact.r[0]; color: Look.second }
                        Words { objectName: "reading " + fact.r[0]; width: parent.width; elide: Text.ElideRight; text: fact.r[1]; font { pixelSize: 21; weight: Font.Light } }
                        Small { text: fact.r[2] }
                    }
                }
            }
        }
        Fold {
            shown: (root.g?.screens.length ?? 0) > 0
            Pills { most: parent.width; of: root.g?.screens ?? []; value: root.o.screen; onChosen: name => root.win.set("desktop:gameMonitor", name) }
        }
        Repeater {
            model: root.g?.warnings.length ?? 0
            Small { required property int index; objectName: "warning " + index; readonly property var w: root.g?.warnings[index] ?? ["", false]; text: w[0]; color: w[1] ? Look.danger : Look.dim; font.pixelSize: w[1] ? 12 : 11 }
        }
    }
    Sections { id: mode; win: root.win; from: 2; only: ["Game mode"] }

    // ---- heat and fans ----

    Card {
        a: root.win.part(4)
        name: "Cooling history"
        gap: 15
        Note { visible: !root.g; text: "Checking cooling\u2026"; busy: true }
        Flow {
            id: traces
            readonly property int many: root.g?.traces.length ?? 0
            readonly property bool wide: width > 520
            visible: many > 0
            width: parent.width; spacing: 24
            Repeater {
                model: traces.many
                Column {
                    id: trace
                    required property int index
                    readonly property var t: root.g?.traces[index] ?? ({ name: "", says: "", past: [] })
                    readonly property color tone: index ? Look.second : Look.accent
                    width: traces.wide && traces.many > 1 ? Math.floor((traces.width - 24) / 2) : traces.width; spacing: 6
                    Row { spacing: 10; Words { text: trace.t.name; color: trace.tone } Words { mono: true; text: trace.t.says; color: trace.tone } }
                    Trace {
                        id: line
                        objectName: "trace " + trace.t.name
                        width: parent.width; height: 54; past: trace.t.past; room: root.g?.room ?? 32; steps: Math.min(8, root.g?.steps ?? 1); tone: trace.tone
                        // It moves in while the reading is new, and then rests.
                        readonly property int n: root.g?.n ?? 0
                        onNChanged: if (Look.motion && root.win.active && there.seen) come.restart()
                        Sight { id: there }
                        NumberAnimation { id: come; target: line; property: "slide"; from: 0; to: 1; duration: Look.slow; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
        Small { visible: !!root.g; objectName: "fans"; text: root.g?.fans ?? "" }
        Field {
            visible: !!root.g
            title: "Fan curves"; help: root.g?.channels ?? ""
            Press { visible: root.g?.editor ?? false; objectName: "cooler"; words: "CoolerControl"; tone: "main"; onClicked: root.win.ask("gaming.cooler") }
            Words { visible: !(root.g?.editor ?? false); text: "CoolerControl unavailable"; color: Look.dim; font.pixelSize: 11 }
        }
        Small { visible: root.g?.curves ?? false; text: "In CoolerControl 5, create a Graph profile. Under Modes, map each system power plan to a saved curve, including your desktop plan." }
    }
    Sections { id: pacing; win: root.win; from: 5; only: ["Frame pacing"]; without: ["desktop:gameCurve"] }

    // ---- less to draw when it is hot ----

    Fold {
        shown: root.o.thermal || root.sought
        Card {
            over: Found { id: heat }
            Field {
                title: "CPU " + editor.p[0] + " \u00B0C   \u00B7   " + editor.p[1] + "% of cap"
                help: root.g?.limit ?? ""
                Press { objectName: "reset curve"; glyph: "\u{F0450}"; words: "Reset"; enabled: root.o.curveSet; onClicked: root.win.ask("reset", "desktop:gameCurve") }
            }
            CurveEditor {
                id: editor
                win: root.win; command: "gaming.edit"; c: root.o
                curve.implicitHeight: 200
                now: root.g?.heat ? [root.g.heat, root.g.heat] : null
                names: ["CPU \u00B0C", "% of cap"]; labels: ["Temperature", "Of the cap"]; units: ["\u00B0C", "%"]
            }
            Small { text: "Click to add, drag to adjust or right-click to remove. The minimum is 10 FPS or your cap if lower. Fans stay under their existing controller." }
        }
    }
    Sections { id: launch; win: root.win; from: 6; only: ["Launch tools"] }

    // ---- how a game gets all this ----

    Card {
        a: root.win.part(8)
        name: "Steam launch options"
        gap: 12
        Small { text: "Paste this once into the game\u2019s Launch Options in native Steam. These options work independently of automatic game mode." }
        Small { visible: (root.g?.tools.length ?? 0) > 0; text: "Available   " + (root.g?.tools ?? []).join("  \u00B7  ") }
        Small { visible: !!root.g?.missing; objectName: "missing"; text: root.g?.missing ?? ""; color: Look.danger; font.pixelSize: 12 }
        Item {
            width: parent.width; height: Math.max(copy.height, line_.height)
            Words { id: line_; objectName: "steam line"; mono: true; width: parent.width - copy.width - 14; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.WrapAnywhere; text: root.o.line; color: Look.accent; font.pixelSize: 12 }
            Press { id: copy; objectName: "copy line"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } glyph: "\u{F018F}"; words: "Copy"; tone: "main"; enabled: !!root.g && !root.g.missing; onClicked: { Rt.copy(root.o.line); root.win.say("Copied.") } }
        }
        Small { text: root.o.scope ? "Restart the game to change the Gamescope cap. The game\u2019s VSync must be on." : "Start with a counter or limit enabled for live Super+G adjustments. Changing launch tools requires a restart." }
    }
    Sections { id: bar; win: root.win; from: 9; only: ["Game bar"] }
    Card {
        a: root.win.part(10)
        Field {
            title: "Super+G"; help: "Change profiles, check temperatures and tune the counter over a game."
            Press { objectName: "open bar"; words: "Open"; tone: "main"; onClicked: root.win.ask("gaming.bar") }
        }
    }
    Card {
        a: root.win.part(11)
        Field {
            title: "Gaming packages"; help: "Check versions and pending upgrades in the local pacman database. Run den game doctor for the full list."
            Press { id: check; objectName: "check packages"; property bool busy: false; words: busy ? "Checking\u2026" : "Check"; enabled: !busy; onClicked: { busy = true; root.win.ask("gaming.packages").then(() => check.busy = false) } }
        }
        Fold {
            shown: !!root.o.packages
            Column {
                width: parent.width; spacing: 6
                Small { objectName: "packages"; text: root.o.packages?.[0] ?? "" }
                Small { visible: text; text: (root.o.packages?.[1] ?? []).join("\n") }
            }
        }
    }
}
