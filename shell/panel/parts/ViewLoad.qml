pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services

// What each open app takes: its windows' programs and all they started. One look
// at /proc serves every rack, and none is taken while nobody can see one.
// Network is not here: the kernel does not tell it by program without root.
Singleton {
    id: root
    property var users: ({}) // who looks: every how many seconds
    function use(who, every) { users = Object.assign({}, users, { [who]: every }) }
    function drop(who) { const next = Object.assign({}, users); delete next[who]; users = next }
    readonly property int every: Math.min(60, ...Object.values(users))
    readonly property bool wanted: Object.keys(users).length > 0 && !Motion.resting

    /// { key, appId, windows }, in the order they were opened.
    readonly property var apps: TaskbarApps.gather([], null).map(a => ({ key: a.appId.toLowerCase(), appId: a.appId, windows: a.toplevels }))
    /// By key: { cpu, memory, disk, read, write, count, past }. `cpu` is in processor
    /// cores and undefined until there are two looks; `disk` false where it is not told.
    property var load: ({})

    property var before: null // { at, pids: { pid: { ticks, read, write } } }
    readonly property string owners: {
        const out = [];
        for (const a of apps) for (const w of a.windows) { const pid = TaskbarApps.clientOf(w)?.pid ?? 0; if (pid > 0) out.push(pid + "=" + a.key.replace(/\s/g, "_")) }
        return Array.from(new Set(out)).join(" ");
    }
    onOwnersChanged: if (wanted) soon.restart()
    onWantedChanged: if (wanted) { before = null; look.running = true; soon.restart() }
    Timer { id: soon; interval: 1200; onTriggered: if (root.wanted) look.running = true }
    Timer { interval: root.every * 1000; repeat: true; running: root.wanted; onTriggered: look.running = true }
    Process {
        id: look
        // A line for each program that belongs to a window. One that opened a window
        // of its own counts there, and not where it was started from.
        command: ["sh", "-c", 'exec awk -v "owners=$1" \'' + `
            function first(file,  line) { line = ""; if ((getline line < file) > 0) { close(file); return line } close(file); return "" }
            BEGIN { n = split(owners, all, " "); for (i = 1; i <= n; i++) { cut = index(all[i], "="); own[substr(all[i], 1, cut - 1)] = substr(all[i], cut + 1) } }
            { pid = $1; line = $0; while ((cut = index(line, ")")) > 0) line = substr(line, cut + 1); split(line, f, " "); up[pid] = f[2]; ticks[pid] = f[12] + f[13]; born[pid] = f[20]; nextfile }
            END {
                split(first("/proc/uptime"), u, " "); print "at", u[1]
                for (pid in up) {
                    for (p = pid; p > 1 && !(p in own) && (p in up); p = up[p]);
                    if (!(p in own)) continue
                    split(first("/proc/" pid "/statm"), m, " "); r = w = -1; io = "/proc/" pid "/io"
                    while ((getline line < io) > 0) { split(line, v, " "); if (v[1] == "read_bytes:") r = v[2]; if (v[1] == "write_bytes:") w = v[2] }
                    close(io); print own[p], pid ":" born[pid], ticks[pid], m[2] - m[3], r, w
                }
            }` + '\' /proc/[0-9]*/stat 2>/dev/null', "look", root.owners]
        stdout: StdioCollector { onStreamFinished: root.read(text) }
    }
    function read(text) {
        const now = { at: 0, pids: {} }, sum = {}, was = before;
        for (const line of text.split("\n")) {
            const f = line.split(" ");
            if (f[0] === "at") { now.at = Number(f[1]); continue }
            if (f.length < 6) continue;
            const one = { ticks: Number(f[2]), read: Number(f[4]), write: Number(f[5]) }, old = was?.pids[f[1]];
            const s = sum[f[0]] ?? (sum[f[0]] = { ticks: 0, memory: 0, read: 0, write: 0, disk: false, count: 0 });
            now.pids[f[1]] = one;
            s.count++;
            s.memory += Number(f[3]) * 4096;
            if (one.read >= 0) s.disk = true;
            // One started since the last look began at nothing. Any other that was not
            // there belonged to someone else, and what it did before is not of now.
            const from = old ?? (was && Number(f[1].split(":")[1]) / 100 >= was.at ? { ticks: 0, read: 0, write: 0 } : one);
            s.ticks += Math.max(0, one.ticks - from.ticks);
            s.read += Math.max(0, one.read - Math.max(0, from.read));
            s.write += Math.max(0, one.write - Math.max(0, from.write));
        }
        if (!now.at) return;
        const seconds = was ? now.at - was.at : 0;
        if (was && seconds < 0.3) return;
        const next = {};
        for (const key in sum) {
            // An app met for the first time has run for longer than since the last look.
            const s = sum[key], known = was && load[key] && seconds < 120, cpu = known ? s.ticks / 100 / seconds : undefined;
            next[key] = { cpu: cpu, memory: s.memory, disk: s.disk, read: known ? s.read / seconds : 0, write: known ? s.write / seconds : 0, count: s.count,
                past: known ? [...load[key].past.slice(-47), cpu] : load[key]?.past ?? [] };
        }
        before = now;
        load = next;
    }
    function of(key) { return load[key.replace(/\s/g, "_")] ?? null }
}
