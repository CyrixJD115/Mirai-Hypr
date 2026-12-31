# Roadmap: modern to futuristic

An optional list, in no fixed order and without dates. Nothing here is started, and each
part stands on its own. See [How Mirai themes render](THEMING.md) for the rules every part
keeps, and [the hologram desktop](HOLOGRAM-PLAN.md#after-the-first-look-2026-12-25) for the
look agreed on 2026-12-25: thin, dark, dense and calm, like the FURYX site.

## Where Mirai stands (2026-12-31)

Mirai has two looks today. **Hologram on** is the futuristic half: cut corners of 14 px, the
fine grid, frames that unfold, JetBrains Mono for everything. **Hologram off** is the modern
half: round soft surfaces of 24 px, a plain line, a fade. The packs add scenic wallpaper art
and pastel accents, which lean modern. So the desktop is already both. It reads futuristic
first because the mono font is everywhere, and because the default pack's base of `#0D162C`
is a lifted navy where FURYX sits on near-black `#03060a` with an electric cyan `#19dcf2`.
The `furarchy-vortex` pack (`#00E0F0` on `#081020`) already has FURYX's colours.

| | Mirai, default pack | FURYX |
| --- | --- | --- |
| Base | `#0D162C`, lifted navy | `#03060a`, near-black glass |
| Accent | `#7BF4DB`, pastel mint | `#19dcf2`, electric cyan |
| Type | JetBrains Mono for everything | Space Grotesk to read, mono for HUD labels |
| Corners | cut (on) or 24 px round (off) | square, with L-shaped corner ticks |
| Art | scenic wallpapers | none |

The concepts match: HUD labels in wide-tracked caps, a restrained tight glow, scanlines, a
fine grid, scan and sweep reveals. The gaps are the base, the accent and above all the type.

## The scale

One setting places the desktop from **modern** to **futuristic**. Five names mark places on
it; every value in between is valid. That gives as many steps as wanted, with one code path
and no list of modes to test against every theme.

| Position | Name | Reads as |
| --- | --- | --- |
| 0 | Modern | round soft surfaces, sans to read, no grid, a fade |
| 25 | Modern, a little futuristic | a fine lit line, a sparse grid, small corners |
| 50 | Half and half | small cuts, a grid, a sweep, mono for data and labels |
| 75 | Futuristic, a little modern | cut corners, grid and glow, a scan, sans only for long text |
| 100 | Futuristic | today's Hologram on: cuts, grid, glow, unfold, mono everywhere |

What the position sets. Numbers follow it directly; the choices step at a position.

| Property | Modern end | Futuristic end | |
| --- | --- | --- | --- |
| Corner | round, radius 24 to 12 | cut, 0 to 14 px (`Holo.cut`) | number |
| Line | plain steel, 1 px | accent, brightness `holoLine` | number |
| Frame weight | | `holoFrame` heavy | steps at 75 |
| Fine grid `holoDots` | off | full | number: density |
| Glow `holoGlow` | 0 | 1 | number |
| Reveal `holoReveal` | fade | sweep, then unfold | steps at 25 and 50 |
| Opening `holoDuration` | 120 ms | 520 ms | number |
| Icon edge light | plain | lit | number |
| Type | sans body, mono HUD | mono everywhere | by role, see part 1 |

The scale is global, like Hologram and motion. A pack keeps to colours, a logo, wallpaper art
and an effect; it never chooses a position.

### Decisions to agree on

1. **How the position meets `desktop:hologram`.** Recommended: one stored value. `true` and
   `false` from an older install read as 100 and 0, so nobody's desktop changes on upgrade.
   Kitty, `den fetch` and the packs, which only need on or off, take it as on above 50.
2. **The sans font.** Recommended: Space Grotesk, as FURYX uses it: geometric, a little
   technical, and it holds up towards either end. It is installed beside the mono font, so
   the installer's package list grows by one, with a flag and a line in the checklist of its own.
3. **Soft surfaces in the shader.** Recommended: the shader draws every position, so `Reveal`
   and `travel` behave the same from 0 to 100. The QML `Rectangle` in `Holo.qml` stays only for
   drawing without a GPU, and follows the radius and the line.
4. **A name for the setting.** `desktop:holoStyle` is a working name. It belongs on Den → Hologram.

## Parts

### 1. Two fonts

The largest step towards modern. The roles exist already in Den → Themes → Letters
(`shell:appearance.fonts.main`, `title`, `numbers`, `reading`, `monospace`, `expressive`,
`iconNerd`), and the shell reads them in `shell/modules/common/Appearance.qml`. Every one
defaults to JetBrains Mono, so the desktop looks mono everywhere. Two things close the gap:
- The 20 places that still use the fixed `Theme.font` in `shell/` take their role instead, so
  Letters reaches everything.
- `reading` (Long texts), `main` (Everything) and `title` (Titles) default to the sans font;
  `monospace`, `numbers` and `iconNerd` stay mono. A font chosen in Letters always wins over
  the scale.
- The Rust programs take the same pair: `FONT` in `apps/crates/fur-ui/src/lib.rs` becomes a
  body font and a mono font.
- Check legibility at bar size, the terminal's Mirai mark and `NO_COLOR`.

### 2. The scale itself

- The setting in `shell/core/Settings.qml` and Den's catalogue
  (`apps/crates/den-core/src/settings/catalog.rs`), with a slider and the five names on
  Den → Hologram.
- `shell/parts/Holo.qml`, `shell/shaders/holo.frag`, `apps/crates/fur-ui/src/holo.rs` and
  Fyzen's `DenFrame` take the position instead of on or off. Rebuild the `.qsb` copies as
  [the rendering guide](THEMING.md#rebuild-qt-effects) says.
- `den set desktop:holoStyle 50`. For an agent it is a change, not a run.
- Tests: a picture at each name, with the glow at zero and with motion off.

### 3. The default pack's colours

Palette only; no renderer work.
- Base from `#0D162C` towards `#0A1020`. Try it on the scenic wallpapers (First Light, Tide)
  first: too dark and the panels become black slabs over a sunset.
- Keep the mint accent with a little more saturation, or move it towards cyan as
  `furarchy-vortex` has. The second colour is open: amber was the choice on 2026-12-25, and
  FURYX pairs cyan with pink.
- Copy new built-in colours to Fyzen (`assets/themes/<id>/`, `palettes.rs`), as
  [the creator guide](../themes/README.md#installed-packs) says.

### 4. Round corners of the soft look

24 px reads as a phone; 12 px reads as a modern desktop. Part 2 covers it through the corner
row. On its own it is a change to `Holo.radius` and to the soft look in `fur-ui`.

### 5. Corner ticks

A third corner shape beside round and cut: square corners with L-shaped brackets, as FURYX's
dossier has. Optional. Work in `holo.frag`, `fur-ui/src/holo.rs` and Fyzen's copies, then
rebuild the effects.

### 6. Which packs front the look

Signal, Tide and Afterglow are abstract vector art and sit closer to modern-futuristic; the
scenic packs lean atmospheric. Either way each built-in keeps its own emblem and ordered
gallery.

## Checks for every part

Build and test the workspace, then run the theme checks in fresh directories, as
[the rendering guide](THEMING.md#verify-a-change) lists: `tests/themes.sh`,
`tests/theme-style.sh` and `python3 -I tests/reveal.py`; for Den
`apps/den/tests/appearance.sh`, and `tests/kitty-holo.sh` once the terminal shader reads the
position. Look at every name with the glow at zero and with motion off. Try it in a private
profile on the nested compositor, never on the active desktop. Run `git diff --check`.
