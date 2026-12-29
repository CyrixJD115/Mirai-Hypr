//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.modules.ii.bar
import qs.panels
import qs.dock
import qs.island
import qs.widgets as W
import qs.addons
import qs.menu as M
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
import qs.modules.ii.verticalBar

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
    Panel { active: Config.ready && !Config.options.bar.vertical; component: Bar {} }
    Panel { active: Config.ready && Config.options.bar.vertical; component: VerticalBar {} }
    Panel { active: Config.ready && II.BarLayout.editing; component: BarEdit {} }
    Panel { active: Config.ready && Config.options.sidebar.cornerOpen.enable; component: ScreenCorners {} }
    Panel { active: Config.ready && Config.options.dock.enable; component: Dock {} }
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

    // Keep a single registration while switching between bar orientations.
    IpcHandler {
        target: "bar"
        function toggle(): void { GlobalStates.barOpen = !GlobalStates.barOpen }
        function close(): void { GlobalStates.barOpen = false }
        function open(): void { GlobalStates.barOpen = true }
        function edit(): void { GlobalStates.barOpen = true; II.BarLayout.editing = !II.BarLayout.editing }
        function menu(part: string): void { II.BarLayout.menu(Ui.focused, 400, 60, part) }
        function undo(): void { II.BarLayout.undo() }
        function own(on: bool): void { II.BarLayout.setOwn(Ui.focused, on) }
        function hidden(): bool { return II.BarLayout.hidesOn(Quickshell.screens.find(s => s.name === Ui.focused) ?? Quickshell.screens[0], Config.options.bar.thickness) }
        function parts(): string { return JSON.stringify(II.BarLayout.content?.shown() ?? []) }
    }
    GlobalShortcut { name: "barToggle"; description: "Toggle bar"; onPressed: GlobalStates.barOpen = !GlobalStates.barOpen }
    GlobalShortcut { name: "barOpen"; description: "Show bar"; onPressed: GlobalStates.barOpen = true }
    GlobalShortcut { name: "barClose"; description: "Hide bar"; onPressed: GlobalStates.barOpen = false }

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
