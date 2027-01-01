# Working on Mirai

Read [AGENTS.md](../AGENTS.md) first: it has the rules for everyone who changes something here.
[Panels](PANELS.md), [widgets](WIDGETS.md) and [theme rendering](THEMING.md) have guides of their own.

## Pieces
- `plugins/vortex/` draws configurable window opening and closing effects.
- `shell/`: panels, island, widgets, launcher, sidebars and lock screen (Quickshell).
- `plugins/keysounds/`: a sound for every key, silent on the lock screen.
- `apps/` includes Den, Lupus Guard, Pawprint, Fyzen Explorer and Skulk.

## Rules
- Plugin first; fork Hyprland only when a plugin can't do it.
- The desktop runs on the Intel GPU. Effects draw only the pixels they change,
  time themselves, and simplify when over budget.
- Test in the sandbox before the live session.

## Apps

`apps/` holds the desktop's Rust programs. Fyzen Explorer and Skulk use Qt 6
and QML, Mirai Den and Pawprint use Rt. Den's old window and Lupus Guard use Iced. Run `./install.sh --apps-only`
for the suite. The older `apps/install.sh` command remains available for
scripts. See the [app plan](APP-PLAN.md) and [what is planned](ROADMAP.md).

- `crates/den-core`: settings, theme packs and machine readings, no window code.
- `crates/fur-ui`: the shared look: colours, motion, widgets, and the backdrop (`scene.wgsl`,
  one shader pass). It follows the desktop's theme and stands still when the window is not in use.
- `den/`: the control app (Super+,) and the `den` command. The shell needs it: it lists and applies themes.
- `crates/paw-core`: takes pictures and films of the screen and reads words, without a window. `paint.rs` has all drawing.
- `pawprint/`: its windows. See [the guide](PAWPRINT.md).
- [Fyzen Explorer](https://github.com/CyrixJD115/Fyzen-Explorer) browses files in stacks, lists, grids or server racks. It has
  a repository of its own and is a submodule in `apps/fyzen-explorer`: change it there, then
  see [below](#take-a-newer-fyzen-explorer).
  Run `apps/fyzen-explorer/install.sh` to install it separately, then `fyzen-explorer .`
  to open the current folder. Add `--hyprland-default` to the installer to make it
  the folder handler in Hyprland only. Add `--hyprland-portal` for native file
  and folder dialogs in portal-aware apps. On new Den profiles, each **Super+E**
  opens Home in a separate Fyzen window. If Fyzen is unavailable, the shortcut
  opens Home in the desktop’s default file manager. For existing profiles, use
  **Shortcuts → New → Run** in Den and assign **Super+E** to
  `fyzen-explorer --no-dbus "$HOME"`. Other apps keep their usual folder handler.
  Use **F3** for split view, **F4** for the built-in
  terminal and **Ctrl+K** to find commands. **Settings → Icons & scrolling**
  controls installed icon themes and wheel speed. **Space** previews archives
  with libarchive's `bsdtar`. Open **Extras → Fyzen Explorer**
  in Den to manage its defaults or **Ctrl+,** in Fyzen to customize it locally.
  Building Fyzen requires Qt 6.7+ and libvterm 0.3+.
- `crates/lupus-core`, `lupus-guard/`: 2FA codes (Super+Shift+A). Never change the vault format without a migration.

- [Skulk](SKULK.md) shows your connections, tailnet and the live internet on
  a globe that zooms from space down to the streets. It has a window, two
  widgets (**Skulk** and the simple **Skulk Mini**) and one engine, `skulkd`.

### Where Den keeps things

- `~/.config/furarchy/`: `hyprland.json` (options, animations, shortcuts, rules, plugins, screens),
  `hypr-shell.json` (theme, wallpaper, add-ons, idle), `panels.json` (panels), `shell/config.json` (island, sidebars…),
  `widgets.json`, `agents.json`, `reactions.json`, `looks/`, and the user's own `widgets/`,
  `addons/`, `hypr-plugins/` and `themes/`.
- Den generates `~/.config/hypr/den.lua`. The starter profile loads it automatically.
  For your own profile, see [Hyprland integration](INSTALL.md#start-and-personalize).
- `~/.local/share/furarchy/hypr-plugins/`: built plugins. `NAME.for` is the Hyprland each was built
  for, `NAME.options` its settings (read from its source), `NAME.trying` marks a load that has not
  yet survived 20 seconds: a new Hyprland that finds another's mark leaves the plugin out.
- `~/Backups/den/`: backups. `/var/backups/den/`: system files before Den changed them.

One change is one step in the history, also from the command line and from agents. System files
(login, splash, boot menu) are written by `den apply-as-root` through pkexec; `greet.rs` checks
everything it is given. With `DEN_ROOT` a window reads them from another folder, for tests; what runs as root ignores that.

## Extending it

- A setting: one line in `den-core/src/settings/catalog.rs`, and its default if it has none.
- **Den → Widgets** manages the desktop (Super+Shift+W) and Game Bar (Super+G).
  Start a plugin with `den widget new "My meter"` or adapt an existing one with
  `den widget fork score "Match tracker"`. Run `den widget check` to validate
  your catalog. The [widget guide](WIDGETS.md) covers controls, actions and hot reload.
- Create shell add-ons under `shell/addons/NAME/` or with `den addon new`.
  Hyprland plugins live under `plugins/NAME/`. Use `den plugin new`, then `den plugin dev`.
- Claude Code, Codex, ZCode and local models can work on the desktop through Den.
  Start with `den agent list`. The [agent guide](AGENTS.md) covers tasks,
  the sidebar chat and permissions, which steer agents but are not a sandbox.

## Shell (Quickshell)

`shell/` is the desktop: panels, wallpaper, launcher, sidebars, widgets, lock screen.

- **Ours:** `core/` (theme, settings, readings), `parts/`, `panels/`, `shaders/`.
- **From end-4's illogical-impulse** (GPL-3, commit cbd6bd0): `modules/`, `services/`,
  `scripts/`, `translations/`, `defaults/`, `GlobalStates.qml`, and most of
  `assets/`. `modules/common/widgets/shapes/` is end-4's rounded-polygon-qmljs (Apache-2.0).
  Because of this, `shell/` as a whole is GPL-3 (`shell/LICENSE`).
- `panels/Lock.qml` shows the SDDM theme's own lock scene (loaded from its folder, not copied).
  `qs -p shell ipc call lock preview` opens it in a window with the real password check.
- `services/MaterialThemeLoader.qml` maps our palette onto those widgets. Removed from the
  original: wallpaper-based recolouring, the first-run setup and the conflict killer.

Theme packs: `themes/` here and `~/.config/furarchy/themes/`; format in `apps/crates/den-core/src/packs.rs`.
Run `tests/themes.sh build/t-themes` after a release build to exercise keyboard
navigation, saved wallpapers and the compact picker in a fresh, nested session.
The check uses wtype and jq in addition to the shell test dependencies.

Rebuild the wallpaper shader after editing it:
`/usr/lib/qt6/bin/qsb --glsl "100 es,120,150,300 es" -o shell/shaders/ambient.frag.qsb shell/shaders/ambient.frag`

Settings: `~/.config/furarchy/hypr-shell.json` (launcher, wallpaper, theme) and
`~/.config/furarchy/shell/config.json` (weather, sidebars and widgets; also the gear in the right sidebar).

Test in an invisible Hyprland, with screenshots. The two halves can run at the same time:
`tests/shell.sh build/t-main` and `PART=extra tests/shell.sh build/t-extra`.

## Vortex plugin
    cmake -S plugins/vortex -B plugins/vortex/build -G Ninja && ninja -C plugins/vortex/build
    tests/nested.sh <output dir>            # invisible Hyprland with FPS checks
    TEST_BLUR=1 tests/nested.sh <output dir> # repeat with blur enabled
    DUMP=1 tests/nested.sh <output dir>     # also saves every frame
    python3 tests/sheet.py <output dir>     # contact sheet of the frames

Rebuild it after every Hyprland update; a mismatched build refuses to load.

    hyprctl plugin load   $PWD/plugins/vortex/build/furarchy-vortex.so
    hyprctl plugin unload $PWD/plugins/vortex/build/furarchy-vortex.so
    hyprctl vortex          # GPU timings ("vortex reset" clears them)

In **Den → Animations**, the cards render the Vortex shader on miniature windows.
Click an image to use its effect both ways, or select **Opens** and **Closes**
independently. The large preview plays that pair with the chosen timing, twist,
glow and accent. Use **Pause** to inspect a frame or **Replay** to start over.
Both Dens take the shader from `vortex_gl.cpp` when they are built, through
[film.rs](../apps/crates/den-core/src/film.rs), which also has the timing of `main.cpp`. Its tests
fail when the plugin moves in another way than the films.
**Preview** opens a real window for three seconds so you can check the result
in the compositor. Disabling motion leaves static samples in Den.
Closing a window mid-animation reverses the effect from its last drawn frame.

The `plugin.vortex` settings in `hl.config` include `enabled`, `open_style`,
`close_style`, `open_ms`, `close_ms`, `twist`, `glow`, `accent`, `fps` and `budget_us`.
Both styles default to 7. The GPU budget controls when to simplify the draw.

| ID | Effect | ID | Effect |
| --- | --- | --- | --- |
| 0 | Vortex | 7 | Hologram |
| 1 | Burn | 8 | Particles |
| 2 | Dust | 9 | Decode |
| 3 | Glitch | 10 | Iris |
| 4 | Old TV | 11 | Fold |
| 5 | Tiles | 12 | Circuit |
| 6 | Surprise (random) | 13 | Veil |

`references/` holds read-only clones to learn from (not
tracked): `git clone --depth 1 -b v0.57.2 https://github.com/hyprwm/Hyprland`.

## Tests

`cargo test` in `apps/`. `cargo test -- --ignored` also looks at this computer's devices.
`PART=run RUN="source script" tests/shell.sh OUT` runs a script in an invisible desktop with
copies of all settings; `shot NAME`
takes a picture. `python3 -I tests/mcp.py DEN OUT` uses the agent tools; run it in there. Things that rename
whole folders (restoring a backup, the trash) fail there, because those are mounts.

Use a fresh output directory for each test. Build Den with
`cargo build --locked --release --manifest-path apps/Cargo.toml -p den` first.

    python3 -I tests/agents.py DEN               # agent runner with stand-ins, no accounts
    python3 -I tests/chat.py build/t-chat        # sidebar chat, tools and agents (jq, wtype)
    tests/agents-page.sh build/t-agents          # the Agents page and a planned task, stand-ins
    python3 -I tests/reveal.py build/t-reveal    # pixel bounds, Pillow and NumPy
    tests/island.sh build/t-island              # search, media and sidebar, wtype and qalc
    tests/image-search.sh                       # stub browser, no uploads
    python3 -I tests/music-recognition.py       # stub recognizers, no audio capture
    tests/widgets.sh build/t-widgets             # all stock widgets, panels and bar, jq
    apps/den/tests/widgets.sh                    # CLI, plugin checks, concurrency and undo
    tests/panels.sh build/t-panels               # panels: hiding, shapes, room, den panel and undo
    tests/panels-edit.sh build/t-panels-edit     # edits panels with the mouse and the keys
    tests/panels-drawers.sh build/t-drawers      # panels in panels
    tests/panels-rules.sh build/t-rules          # rules, signals and profiles
    tests/panels-keys.sh build/t-keys            # through the panels with the keys
    tests/panels-views.sh build/t-views          # window pictures, map, racks and timeline
    tests/panels-drop.sh build/t-drop            # files and apps dropped on them, GTK 4 for Python
    tests/panels-own.sh build/t-panels-own       # widgets in panels, and parts one builds
    tests/dock.sh build/t-dock                   # apps, Start and meters in panels, wtype
    tests/widget-engine.sh build/t-widget-engine # desktop and Game Bar interactions, jq and wtype
    tests/sounds.sh build/t-sounds               # private PipeWire monitor and WAV checks
    python3 -I tests/codex.py build/t-codex      # mock helper, navigation and drafts (wl-paste)
    python3 -I tests/claude.py                   # offline Claude catalog, settings and usage
    python3 -I tests/claude.py build/t-claude     # also test the dashboard with isolated CLI stubs
    python3 -I tests/zcode.py build/t-zcode       # GLM settings and simulated quota and card readings
    python3 -I tests/zcode-api.py                 # offline quota API, keyring and source selection
    node tests/zcode-desktop.mjs                 # renderer handoff with local service fixtures
    bash apps/den/tests/appearance.sh build/t-den
    tests/tuner.sh build/t-tuner             # real Den, QML, Vortex and curve editor
    c++ -std=c++20 tests/vortex.cpp plugins/vortex/vortex_gl.cpp -lEGL -lGLESv2 -o build/test-vortex
    build/test-vortex

The shell tests disable the regular helper connection by default. To inspect
synthetic readings without enabling actions, set
`FURARCHY_CODEX_PREVIEW=$PWD/tests/codex-preview.json` for a shell test. The fixture
comes from the Codex Usage preview.

## Take a newer Fyzen Explorer

The workspace needs the submodule: `git submodule update --init apps/fyzen-explorer`.
The installer does that by itself, but leaves one alone that is on a branch. To move to a
newer version, take it and let Cargo note what it needs:

```sh
git -C apps/fyzen-explorer fetch --tags
git -C apps/fyzen-explorer checkout --detach origin/main
cargo update --manifest-path apps/Cargo.toml --package fyzen-explorer
cargo build --release --locked --manifest-path apps/Cargo.toml
git add apps/fyzen-explorer apps/Cargo.lock
```
