import QtQuick
import Quickshell
import qs.core
import qs.parts as Mirai
import qs.services

// Today as a line: which app was in use, what was told, played and done, and what
// agents are to do. It moves once a minute. Only what really is known is on it.
BitPart {
    id: root
    readonly property bool whole: opt("span") === "day"
    /// What it would take if nothing else wanted room. It says so without looking at `room`.
    readonly property real ideal: opt("width")
    readonly property real avail: Math.min(room, opt("width"))
    implicitWidth: vertical ? host.thick : avail
    implicitHeight: vertical ? avail : host.thick
    readonly property real across: vertical ? width : height
    readonly property real along: vertical ? height : width

    SystemClock { id: clock; precision: SystemClock.Minutes; enabled: root.awake }
    readonly property double now: Math.max(clock.date.getTime(), opened)
    property double opened: Date.now()
    onAwakeChanged: if (awake) opened = Date.now()
    readonly property int day: new Date(now).getDate()
    readonly property double from: { if (whole) { day; return ViewDay.midnight() } return now - opt("hours") * 3600000 * 0.7 }
    readonly property double to: { if (whole) { day; return ViewDay.midnight(1) } return from + opt("hours") * 3600000 }
    function place(t) { return Math.round((t - from) / (to - from) * (along - 2)) + 1 }

    property bool counted: false
    readonly property string who: host.pid + "@" + host.screenName + "/" + me.id
    readonly property string wants: [opt("apps"), opt("songs"), opt("agents")].join()
    property string known
    // Not only while it is seen: a song is over when somebody looks.
    function count() { if (counted) ViewDay.drop(known); known = who; counted = true; ViewDay.use(known, { apps: opt("apps"), songs: opt("songs"), agents: opt("agents") }) }
    onWantsChanged: if (counted) count()
    Component.onCompleted: count()
    Component.onDestruction: if (counted) ViewDay.drop(known)

    // ---- what is on it ----

    readonly property var spans: {
        if (!opt("apps")) return [];
        const all = ViewDay.span ? [...ViewDay.spans, { appId: ViewDay.span.appId, from: ViewDay.span.from, to: Math.max(now, ViewDay.span.from) }] : ViewDay.spans;
        return all.filter(s => s.to > from && s.from < to);
    }
    /// { at, to, kind, text, more, bad }, in order.
    readonly property var events: {
        const out = [];
        if (opt("notes")) for (const n of Notifications.list) out.push({ at: n.time, kind: "note", text: n.summary || n.appName, more: n.appName, bad: n.urgency === "critical" || n.urgency === "2" });
        if (opt("songs")) for (const s of ViewDay.played) out.push({ at: s.at, kind: "song", text: s.title, more: s.artist });
        if (opt("agents")) {
            for (const r of ViewDay.runs) out.push({ at: r.at, to: r.to, kind: "run", text: r.task, more: r.by, bad: !r.ok });
            for (const p of ViewDay.plans) if (p.at > now) out.push({ at: p.at, kind: "plan", text: p.task, more: p.when });
        }
        return out.filter(e => (e.to ?? e.at) >= from && e.at < to).sort((a, b) => a.at - b.at);
    }
    readonly property var todo: opt("tasks") ? Array.from(Todo.list).filter(t => !t.done).map(t => t.content) : []
    readonly property var signs: ({ note: "notifications", song: "music_note", run: "smart_toy", plan: "schedule" })
    readonly property var tones: ({ note: Theme.peri, song: Theme.violet, run: Theme.mint, plan: Theme.amber })
    function inkOf(e) { return e.bad ? Theme.rose : tones[e.kind] }
    // An app keeps its colour through the day.
    function inkFor(appId) { let h = 0; for (const c of appId.toLowerCase()) h = (h * 31 + c.charCodeAt(0)) % 997; return [root.tone, Theme.peri, Theme.violet, Theme.mint][h % 4] }
    /// Neighbours nobody could tell apart are one mark.
    function merged(kinds, size) {
        const out = [];
        for (const e of events) {
            if (!kinds.includes(e.kind)) continue;
            const x = place(e.at), end = e.to ? Math.max(x + size, place(e.to)) : x + size, last = out[out.length - 1];
            if (last && x < last.x + last.long + 1) { last.long = Math.max(last.long, end - last.x); last.n++; if (e.bad) last.ink = Theme.rose; continue }
            out.push({ x: x, long: end - x, n: 1, ink: inkOf(e), kind: e.kind });
        }
        return out;
    }
    readonly property var bars: { // the use of apps in whole pixels
        const out = [];
        for (const s of spans) {
            const a = Math.max(0, place(s.from)), b = Math.min(along, Math.max(a + 1, place(s.to))), ink = String(inkFor(s.appId)), last = out[out.length - 1];
            if (last && a <= last.x + last.long && (ink === last.ink || b <= last.x + last.long)) last.long = Math.max(last.long, b - last.x);
            else out.push({ x: last ? Math.max(a, last.x + last.long) : a, long: Math.max(1, b - (last ? Math.max(a, last.x + last.long) : a)), ink: ink });
        }
        return out;
    }

    // ---- drawing ----

    // From the screen's edge inwards: words, notices, the line, songs and agents.
    readonly property bool scaled: opt("scale") && across >= 34 * textScale
    readonly property real letters: scaled ? Math.round(small * 1.15) : 0
    readonly property real field: across - letters - 6
    readonly property real middle: letters + 3 + field * 0.52
    readonly property real thin: Math.max(3, Math.round(field * 0.16))
    component Mark: Rectangle { // along and across, whichever way the panel lies
        property real at: 0
        property real long: 1
        property real up: 0
        property real tall: 1
        x: root.vertical ? up : at; y: root.vertical ? at : up
        width: root.vertical ? tall : long; height: root.vertical ? long : tall
    }
    readonly property real nowAt: place(now)
    Mark { at: 0; long: root.along; up: root.middle; tall: 1; color: Qt.alpha(Theme.steel, 0.9) }
    Mark { at: 0; long: Math.max(0, Math.min(root.along, root.nowAt)); up: root.middle; tall: 1; color: Qt.alpha(root.tone, 0.7) }
    readonly property int stride: { // hours between two marks with words
        const per = along / ((to - from) / 3600000);
        return [1, 2, 3, 4, 6, 12, 24].find(h => h * per >= (vertical ? 1.8 : 2.6) * small) ?? 24;
    }
    Repeater {
        model: {
            const out = [], d = new Date(root.from);
            d.setMinutes(0, 0, 0);
            for (let t = d.getTime(); t <= root.to; t += 3600000) if (t >= root.from) out.push(t);
            return out;
        }
        Item {
            id: hour
            required property var modelData
            readonly property int h: new Date(modelData).getHours()
            readonly property bool large: h % root.stride === 0
            readonly property real at: root.place(modelData)
            Mark { at: hour.at; up: root.middle - (hour.large ? 3 : 1); tall: hour.large ? 7 : 3; color: Qt.alpha(hour.large ? Theme.dim : Theme.steel, 0.8) }
            Mirai.Label {
                visible: root.scaled && hour.large && hour.at > width / 2 && hour.at < root.along - width / 2
                text: hour.h; track: 0; font.pixelSize: root.small; color: Theme.dim
                x: root.vertical ? (root.letters - width) / 2 + 2 : hour.at - width / 2; y: root.vertical ? hour.at - height / 2 : (root.letters - height) / 2 + 2
            }
        }
    }
    Repeater {
        model: root.bars
        Mark { required property var modelData; at: modelData.x; long: modelData.long; up: root.middle - Math.floor(root.thin / 2); tall: root.thin; color: Qt.alpha(modelData.ink, 0.75) }
    }
    Repeater { // told: a taller one is several
        model: root.merged(["note"], 2)
        Mark { required property var modelData; at: modelData.x; long: modelData.long; tall: Math.round(root.field * Math.min(0.4, 0.22 + 0.06 * (modelData.n - 1))); up: root.middle - root.thin / 2 - 2 - tall; color: modelData.ink }
    }
    Repeater {
        model: root.merged(["song"], 3)
        Mark { required property var modelData; at: modelData.x; long: modelData.long; tall: 3; up: root.middle + root.thin / 2 + 3; color: modelData.ink }
    }
    Repeater {
        model: root.merged(["run", "plan"], 4)
        Mark { required property var modelData; at: modelData.x; long: modelData.long; tall: Math.max(3, Math.round(root.field * 0.14)); up: root.middle + root.field * 0.46 - tall
            color: modelData.kind === "plan" ? "transparent" : modelData.ink; border { width: modelData.kind === "plan" ? 1 : 0; color: modelData.ink } }
    }
    Mark { // now
        at: root.nowAt; long: 2; up: root.letters + 1; tall: root.across - root.letters - 2; color: Qt.lighter(root.tone, 1.25)
        Behavior on at { NumberAnimation { duration: Theme.slow } }
        Rectangle { anchors.centerIn: parent; width: root.vertical ? parent.width : 8; height: root.vertical ? 8 : parent.height; color: Qt.alpha(root.tone, 0.18) }
    }

    // ---- under the pointer ----

    readonly property real aim: { // in steps, so that not each pixel is a new answer
        const p = pointed ? (vertical ? spot.position.y : spot.position.x) : 0;
        return Math.max(0, Math.min(along, Math.round(p / 3) * 3));
    }
    Mark { visible: root.curious; at: root.aim; up: root.letters + 1; tall: root.across - root.letters - 2; color: Qt.alpha(Theme.fg, 0.6) }
    readonly property double aimed: from + (aim - 1) / Math.max(1, along - 2) * (to - from)
    readonly property double near: (to - from) / Math.max(1, along) * 6
    function clockOf(t) { return Qt.formatTime(new Date(t), Settings.o.clock24 ? "HH:mm" : "h:mm AP") }
    function lasting(ms) { const m = Math.round(ms / 60000); return m < 1 ? "under a minute" : m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60 ? m % 60 + " min" : "") }
    onClicked: button => { if (button === Qt.LeftButton) ask() }
    onCuriousChanged: if (curious) { opened = Date.now(); ViewDay.look() }
    BitPopup {
        target: root; wanted: root.curious; tone: root.tone; reachable: false
        Column {
            id: more
            readonly property var here: root.events.filter(e => e.at <= root.aimed + root.near && (e.to ?? e.at) >= root.aimed - root.near)
            readonly property var span: root.spans.find(s => s.from <= root.aimed + root.near / 2 && s.to >= root.aimed - root.near / 2) ?? null
            readonly property var used: {
                const sum = {};
                for (const s of root.spans) sum[s.appId] = (sum[s.appId] ?? 0) + s.to - Math.max(s.from, root.from);
                return Object.entries(sum).sort((a, b) => b[1] - a[1]).slice(0, 4);
            }
            spacing: 5
            Mirai.Label { text: root.clockOf(root.aimed) + (root.aimed > root.now ? ", still to come" : ""); color: root.tone; font.pixelSize: 13 }
            BitLine { visible: !!more.span; width: 290; symbol: "web_asset"; text: more.span ? ViewPlaces.named(more.span.appId) : ""; value: more.span ? root.clockOf(more.span.from) + " – " + root.clockOf(more.span.to) : ""; tone: more.span ? root.inkFor(more.span.appId) : root.tone }
            Repeater {
                model: more.here.slice(0, 7)
                BitLine { required property var modelData; width: 290; symbol: root.signs[modelData.kind]; text: modelData.text + (modelData.more ? " · " + modelData.more : ""); value: root.clockOf(modelData.at); tone: root.inkOf(modelData) }
            }
            Mirai.Label { visible: more.here.length > 7; text: "and " + (more.here.length - 7) + " more"; track: 0 }
            Mirai.Label { visible: !more.span && more.here.length === 0; text: root.aimed > root.now ? "Nothing planned" : "Nothing known"; track: 0.2 }
            Item { visible: more.used.length > 0; width: 290; height: 18; Mirai.Label { anchors.bottom: parent.bottom; text: "In use" } }
            Repeater {
                model: more.used
                BitLine { required property var modelData; width: 290; symbol: "timer"; text: ViewPlaces.named(modelData[0]); value: root.lasting(modelData[1]); tone: root.inkFor(modelData[0]) }
            }
            Item { visible: root.todo.length > 0; width: 290; height: 18; Mirai.Label { anchors.bottom: parent.bottom; text: "To do" } }
            Repeater {
                model: root.todo.slice(0, 5)
                BitLine { required property string modelData; width: 290; symbol: "check_box_outline_blank"; text: modelData; tone: Theme.amber }
            }
            Mirai.Label { visible: root.todo.length > 5; text: "and " + (root.todo.length - 5) + " more"; track: 0 }
        }
    }
}
