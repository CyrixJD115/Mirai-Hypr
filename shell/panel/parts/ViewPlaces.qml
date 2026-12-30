pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services

// Where every window is, for the parts that draw them: the window itself with
// what Hyprland says of it.
Singleton {
    id: root
    /// { key, window, client, place, name, screen }, by workspace and then as they
    /// stand on it. `place` is the workspace's number, or 0 where it has only a name.
    /// Hyprland is asked at every event, such as a title that changes, so this list is
    /// only a new one when something in it moved: all that is drawn hangs on it.
    property var windows: []
    readonly property string traits: JSON.stringify(found.map(w => [w.key, w.group, w.screen, w.client.at, w.client.size, w.client.floating, w.client.fullscreen, w.client.focusHistoryID]))
    onTraitsChanged: windows = found
    Component.onCompleted: windows = found
    readonly property var found: {
        const out = [];
        for (const w of Array.from(TaskbarApps.gather([], null)).reduce((all, a) => all.concat(a.toplevels.map(t => [a.appId, t])), [])) {
            const c = TaskbarApps.clientOf(w[1]);
            if (!c) continue; // Hyprland has not told yet
            const away = c.workspace.name === TaskbarApps.attic, id = c.workspace.id;
            out.push({ key: "w" + TaskbarApps.keyOf(w[1]), appId: w[0], window: w[1], client: c, away: away, place: id > 0 ? id : 0,
                name: away ? "Hidden" : c.workspace.name.replace(/^special:/, ""), group: away ? "~" : id > 0 ? String(id) : c.workspace.name, screen: TaskbarApps.screenOf(c) });
        }
        const rank = w => w.away ? 2e9 : w.place || 1e9;
        return out.sort((a, b) => rank(a) - rank(b) || (a.group < b.group ? -1 : a.group > b.group ? 1 : 0) || a.client.at[0] - b.client.at[0] || a.client.at[1] - b.client.at[1] || (a.key < b.key ? -1 : 1));
    }
    /// The workspace each screen shows, and the numbers of those shown now.
    function openOn(screenName) { return Hyprland.monitors.values.find(m => m.name === screenName)?.activeWorkspace?.id ?? 0 }
    readonly property var shown: Hyprland.monitors.values.map(m => m.activeWorkspace?.id ?? 0)
    /// The lowest number nothing is on.
    function fresh() { for (let i = 1; ; i++) if (!root.shown.includes(i) && !Hyprland.workspaces.values.some(w => w.id === i)) return i }
    function go(id) { Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`) }
    function named(appId) { return DesktopEntries.heuristicLookup(appId)?.name ?? DesktopEntries.heuristicLookup(appId + ".desktop")?.name ?? appId }
    function icon(appId) { return Quickshell.iconPath(AppSearch.guessIcon(appId), "application-x-executable") }

    // Hyprland tells of no window that is moved or made larger by hand, so whoever
    // draws them to scale asks for a look now and then. The whole shell hangs on
    // the list, so it is only read again when something stands elsewhere.
    property int watchers: 0
    function look() { stand.running = true }
    Timer { interval: 5000; repeat: true; running: root.watchers > 0; onTriggered: root.look() }
    function where(list) { return list.map(c => c.address + c.at + "/" + c.size).sort().join() }
    Process {
        id: stand
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { if (root.where(JSON.parse(text)) !== root.where(HyprlandData.windowList)) HyprlandData.updateWindowList() } catch (e) {} } }
    }
}
