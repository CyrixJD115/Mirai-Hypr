# Mirai-Hypr contributor instructions

This is the Hyprland desktop. Quickshell runs from `shell/`. Den and the
desktop apps share the Rust workspace in `apps/`. The public project name
is Mirai-Hypr. The `furarchy` config directory, shortcuts, widget IDs and
pack IDs remain in use for compatibility.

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
