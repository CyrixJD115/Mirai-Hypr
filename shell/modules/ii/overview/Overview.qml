import qs
import qs.island
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Search, clipboard history and the workspace overview share the island window.
Scope {
    IpcHandler {
        target: "search"
        function toggle(): void { IslandState.toggle(IslandState.desktop) }
        function workspacesToggle(): void { IslandState.toggle(IslandState.desktop) }
        function close(): void { IslandState.close() }
        function open(): void { IslandState.show(IslandState.desktop, true) }
        function toggleReleaseInterrupt(): void { GlobalStates.superReleaseMightTrigger = false }
        function clipboardToggle(): void { IslandState.toggle("clipboard") }
        function emojiToggle(): void { IslandState.toggle("emoji") }
    }
    GlobalShortcut {
        appid: "furarchy"
        name: "island"
        description: "Show, expand or close the island"
        onPressed: IslandState.cycle()
    }
    GlobalShortcut {
        appid: "furarchy"
        name: "emoji"
        description: "Emoji picker"
        onPressed: IslandState.toggle("emoji")
    }
    // Older Den profiles bind Super + period to this identifier.
    GlobalShortcut {
        name: "overviewEmojiToggle"
        description: "Show, expand or close the island"
        onPressed: IslandState.cycle()
    }
    GlobalShortcut {
        name: "overviewClipboardToggle"
        description: "Clipboard history"
        onPressed: IslandState.toggle("clipboard")
    }
    GlobalShortcut {
        name: "searchToggle"
        description: "Toggle island search"
        onPressed: IslandState.toggle(IslandState.desktop)
    }
    GlobalShortcut {
        name: "overviewWorkspacesToggle"
        description: "Workspace overview"
        onPressed: IslandState.toggle(IslandState.desktop)
    }
    GlobalShortcut {
        name: "overviewWorkspacesClose"
        description: "Close overview"
        onPressed: IslandState.close()
    }
    GlobalShortcut {
        name: "searchToggleRelease"
        description: "Toggle search on release"
        onPressed: GlobalStates.superReleaseMightTrigger = true
        onReleased: {
            if (GlobalStates.superReleaseMightTrigger) IslandState.toggle(IslandState.desktop)
            GlobalStates.superReleaseMightTrigger = true
        }
    }
    GlobalShortcut {
        name: "searchToggleReleaseInterrupt"
        description: "Cancel search on release"
        onPressed: GlobalStates.superReleaseMightTrigger = false
    }
}
