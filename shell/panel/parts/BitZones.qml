pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What time it is elsewhere. Qt knows no zones, so `date` says how far each one
// is off. That only changes at a quarter of an hour, so one look then is enough
// for all clocks, and one more after the computer slept.
Singleton {
    id: root
    property var users: ({}) // zone: how many clocks
    property var offsets: ({}) // zone: minutes, or null when there is no such zone
    readonly property var zones: Object.keys(users)
    function use(zone) { if (!zone) return; users = Object.assign({}, users, { [zone]: (users[zone] ?? 0) + 1 }); if (!(zone in offsets)) soon.restart() }
    function drop(zone) { if (!zone) return; const next = Object.assign({}, users); if (--next[zone] <= 0) delete next[zone]; users = next }

    /// The time there as { y, o, d, h, m, s }, or null while it is not known.
    function at(zone, now) {
        const off = zone ? offsets[zone] : -now.getTimezoneOffset();
        if (typeof off !== "number") return null;
        const t = new Date(now.getTime() + off * 60000);
        return { y: t.getUTCFullYear(), o: t.getUTCMonth(), d: t.getUTCDate(), h: t.getUTCHours(), m: t.getUTCMinutes(), s: t.getUTCSeconds() };
    }
    /// In words. An hour that is skipped here can still be there, so the hours are
    /// written on a day without such a change, unless the format asks for the day.
    function say(t, format) {
        const day = /[dMy]/.test(format.replace(/'[^']*'/g, ""));
        const hour = /[hHmsz]/.test(format.replace(/'[^']*'/g, ""));
        return Qt.locale().toString(day ? new Date(t.y, t.o, t.d, hour ? t.h : 12, t.m, t.s) : new Date(2000, 0, 15, t.h, t.m, t.s), format);
    }
    /// How far from here: "+7 h", "-3:30 h", with the day when it is another one.
    function apart(zone, now) {
        const there = at(zone, now), here = at("", now);
        if (!there) return zone in offsets ? "No such time zone" : "";
        const by = offsets[zone] + now.getTimezoneOffset(), n = Math.abs(by);
        const days = Math.sign(Date.UTC(there.y, there.o, there.d) - Date.UTC(here.y, here.o, here.d));
        return (by === 0 ? "Same time" : (by > 0 ? "+" : "−") + Math.floor(n / 60) + (n % 60 ? ":" + String(n % 60).padStart(2, "0") : "") + " h") + (days > 0 ? " · tomorrow" : days < 0 ? " · yesterday" : "");
    }

    Timer { id: soon; interval: 50; onTriggered: root.look() }
    function look() { if (zones.length && !ask.running) { ask.asked = zones; ask.running = true } }
    property double last: 0
    SystemClock {
        id: clock
        enabled: root.zones.length > 0
        precision: SystemClock.Minutes
        onDateChanged: {
            const now = date.getTime(), gap = now - root.last;
            root.last = now;
            if (date.getMinutes() % 15 === 0 || Math.abs(gap) > 90000) root.look();
        }
    }
    Process {
        id: ask
        property var asked: []
        command: ["sh", "-c", 'for z in "$@"; do if [ -f "/usr/share/zoneinfo/$z" ]; then echo "$z $(TZ=":$z" date +%z)"; else echo "$z none"; fi; done', "zones", ...asked]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = {};
                for (const line of text.trim().split("\n")) {
                    const cut = line.lastIndexOf(" "), m = line.slice(cut + 1).match(/^([+-])(\d\d)(\d\d)$/);
                    next[line.slice(0, cut)] = m ? (m[1] === "-" ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3])) : null;
                }
                root.offsets = next;
            }
        }
        onExited: if (root.zones.some(z => !(z in root.offsets))) soon.restart()
    }
}
