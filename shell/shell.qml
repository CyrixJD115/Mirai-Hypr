//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.panels
import qs.island
import qs.widgets as W
import qs.addons
import qs.menu as M
import qs.panel as P
import qs.panel.parts as Parts // loaded by name, and only known when somebody imports them
import qs.panel.edit as PanelEdit
import qs.modules.ii.background.widgets.clock as OldClock
// From illogical-impulse (end-4, GPL-3), recoloured by services/MaterialThemeLoader
import qs.services as II
import qs.modules.common
import qs.modules.ii.cheatsheet
import qs.modules.ii.mediaControls
import qs.modules.ii.notificationPopup
import qs.modules.ii.onScreenKeyboard
import qs.modules.ii.overlay
import qs.modules.ii.overview
import qs.modules.ii.regionSelector
import qs.modules.ii.screenCorners
import qs.modules.ii.sessionScreen
import qs.modules.ii.sidebarLeft
import qs.modules.ii.sidebarRight

ShellRoot {
    id: root
    Component.onCompleted: { II.MaterialThemeLoader.reapplyTheme(); II.Cliphist.refresh(); Sounds.begin() }

    Variants { model: Quickshell.screens; Desktop {} }
    M.Host {}
    Layers {}
    Startup {}
    Launcher {}
    ThemePicker {}
    Osd {}
    Lock {}
    Running {}

    component Panel: LazyLoader { active: Config.ready }
    Variants { model: Config.ready ? P.Panels.hosts : []; P.Panel {} }
    Panel { active: P.Panels.editing; source: "panel/edit/Editor.qml" }
    Panel { active: P.Panels.walking !== ""; source: "panel/Walk.qml" }
    Panel { active: Config.ready && Config.options.sidebar.cornerOpen.enable; component: ScreenCorners {} }
    Panel { active: Config.ready && (Config.options.island.enable || GlobalStates.overviewOpen); component: Island {} }
    Panel { component: SidebarRight {} }
    Panel { component: SidebarLeft {} }
    Panel { component: Overview {} }
    Panel { component: MediaControls {} }
    Panel { component: NotificationPopup {} }
    Panel { component: Cheatsheet {} }
    Panel { component: SessionScreen {} }
    Panel { component: Overlay {} }
    Panel { component: RegionSelector {} }
    Panel { component: OnScreenKeyboard {} }

    IpcHandler {
        target: "bar"
        function toggle(): void { GlobalStates.barOpen = !GlobalStates.barOpen }
        function close(): void { GlobalStates.barOpen = false }
        function open(): void { GlobalStates.barOpen = true }
        function edit(): void { P.Panels.act("edit", "", Ui.focused) }
    }
    IpcHandler { // for Pawprint
        target: "seen"
        /// What can be seen of the panels and islands, on the desktop. Their windows are larger.
        function places(): string {
            const out = Object.values(P.Panels.views).map(v => { const p = v.places(); return { namespace: "furarchy-panel:" + v.pid, screen: v.screenName, name: P.Panels.panel(v.pid)?.name ?? "", x: p.x, y: p.y, width: p.shown ? p.width : 0, height: p.height } })
            for (const name of Object.keys(IslandState.pills)) if (IslandState.pills[name]?.place && Quickshell.screens.some(s => s.name === name)) out.push(Object.assign({ namespace: "furarchy-island", screen: name, name: "" }, IslandState.pills[name].place()))
            return JSON.stringify(out)
        }
    }
    GlobalShortcut { name: "barToggle"; description: "Toggle panels"; onPressed: GlobalStates.barOpen = !GlobalStates.barOpen }
    GlobalShortcut { name: "barOpen"; description: "Show panels"; onPressed: GlobalStates.barOpen = true }
    GlobalShortcut { name: "barClose"; description: "Hide panels"; onPressed: GlobalStates.barOpen = false }
    GlobalShortcut { appid: "furarchy"; name: "panelKeys"; description: "Go through the panels with the keys"; onPressed: P.Panels.walk("") }
    GlobalShortcut { appid: "furarchy"; name: "panelEdit"; description: "Edit panels"; onPressed: P.Panels.act("edit", "", Ui.focused) }

    GlobalShortcut { appid: "furarchy"; name: "launcher"; description: "App launcher"; onPressed: Ui.toggleLauncher("") }
    GlobalShortcut { appid: "furarchy"; name: "control"; description: "Right sidebar"; onPressed: Ui.toggleControl() }
    GlobalShortcut { appid: "furarchy"; name: "widgets"; description: "Arrange widgets"; onPressed: W.Widgets.editing = !W.Widgets.editing }
    GlobalShortcut { appid: "furarchy"; name: "themes"; description: "Theme picker"; onPressed: Ui.toggleThemes() }
    IpcHandler {
        target: "sounds"
        function preview(name: string): void { Sounds.play(name, true) }
    }
    IpcHandler {
        target: "live"
        function task(id: string, title: string, at: int): void { Live.task(id, title, at) }
        function done(id: string): void { Live.task(id, "", 0) }
        function game(on: bool): void { Motion.game = on }
        function sound(name: string): void { Sounds.play(name) }
    }
    Process { // reactions to what happens
        id: watcher
        running: true
        command: ["den", "watch"]
        onExited: again.start()
    }
    Timer { id: again; interval: 10000; onTriggered: watcher.running = true }
    IpcHandler { // the chat in the left sidebar
        target: "ai"
        function ask(words: string): void { if (Config.options.policies.ai !== 0) II.Ai.sendUserMessage(words) }
        function model(name: string): void { if (Config.options.policies.ai !== 0) II.Ai.setModel(name, false) }
        function stop(): void { if (Config.options.policies.ai !== 0) II.Ai.stop() }
        function last(): string {
            if (Config.options.policies.ai === 0) return "{}";
            const m = II.Ai.messageByID[II.Ai.messageIDs[II.Ai.messageIDs.length - 1]];
            return JSON.stringify({ "busy": II.Ai.busy, "count": II.Ai.messageIDs.length, "role": m?.role ?? "", "words": m?.rawContent ?? "" });
        }
    }
    IpcHandler {
        target: "ui"
        function launcher(): void { Ui.toggleLauncher("") }
        function control(): void { Ui.toggleControl() }
        function themes(): void { Ui.toggleThemes() }
        function close(): void { Ui.close() }
        function theme(name: string): void { Theme.use(name) }
        function nextTheme(): void { Theme.next() }
        function grid(on: bool): void { Settings.o.launcherGrid = on }
    }
}
