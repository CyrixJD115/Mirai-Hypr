---
name: mirai
description: The user's Mirai desktop (Mirai-Hypr, formerly Furarchy) on Hyprland and Arch - Den, the Quickshell shell, bar, dock, island, widgets, themes, wallpapers, shortcuts, sidebar chat, Fyzen Explorer, Skulk, Pawprint, Lupus Guard and Rt. Use to look at or change this desktop, or to work on its code. Not Omarchy, and not ~/.config/quickshell/furarchy.
---

# Mirai

A desktop of its own for Hyprland on Arch Linux. Quickshell (QML) draws it, Den
(Rust) controls it. It looks a little like Omarchy and shares nothing with it: there
is no `furarchy-*` command and no `shell.json`.
The name `furarchy` lives on only in paths and shortcuts.

## Change something

Prefer the MCP server **den** (`den mcp`) when its tools are there. Every change is
shown at once, asks where it should, and can be undone. If you do not have them and the
user wants you to: `den agent connect NAME` with your name from `den agent list`; you have
them from your next start. Until then, or without them, in a terminal:

    den search WORDS        # which setting it is, with its id
    den get ID --json       # its value and what it accepts
    den set ID VALUE
    den history | den undo  # what changed, and back
    den theme NAME          # and: den theme list
    den set desktop:holoStyle half    # from modern (0) to futuristic (100), a number or a name; desktop:style… moves one part by itself
    den fetch [THEME]       # fastfetch in its look; for plain fastfetch: den set desktop:dressFetch true
    den agent run "TASK"    # give a task to Claude Code, Codex, ZCode, opencode or a local model
    den agent plan "mon-fri 9:00" "TASK"    # the same at a time; also plans, now ID, forget ID
    den about               # what Mirai is, where it comes from and who makes it
    den help                # everything else

Pictures, films and the words on the screen, without opening a window. Ask the user first:

    pawprint window --no-window             # also: screen, all, panel Dock, area "X,Y WxH"; prints the file
    pawprint words screen --no-window       # the words; codes reads QR codes
    pawprint record screen --no-window      # then: record stop --no-window, record state

Do not edit these files by hand while the desktop runs, Den writes them too:
`~/.config/furarchy/hypr-shell.json`, `~/.config/furarchy/shell/config.json`,
`~/.config/hypr/den.lua`. The user's own Hyprland settings are in
`~/.config/hypr/hyprland.lua`; it is Lua, not hyprlang.

- Bars and docks are panels, as many as you like, on any edge. Each panel and each part
  has options of its own: `den panel list` shows them with their ids, `den panel kinds`
  what there is. `den panel set bar thick 40`, `den panel part bar clock 2`,
  `den panel move clock dock`, `den panel remove ID`, `den panel undo`.
  `den panel edit` lets the user arrange them with the mouse. `den panel profile` goes between
  whole arrangements, `den panel signal NAME` switches what rules listen to, `den panel own`
  lists parts the user built.
- Personal widgets, add-ons and themes go to `~/.config/furarchy/{widgets,addons,themes}`,
  never into the shell's own folder.
- `FURARCHY_SHELL` or `den mcp`'s `read_shell_log` tells which shell runs and what is wrong.

## Work on its code

The source has `AGENTS.md`: read it first, and `docs/`. The live desktop may run
straight from the user's checkout and reloads every saved file, so work in a git
worktree and test with `tests/shell.sh OUT`, which starts an invisible desktop.
Never restart the live shell, switch the user's theme or install packages for a test.
Apps with new windows use Rt (`apps/rt`, github.com/CyrixJD115/Rt) or Qt Quick.
Fyzen Explorer is an app of its own.
