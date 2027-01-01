# How Mirai themes render

A person switching from Mirai to Ember should see warmer light, a flame
emblem and Ember's gallery. The same controls still occupy the same places.
The frame cuts, reveal, icon edges and selected state still work the same
way. This also holds for a palette pasted into Theme Studio.

![Global Themes with the shared holographic frame and individual emblems](theme-picker.png)

For instructions on making or sharing a theme, see the
[creator guide](../themes/README.md). This page covers the renderer.

## What a theme can change

| Source | Responsibility |
| --- | --- |
| Theme pack | Palette, logo, ordered wallpapers, cover, optional halo and ambient wallpaper effect |
| Den → Hologram | The place from modern to futuristic, for the whole look or for one part of it. On top of it fine, heavy or bracketed frames, glow, grid, line brightness, reveal direction, duration and motion |
| Den → Performance | Frame budget and how much detail to draw under load |
| Icon preferences | Monochrome choices of the app, workspace and tray parts, Fyzen file and folder styles, individual overrides and thumbnail preferences |

Den reads packs in [den-core](../apps/crates/den-core/src/packs.rs). The
shell consumes `den packs` through [Theme.qml](../shell/core/Theme.qml).
When a new theme is selected, the desktop updates its palette and artwork.
The pack's `effect` controls the wallpaper only. A theme with `"effect": "none"` still uses the shared frames and icons.

The active palette maps `accent` to the primary line colour, `blue` to
secondary light, `darker_background` to the deepest surface, `muted` to
separators and `foreground` to text. Use semantic warning and success
colours. Never assume the accent is cyan. Preview each gallery entry with
its own colours, even when a different theme is active.

## From modern to futuristic

One place from 0 (modern) to 100 (futuristic) says how everything looks:
`desktop:holoStyle`, for example `den set desktop:holoStyle 50`. Nine places have a
name, and every one between is as good. [style.json](../shell/core/style.json) is
the only table: numbers go in straight lines between its points, words and fonts
step. Tune the look there. The shell reads it in [Style.qml](../shell/core/Style.qml),
the programs in [style.rs](../apps/crates/den-core/src/style.rs), and
`tests/style.sh` checks that both say the same.

- Six parts can stand at a place of their own: corners, light, grid, surfaces,
  movement and letters (`desktop:styleShape`, `styleLight`, `styleGrid`,
  `styleGlass`, `styleMotion`, `styleType`; -1 follows the whole).
- A profile from before the scale has `hologram` only: on is 100, off is 0. Den
  keeps `hologram` in step, true from 50 on, for whoever knows only on and off.
- **Never ask whether the hologram is on.** Take the number (`Style.radius`,
  `Style.line`, `Style.shade`), or ask for the one thing you mean (`Style.cut > 0`,
  `Style.filled`). Something small is as round as `Style.round(px)`, or
  `Style.between(hard, soft)` when both ends have a value of their own.
- Fonts have uses, not names: `Appearance.font.family.main`, `title`, `reading`,
  `numbers`, `label`, `monospace`. A font chosen under Den → Themes → Letters wins
  over the scale. The old default written out in a profile counts as not chosen, so
  for the mono everywhere set `desktop:styleType 100`.
- In [Label](../shell/parts/Label.qml) give the size as `px` and the name of a
  group as `sign: true`, never in capitals: it has them only where they belong.

Space Grotesk comes with the shell in `shell/assets/fonts` (OFL, licence beside it).
The four files are cut from the variable font of google/fonts with
`fontTools.varLib.instancer`, because Qt finds only its lightest weight. They are
loaded when a place needs them: any font of our own turns off the coloured smoothing
of all letters in the shell, and at 100 nothing is to change.

## Frames and motion

- Wrap new Quickshell surfaces in [Holo](../shell/parts/Holo.qml). It draws every
  place on the scale with one shader. `cut` is its corner at the futuristic end,
  `radius` the one at the modern end, and `raised: false` keeps what lies in
  another panel from throwing a shadow. If
  a panel already uses `Backing`, tie [Reveal](../shell/parts/Reveal.qml)
  to that frame. Both the contents and the border follow `travel`.
  [ThemeTile](../shell/parts/ThemeTile.qml) draws the smaller frames on
  picker cards and selection highlights. A tile inherits its parent's reveal.
- Use the [Rust panel implementation](../apps/crates/fur-ui/src/holo.rs)
  for Den controls. [DenFrame](https://github.com/CyrixJD115/Fyzen-Explorer/blob/main/qml/components/DenFrame.qml)
  and [DenReveal](https://github.com/CyrixJD115/Fyzen-Explorer/blob/main/qml/components/DenReveal.qml)
  handle the equivalent surfaces in Fyzen.
- **Motion off** keeps the selected style and skips the transition. With **Glow**
  at zero, the outline and text must still be legible: without light a plain line
  in the theme's `muted` is left. Icons have no independent animation clock.
  Keep live readings and motion on the existing budget.

## Icons

Use [HoloIcon](../shell/parts/HoloIcon.qml) for image-based marks. The icon
shader uses the texture's alpha for edge light and a soft halo, preserves
colour cues, and reduces fine detail at small sizes. Keep the source art
clean, with a transparent background and space around the silhouette.
Check at bar size as well as in a large widget. A square PNG with a clear
outline gives the most predictable result.

```qml
HoloIcon {
    implicitSize: 32
    source: Theme.logo
    lit: hover.hovered ? 1 : 0
    HoverHandler { id: hover }
}
```

For a picker preview, set `source: Theme.logoFor(pack)`, `accent: pack.colors.accent` and `second: pack.colors.blue`. Without a custom logo,
Mirai's emblem is the fallback. App icons keep their identity. Feed
`Quickshell.iconPath(...)` to the same component and preserve the user's
monochrome choice. Keep symbolic button glyphs on `Glyph` or the existing
themed text renderer. Leave photos and notification attachments unfiltered.

In Den, small emblems use the shared panel frame. Den and Lupus Guard
light the larger orbit emblem in [scene.wgsl](../apps/crates/fur-ui/src/scene.wgsl).
Fyzen's [Icone](https://github.com/CyrixJD115/Fyzen-Explorer/blob/main/qml/views/Icone.qml) applies the
shared Qt shader to themed icons. Original-colour mode, explicit file icon
assignments and the icon chooser retain the source image.

## Fastfetch

`den fetch` shows the machine in the theme's look, `den fetch ember` in another
one's. More words go to fastfetch itself, and `-c FILE` uses a look of your own.
With **Den → Themes → Fastfetch** (`den set desktop:dressFetch true`) plain
`fastfetch` follows every theme too. Your own `config.jsonc` is kept beside it and
comes back when you switch that off.

[fetch.rs](../apps/crates/den-core/src/fetch.rs) draws the pack's `logo.png` with
letters each time, so personal themes need nothing extra. For each spot it takes the
letter whose ink lies most like the picture does there, tries where the grid fits
best, and leaves out what has the colour of the background and lines too thin for a
letter. Bold shapes with clear gaps come out best. `assets/glyphs.py` beside it
measures the letters again, should they ever need another font.

It fits the logo to the width of the terminal, and puts it on top in a narrow one.
Hologram off gives flat lines. A file or `NO_COLOR` gets plain text.

## The hologram in Kitty

**Den → Terminal** (`den set desktop:kittyHolo true`) puts the frame, the dots and the light around
what you type, in the theme's colours. It needs Kitty 0.49 or newer and `shader-slang`. The page has a
sample that shows each value while you drag it. Hologram, motion, their speed and the fine grid
of the whole desktop stand above the values there. Switched off, `kitty.conf` is as it was.

[kitty.rs](../apps/crates/den-core/src/kitty.rs) fills the values into `assets/kitty-holo.pipeline`
and writes that with `assets/kitty-holo.slang` to `~/.config/kitty/shaders`. `den-holo.conf` beside
`kitty.conf` names them together with the shaders you chose yourself, and one line at the end of
`kitty.conf` includes it. New text arrives in one of five ways (`desktop:kittyStyle`: `light`, `typewriter`, `bar`, `cipher`,
`glitch`), over one of four patterns (`desktop:kittyBack`: `dots`, `grid`, `hexagons`, `lines`).
`desktop:kittyErase` lets erased text break up, which also trails behind when you scroll, so it is
off at first. For another way, add it to `STYLES` in `kitty.rs`, to `written` in the shader and in the
sample, and to the choice in `catalog.rs`. Marked text is left alone: the shader knows its colour.

Three things to know before you change this:

- Kitty builds a shader for about three seconds, and all its windows wait. Den builds it before, in a
  folder of its own, and puts the result into Kitty's cache. What is left is about a third of a second.
- Kitty sees only by the name that a shader is another one, so the name has a sum of the content in it.
- The old files go a moment later, once Kitty has read the new ones.

The sample is `apps/mirai/qml/terminal.frag`. Change its light together with the shader's.
`tests/kitty-holo.sh build/kitty-holo` and `tests/kitty-holo.sh build/kitty-styles styles` try all of it on a real Kitty in a hidden session.

## Rebuild Qt effects

The shell loads Qt shader bundles directly. Fyzen packages a matching copy
so it can run independently. It is a repository of its own, so that copy needs a
commit there. From the root, after editing a shader, run

```sh
for effect in holo icon; do
    src="shell/shaders/$effect.frag"
    /usr/lib/qt6/bin/qsb --glsl "100 es,120,150,300 es" -o "$src.qsb" "$src"
    cp "$src" apps/fyzen-explorer/assets/shaders/
done
cp shell/core/style.json apps/fyzen-explorer/assets/ # its copy of the scale
apps/fyzen-explorer/packaging/make-shaders.sh # also for macOS and Windows
```

Fyzen has effects of its own beside those copies: `digital` writes files in and
breaks them up, `corredor` and `rack` draw the hall and the racks of its Racks
view. Edit them in its repository and build them with `packaging/make-shaders.sh`. Each follows
the scale too, and has a plain counterpart in QML for drawing without a GPU.

Use the `qsb` from your Qt 6 installation. Keep the uniform names and types
in both QML consumers aligned with the shader. The Rust scene uses WGSL
and rebuilds with Cargo.

## Verify a change

Use a fresh directory per run. The nested tests use Hyprland, KWin,
Quickshell, Bubblewrap, jq, grim and wtype. The style check also uses
ImageMagick. They write screenshots and logs into the specified directory.

```sh
cargo build --locked --release --manifest-path apps/Cargo.toml
cargo test --locked --manifest-path apps/Cargo.toml -p den-core -p fur-ui -p den
tests/themes.sh build/themes-check
tests/theme-style.sh build/style-check
```

- `tests/style.sh build/style` photographs the desktop at every named place, at half
  without glow, without motion and with corner brackets. Name places to see only
  those: `tests/style.sh build/half 45 50 55`.
- `themes.sh` covers keyboard navigation, the compact picker, per-theme
  wallpaper recall and portable pack imports and exports.
- `theme-style.sh` checks the shader copies, switches through the built-ins
  and a personal theme, and compares the same rendered logo with Hologram
  on and off. Inspect `imported.png`, `soft-picker.png` and `fine.png`.
- `tests/fetch.sh build/fetch-check` photographs `den fetch` for every theme.
- Run `python3 -I tests/reveal.py build/reveal-check` to verify the pixel
  bounds of all four transitions at 0, 50 and 100. This check uses NumPy and Pillow.
- For panels run `tests/panels.sh build/panels-check` and `tests/panels-edit.sh build/edit-check`;
  for widgets and self-made parts `tests/panels-own.sh build/own-check`;
  for apps, Start and meters `bash tests/dock.sh build/dock-check`.
  For Den transitions run `bash apps/den/tests/appearance.sh build/den-check`.
- For Fyzen run `bash apps/den/tests/fyzen.sh build/fyzen-check` after
  building the test pointer with `cargo build --locked --release --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse`.
  Run `bash apps/fyzen-explorer/tests/theme.sh apps/target/release/fyzen-explorer`
  for palette updates in a running instance.

Before shipping, look for clipped or missing emblems, unreadable icons,
stale colour after switching themes, shader errors and binding loops.
Check that the previous personal theme and picture remain selected after
installing the update.

**Editing a running shell.** Qt remembers the inline components (`component Name:`)
of a file by its path. Adding one to a file that is already loaded gives "Name is not
a type" on reload, although a fresh start works. Restart the shell, or put the change
in a file with a new name.
