# Mirai-Hypr contributor instructions

Mirai-Hypr targets **existing Arch Linux installations only**. Quickshell
runs from `shell/` on Hyprland. Den and the desktop apps share the Rust
workspace in `apps/`. Keep the `furarchy` config directory, shortcuts, widget
IDs and pack IDs for compatibility.

## Installer and upgrade rules

Read [the installation guide](docs/INSTALL.md) before changing setup.
`./install.sh` is the shared entry point. `get.sh` is what people pipe from
`curl`: it only fetches a clone and starts `install.sh`. `apps/install.sh` forwards to the
apps-only path for compatibility.

- Keep setup in place and per user. Check for Linux, exact `ID=arch`,
  `/etc/arch-release` and pacman. Reject derivatives, live media and root.
  Do not add disk preparation, ISO, bootloader or distribution fallback paths.
- Keep `--check` and `--dry-run` read-only. Package installation and Hyprland
  startup keep a flag and a line in the checklist of their own, and nothing
  happens before the plan is accepted. Keep pacman's confirmation and a full
  `-Syu` for missing packages. Never refresh the database for a partial upgrade.
- Use the locked workspace build and Cargo's actual executable paths.
  Stage and verify replacements, preserve unchanged files and back up before
  switching. Never overwrite later user edits during restore. Keep startup
  idempotent. Keep existing settings, personal packs and services intact.
- Run `tests/installer.py` on Arch as an ordinary user. It isolates HOME and
  substitutes fake Cargo, pacman and sudo. Also check a real install, repeat
  upgrade, launcher and restore under a disposable HOME. Never install
  packages, edit the active profile or restart the live shell for a test.
- Keep the terminal's Mirai mark and legible keyboard choices. Check motion
  off, Hologram off, `NO_COLOR`, short terminals and redirected output.

## Visual rules

**Mirai is the reference for every theme, including the icons.** Use the
same holographic frames, corner cuts, highlights, typography, icon treatment
and reveal timing across built-in, personal and AI-assisted themes. Read
[the rendering guide](docs/THEMING.md) before changing these surfaces.

- Packs supply colours, a logo, wallpaper art and an ambient wallpaper
  effect. Keep Hologram, motion, performance and accessibility controls
  global. A switch, import or edit must preserve the user's choices.
- In Quickshell use `Holo` or `Backing` with `Reveal`. Use `HoloIcon` for
  theme emblems and app icons. Bind active colours through `Theme`. Gallery
  previews use their own pack colours and `Theme.logoFor(pack)`. Keep
  glyphs legible at panel size and preserve native icon overrides.
- In Rust use `fur_ui::holo`. Fyzen uses `Tema`, `DenFrame`, `DenReveal`
  and `Icone`. Keep the Qt shaders in sync as described in the guide.
- Keep photos, wallpapers, covers and file previews faithful to the original
  art. Avoid permanent effects baked into icons, hard-coded theme checks and
  independent animation loops. Verify Hologram off and motion off separately.
- Give each built-in a distinct emblem and ordered gallery. Keep the fox
  specific to Furarchy. Use [the creator guide](themes/README.md) for pack
  layout, palette choices and the portable JSON format. Preserve the data-only
  import path and preview before applying clipboard content.

## Panels, agents and Rt

- The bar and the dock are panels. Read [the panel guide](docs/PANELS.md) first. A new part is an
  entry in `shell/panel/catalog.json` and `shell/panel/parts/<Kind>.qml`; its options come from the
  catalog, for the shell and for Den. Only Den writes `panels.json`. Run `tests/panels.sh`,
  every `tests/panels-*.sh` and `tests/dock.sh`.
- Agents reach the desktop through `den mcp`. Read [the agent guide](docs/AGENTS.md)
  before adding a tool: each one is weighed, and what can run a command is `Run`.
- `apps/rt` is a submodule with [its own repository](https://github.com/CyrixJD115/Rt)
  and lock file, outside the workspace. Change it there. Nothing of Mirai belongs in
  it. `apps/fyzen-explorer` is one too, with [its repository](https://github.com/CyrixJD115/Fyzen-Explorer): change it there,
  then follow [these steps](docs/DEVELOPING.md#take-a-newer-fyzen-explorer). The installer
  fetches it and builds it in the workspace. It does not depend on Rt. New windows are
  written with Rt or Qt Quick, not Iced.

## Working and checking

Use a private profile and the nested compositor for tests that change settings.
The active desktop can reload files from this checkout as soon as they change.
Avoid switching the user's theme, overwriting local artwork or restarting
their session to run a test. Keep captures, caches and builds under `build/`.

Build the affected apps with `cargo build --release --locked --manifest-path apps/Cargo.toml`.
For theme changes, run `tests/themes.sh build/themes-check` and
`tests/theme-style.sh build/style-check` with fresh output directories.
Inspect the images and logs. For other surfaces, use the
[focused checks](docs/THEMING.md#verify-a-change) that exercise them.
Check `git diff --check` and review the files to be shared. Keep private
profiles, tokens, absolute home paths and unrelated local history out of commits.
