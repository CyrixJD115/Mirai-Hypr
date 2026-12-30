pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.core
import qs.services

// What happened today, for the timelines. Songs and the apps in use are noted
// from the moment a timeline asks for them. They stay in memory and are gone
// with the shell: nothing is written down or sent.
Singleton {
    id: root
    property var users: ({}) // who: { apps, songs, agents }
    function use(who, what) { users = Object.assign({}, users, { [who]: what }) }
    function drop(who) { const next = Object.assign({}, users); delete next[who]; users = next }
    readonly property var asked: Object.values(users)
    readonly property bool apps: asked.some(u => u.apps)
    readonly property bool songs: asked.some(u => u.songs)
    readonly property bool agents: asked.some(u => u.agents)

    function midnight(add) { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + (add ?? 0)).getTime() }
    // Those of yesterday go.
    function today(list) { const from = midnight(); return list.filter(e => (e.to ?? e.at) >= from).slice(-600) }

    // ---- the app in use ----

    property var spans: [] // { appId, from, to }
    property var span: null // the one that goes on: { appId, from }
    readonly property string using: apps && !GlobalStates.screenLocked ? TaskbarApps.canonicalId(ToplevelManager.activeToplevel?.appId ?? "") : ""
    onUsingChanged: {
        const now = Date.now();
        if (span && now - span.from >= 5000) {
            const last = spans[spans.length - 1];
            // Back again after a moment elsewhere: still the same.
            spans = last?.appId === span.appId && span.from - last.to < 30000 ? [...spans.slice(0, -1), { appId: last.appId, from: last.from, to: now }] : today([...spans, { appId: span.appId, from: span.from, to: now }]);
        }
        span = using ? { appId: using, from: now } : null;
    }
    onAppsChanged: if (!apps) { spans = []; span = null }

    // ---- songs ----

    property var played: [] // { at, title, artist }
    readonly property string song: songs && MprisController.isPlaying && MprisController.activePlayer?.trackTitle ? MprisController.activePlayer.trackTitle + "\n" + (MprisController.activePlayer.trackArtist ?? "") : ""
    onSongChanged: if (song) settle.restart()
    onSongsChanged: if (!songs) played = []
    Timer { // the title comes before the artist, and what is skipped was not heard
        id: settle
        interval: 2500
        onTriggered: {
            if (!root.song) return;
            const [title, artist] = root.song.split("\n"), last = root.played[root.played.length - 1];
            if (last?.title !== title || last?.artist !== artist) root.played = root.today([...root.played, { at: Date.now() - interval, title: title, artist: artist }]);
        }
    }

    // ---- agents: from Den ----

    property var runs: [] // { at, to, task, by, ok }
    property var plans: [] // { at, task, when }
    function look() { if (agents) board.running = true }
    onAgentsChanged: look()
    Timer { interval: 300000; repeat: true; running: root.agents; onTriggered: root.look() }
    Process {
        id: board
        command: ["den", "agent", "board"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const b = JSON.parse(text);
                    root.runs = b.runs.map(r => ({ at: (r.at - r.seconds) * 1000, to: r.at * 1000, task: r.task.split("\n")[0], by: r.by, ok: r.ok }));
                    root.plans = b.plans.filter(p => !p.off).map(p => ({ at: root.moment(p.next), task: p.name, when: p.when })).filter(p => p.at > 0);
                } catch (e) { console.warn("timeline:", e.message) }
            }
        }
    }
    /// "today 14:00" as a moment. Other days are not on the line.
    function moment(said) {
        const m = String(said).match(/^(today|tomorrow) (\d+):(\d+)$/);
        if (!m) return 0;
        const d = new Date();
        return new Date(d.getFullYear(), d.getMonth(), d.getDate() + (m[1] === "tomorrow" ? 1 : 0), Number(m[2]), Number(m[3])).getTime();
    }
}
