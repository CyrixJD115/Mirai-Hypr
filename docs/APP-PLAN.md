# Mirai desktop app: feature plan

The supported desktop targets an existing Arch Linux installation only.
Follow the [installation guide](INSTALL.md) for setup, updates and recovery.

All Rust, with Iced (final choice, 2026-12-25: a Tauri and Svelte version worked but used
several times the memory). It must look good and move. The app is called **Den**. Picked by the owner on 2026-12-25 from a tour of Ryoku; everything
offered was chosen. Ryoku (GPL-3) is a reference for ideas only.

**2026-12-28**: the owner plans **Rt**, a Rust crate of their own that makes QML the main
interface of the apps, in place of Iced. It lives in https://github.com/CyrixJD115/Rt and is a
submodule in `apps/rt`. Keep logic in crates without a window and add no new Iced screens. Fyzen
Explorer stays an app of its own, and since 2026-12-29 a submodule too, in `apps/fyzen-explorer`.

## Shape

- `core`: a library with no UI. Reads and writes every setting, applies it,
  and can undo it. All rules and tests live here.
- `cli`: the same actions from a terminal, for scripts and shortcuts.
- The window: Iced, with the shared `fur-ui`. Kept thin, so it can change without the rest.

The app edits the files the shell already watches, so changes show at once:
`hypr-shell.json`, `shell/config.json`, theme packs, and one generated Hyprland
file that `hyprland.lua` loads. It never rewrites hand-written config.

## What the owner wants (interview, 2026-12-25)

- **Feel**: every change shows on the real desktop at once, no Apply button (except where admin
  rights are needed). Undo and redo for everything. Ctrl+K searches every setting, also from the
  launcher. Few settings first, the deep ones under "More".
- **Themes** also carry: the desktop's shape (bar, dock, corners, gaps, borders, fonts, icons,
  cursor), login, lock and boot splash, more apps (GTK, Qt, Vesktop, VS Code, browser, Starship,
  the deck), and can be made from any wallpaper.
- **Widgets**: edit mode on the desktop itself, per monitor; many new ones (music and visualizer,
  stats, calendar, notes, photo, day progress, shortcuts, server status, countdown); style each
  (size, opacity, glass, font, colour, several faces); a builder without code.
- **Animations**: one-click styles; every animation on its own with a curve editor; window effects
  (vortex, burn, glitch, particles, fold, wobbly); focus flash, cursor trail, motion blur, dimming.
- **Login and boot**: edit SDDM and lock with preview; several login designs with a safe way back;
  GRUB and Plymouth; idle locking, YubiKey, automatic login, default session.
- **Dock**: several designs (floating, panel, minimal, side, orbit), window previews, badges, media,
  trash, folders. On or off, everything adjustable.
- **Island**: media with visualizer, notifications and alerts, live activities (timers, recording,
  downloads, updates, terminal builds, agents), clock and workspaces. Each part and the whole thing
  can be switched on and off; it may replace the middle of the bar or not.
- **Plugins**: Hyprland plugins (install, tune, rebuild), shell add-ons (network and Tailscale from
  the old setup), a store, and templates with live reload for writing them.
- **Agents**: one service shared by Den, the `den` command and an MCP server, so agents see windows,
  settings and widgets as real things: see and control the desktop, change anything Den can, build
  themes, widgets and add-ons, react to events. Permissions the owner sets: overall (full trust,
  safe things freely, ask always), per agent, and per kind of act (read, change, delete, run).
  They know a shell-capable agent can go around it: it is guidance and a log, not a sandbox, and
  Den must say so.
- **Also early**: wallpaper sources (Wallhaven, Unsplash, MotionBGS, MoeWalls, e621, live, per
  monitor, rotation), shortcuts and app rules, saved looks and backups, displays, sound, network,
  power.

## Stages (each finished before the next)

Status on 2026-12-25: all nine are built, tested in the sandbox and installed.
In 9: Pawprint (screenshots) is an app of its own; games, dictation (voxtype), lights (OpenRGB),
phone (KDE Connect) and key sounds (a Hyprland plugin) are pages in Den. The game bar is end-4's
overlay (Super+G). Not tried yet: a real phone, real lights, a dictation model, a real game.
Open in 7: getting plugins from the net (`den plugin get`, `den get`) has only unit tests, no real
download yet; agents have tools for add-ons but not for the store. Left out on purpose: Unsplash (needs a
key), MoeWalls (its robots.txt forbids downloads).

1. **Den's settings pages**: settings core with undo, redo and search; windows, animations with
   curve editor, vortex, shortcuts, app rules, bar, launcher, widgets, input, every other option.
2. **Dock and island**, with their pages.
3. **Widgets**: edit mode, new widgets, styles, builder.
4. **Agents**: service, MCP server, permissions, events. Built on the settings core of stage 1.
5. **Wallpapers and themes**: sources, live, themes from pictures, desktop shape, more apps, saved looks.
6. **Login, lock and boot.**
7. **Plugins**: manager, more window effects, add-ons, templates, store.
8. **System**: displays, sound, network, power, updates, backups.
9. **Separate apps**: screenshot studio and downloads, game bar, voice typing, key sounds, RGB, phone link.

## The owner's existing projects

- **VSDRust** (`../VSDRust`): done. Hyprland backend beside the KDE one, and keys for
  workspaces, windows, panels and themes. Next: saved looks, once Den has them.
- **Lupus Guard**: done. Core copied unchanged from the retired project into
  `apps/crates/lupus-core`, new window in `apps/lupus-guard`. Not yet: tray, QR codes,
  locking together with the screen.
