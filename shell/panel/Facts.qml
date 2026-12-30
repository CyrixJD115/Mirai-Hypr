pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.services as II

// What rules can ask, as said in the catalog under `facts`. Each is looked up
// only when some rule asks for it.
Singleton {
    id: root
    // The numbers of this computer have to be read for it.
    readonly property bool reads: ["cpu", "memory", "heat"].some(k => Panels.asks.includes(k))
    property int counted: 0
    onReadsChanged: count()
    Component.onCompleted: count()
    function count() { const n = reads ? 1 : 0; Readings.users += n - counted; counted = n }

    readonly property var space: Hyprland.focusedMonitor?.activeWorkspace ?? null
    // By steps, so that a rule is not asked again for every bit of it.
    readonly property int cpu: Math.round((Readings.r.cpu ?? 0) * 100)
    readonly property int memory: Math.round((Readings.r.memory ?? 0) * 100)
    readonly property int heat: Math.round(Readings.r.heat ?? 0)
    readonly property int minute: Clock.h * 60 + Clock.m
    readonly property int day: Clock.now.getDay()

    function minutes(text) { const [h, m] = String(text).split(":").map(Number); return h * 60 + m }
    function value(what) {
        switch (what) {
        case "battery": return Math.round(II.Battery.percentage * 100);
        case "charging": return Sys.charging;
        case "screens": return Quickshell.screens.length;
        case "app": { const t = ToplevelManager.activeToplevel; return t?.activated ? t.appId : "" }
        case "windows": return space?.toplevels.values.length ?? 0;
        case "fullscreen": return space?.hasFullscreen ?? false;
        case "playing": return II.MprisController.isPlaying === true;
        case "cpu": return cpu;
        case "memory": return memory;
        case "heat": return heat;
        case "online": return II.Network.ethernet || II.Network.wifiStatus === "connected";
        case "mic": return II.Privacy.micActive;
        case "sharing": return II.Privacy.screenSharing;
        case "quiet": return II.Notifications.silent;
        case "theme": return Theme.pack?.name ?? "";
        }
        return undefined;
    }
    function holds(w) {
        const text = String(w.value ?? "").toLowerCase();
        switch (w.what) {
        case "time": return w.how === "after" ? minute >= minutes(text) : minute < minutes(text);
        case "day": { const yes = text === "work" ? day > 0 && day < 6 : text === "free" ? day === 0 || day === 6 : String(day) === text; return yes === (w.how !== "not") }
        case "workspace": return (String(space?.id ?? "") === text || (space?.name ?? "").toLowerCase() === text) === (w.how !== "not");
        case "pointed": return text !== "" && (Panels.pointedAt.toLowerCase() === text || Panels.part(Panels.pointedAt)?.kind === text) === (w.how !== "not");
        case "signal": return (Panels.signals[w.value] === true) === (w.how !== "not");
        case "battery": if (!Sys.hasBattery) return false;
        }
        const now = value(w.what);
        if (now === undefined) return false; // of a newer Mirai
        if (typeof now === "number") return w.how === "above" ? now > w.value : w.how === "below" ? now < w.value : now === w.value;
        if (typeof now === "boolean") return now === w.value;
        const is = w.how === "is" ? now.toLowerCase() === text : now.toLowerCase().includes(text);
        return is === (w.how !== "not");
    }
    /// All of them. From 22:00 until 6:00 is a night, and not never.
    function hold(all) {
        const from = all.find(w => w.what === "time" && w.how === "after"), to = all.find(w => w.what === "time" && w.how === "before");
        if (from && to && minutes(from.value) > minutes(to.value)) return (holds(from) || holds(to)) && all.every(w => w === from || w === to || holds(w));
        return all.every(holds);
    }
}
