<p align="center"><img src="shell/assets/mirai-mark.svg" width="104" alt="Mirai sunrise over twin peaks"></p>

# Mirai-Hypr

Mirai (未来, “future”) is a Hyprland desktop for **existing Arch Linux
installations only**. Quickshell draws the panels, dock and wallpaper.
Den controls the desktop and the palettes used by Fyzen Explorer, Lupus
Guard, Pawprint and Skulk.

| Mirai · First Light | Furarchy · Orbit |
| :--- | :--- |
| [![Coastal railway beneath a coral sunrise](themes/mirai/backgrounds/01-first-light.webp)](themes/mirai/) | [![Furarchy fox on a cyan orbital grid](themes/furarchy-vortex/backgrounds/01-orbit.webp)](themes/furarchy-vortex/) |

## Install in place on Arch Linux

Boot into your installed Arch system and run this line as your regular user:

```sh
curl -fsSL https://raw.githubusercontent.com/CyrixJD115/Mirai-Hypr/main/get.sh | bash
```

It fetches Mirai into `~/.local/share/mirai-hypr/source` and opens the installer.
The same line updates Mirai later. You can read [the script](get.sh) first, or
clone this repository and run `./install.sh` yourself. Arch derivatives and live
media are unsupported. Disks, boot settings and personal themes are left alone.

![Mirai's terminal installer on Arch Linux](docs/installer.png)

**Everything** installs the packages, the shell, themes, plugin sources, all five
apps and the startup. A checklist lets you leave parts out, and a plan is shown
before anything changes. **Upgrade** refreshes an existing Mirai desktop. **Apps
only** leaves the shell in place. **Check** inspects prerequisites and **Restore**
goes back to your last backup.

Installing packages runs a **full Arch system upgrade** with `pacman -Syu
--needed`, and pacman asks once more. With the startup included, log in to Hyprland
again. Without it, run `"$HOME/.local/bin/mirai-hypr"` once in Hyprland. If you
already launch Quickshell from a checkout, follow the [migration steps](docs/INSTALL.md#start-and-personalize)
before starting another instance.

For future updates, run the line above again. From a clone of your own:

```sh
git pull --ff-only
./install.sh --upgrade --dry-run
./install.sh --upgrade
```

See the [install and recovery guide](docs/INSTALL.md) for dependencies,
shortcuts, command flags, backups and the paths Mirai manages. To use the
commands below in a terminal, add `~/.local/bin` to your PATH.

## Pick a theme

Open **Den → Themes** or run `den open themes`. Choose a theme, then a picture
from its collection. In the shell picker, use the arrow keys to move, **Tab** to
switch sections, **Enter** to apply and **Esc** to close.

![Mirai's theme picker with all eight built-in palettes and the three Mirai wallpapers](docs/theme-picker.png)

Every pack uses Mirai's holographic frames, icon lighting and reveal style.
Changing themes preserves the settings in **Den → Hologram**. Select a
wallpaper effect independently, or turn it off for a still background.

| Theme | Included wallpapers |
| --- | --- |
| **Mirai** | First Light, Signal, Tide |
| **Furarchy** | Orbit, Current, Quiet |
| **Aurora** | Polar Light, Crest, Horizon |
| **Ember** | Caldera, Crest, Horizon |
| **Midnight** | Observatory, Crest, Horizon |
| **Navy** | Beacon, Crest, Horizon |
| **Synth** | Night Drive, Crest, Horizon |
| **Twilight** | Wisteria, Afterglow, Crest |

```sh
den theme list
den theme mirai
den theme furarchy
den theme next
den wall own
```

New profiles start with Mirai. Existing profiles keep their current theme.
Switching back to a theme restores the last picture chosen from its collection.
Choose **All wallpapers** for personal files and per-monitor backgrounds.

## Make your own

Open **Theme Studio** in the picker. Choose **New theme** or **Edit a copy**,
preview your palette, add a logo and wallpapers, then select **Save and apply**.
You can also sample the colours of a cover image.

To work with your own AI, use **Copy AI prompt**, add your idea in your model
of choice and bring its reply back with **Paste JSON**. Review the result
before applying it. The [creator guide](themes/README.md) covers file imports,
sharing and the [Jade Rain example](themes/example.mirai.json).

The original Furarchy desktop used KDE Plasma. Its cyan Vortex theme is now
**Furarchy**. Existing settings, desktop IDs, shortcuts, the `furarchy-vortex`
pack ID and `den theme vortex` remain supported. User overrides still live in
`~/.config/furarchy/themes/<pack-id>/`. A local picture with the same filename
overrides the shipped copy. The [theme guide](themes/README.md) describes the format.

## Contributing

Read [AGENTS.md](AGENTS.md) for project conventions and the
[theme rendering guide](docs/THEMING.md) for the visual rules and tests.

## Pieces
- `plugins/vortex/` draws configurable window opening and closing effects.
- `shell/`: bar, dock, island, widgets, launcher, sidebars and lock screen (Quickshell).
- `plugins/keysounds/`: a sound for every key, silent on the lock screen.
- `apps/` includes Den, Lupus Guard, Pawprint, Fyzen Explorer and Skulk.

## Rules
- Plugin first; fork Hyprland only when a plugin can't do it.
- The desktop runs on the Intel GPU. Effects draw only the pixels they change,
  time themselves, and simplify when over budget.
- Test in the sandbox before the live session.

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

## Apps

`apps/` holds the desktop's Rust programs. Fyzen Explorer and Skulk use Qt 6
and QML. Den, Lupus Guard and Pawprint use Iced. Run `./install.sh --apps-only`
for the suite. The older `apps/install.sh` command remains available for
scripts. See the [app plan](docs/APP-PLAN.md) and [what is planned](docs/ROADMAP.md).

- `crates/den-core`: settings, theme packs and machine readings, no window code.
- `crates/fur-ui`: the shared look: colours, motion, widgets, and the backdrop (`scene.wgsl`,
  one shader pass). It follows the desktop's theme and stands still when the window is not in use.
- `den/`: the control app (Super+,) and the `den` command. The shell needs it: it lists and applies themes.
- `pawprint/`: takes a picture of the screen, marks it up and frames it. `paint.rs` has all drawing.
- [Fyzen Explorer](apps/fyzen-explorer/README.md) browses files in stacks, lists, grids or server racks.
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

- [Skulk](docs/SKULK.md) shows your connections, tailnet and the live internet on
  a globe that zooms from space down to the streets. It has a window, two
  widgets (**Skulk** and the simple **Skulk Mini**) and one engine, `skulkd`.

### Where Den keeps things

- `~/.config/furarchy/`: `hyprland.json` (options, animations, shortcuts, rules, plugins, screens),
  `hypr-shell.json` (theme, wallpaper, add-ons, idle), `shell/config.json` (bar, dock, island…),
  `widgets.json`, `agents.json`, `reactions.json`, `looks/`, and the user's own `widgets/`,
  `addons/`, `hypr-plugins/` and `themes/`.
- Den generates `~/.config/hypr/den.lua`. The starter profile loads it automatically.
  For your own profile, see [Hyprland integration](docs/INSTALL.md#start-and-personalize).
- `~/.local/share/furarchy/hypr-plugins/`: built plugins. `NAME.for` is the Hyprland each was built
  for, `NAME.options` its settings (read from its source), `NAME.trying` marks a load that has not
  yet survived 20 seconds: a new Hyprland that finds another's mark leaves the plugin out.
- `~/Backups/den/`: backups. `/var/backups/den/`: system files before Den changed them.

One change is one step in the history, also from the command line and from agents. System files
(login, splash, boot menu) are written by `den apply-as-root` through pkexec; `greet.rs` checks
everything it is given.

### Dock and Start menu

Open **Den → Dock** or right-click the launcher emblem on the dock. Choose **Floating** for
a centered dock or **Panel** for a taskbar with apps at the start and meters
at the far end. **Spread across the panel** switches between that layout and
a centered row. **Only icons** hides the frame. **Orbit** keeps its radial
app layout and omits meters and separators.

- Click the emblem for **Start**. Type to search, press **Tab** for all apps,
  use the arrows and **Enter** to launch, or press **Esc** to close.
  Middle-click the emblem for the regular launcher. Turn **Start menu** off to
  make that the primary action.
- Right-click an app in Start or press **Ctrl+P** to pin or unpin it. Drag
  a pinned icon along the dock and release at the glowing line to reorder.
  Release outside the pins to cancel. The right-click menu also moves pins.
- Click or scroll over a running app to switch windows. Middle-click for a
  new window. Right-click for previews and window actions.
- **Sections** offers slashes, a line, space or no separator. In **Resources
  on the strip**, choose CPU, memory, graphics, temperature, fan speed, disk
  and battery. Hover for details or click to open the related Den page.
  A dash means a reading is unavailable or paused. CPU and memory start on.
- Adjust magnification, the pointer light and window indicators under **Icons**.
  Enable **Animate the frame on reveal** to replay the **Hologram** effect
  whenever the dock returns from hiding.

### Gaming

Open **Den → Gaming** for automatic game mode, power and battery profiles,
monitor refresh and VRR status, fan readings, and game launch options.
**Super+G** changes the profile and frame limit. A game launched through
`den game run --` can show its actual FPS through MangoHud or MangoApp.
The game limit is separate from desktop animation rates.

Run `den game` for live readings or `den game doctor` for installed gaming
packages and pending upgrades in the local pacman database. See the
[setup guide](docs/GAMING.md) and [Linux gaming roadmap](docs/GAMING-ROADMAP.md).

### Animation performance

Open **Den → Performance** or run `den open Performance`. Set a global cap and
individual FPS limits for widgets, hologram panels and startup, wallpaper effects,
Vortex, audio visualizers, and Den and Lupus Guard. Drag a slider or type a number
and press Enter. A Vortex limit of 0 follows the display refresh rate. The global
cap still applies. Hyprland controls its own workspace transitions and window
movement. Video wallpapers keep their original playback timing.

**Auto** starts enabled. The default Balanced curve uses the whole CPU.

| Smoothed CPU usage | Target rate | With a 60 FPS limit |
| --- | --- | --- |
| 0–40% | 100% | 60 FPS |
| 70% | 50% | 30 FPS |
| 90% | 20% | 12 FPS |
| 100% | 10% | 6 FPS |

The graph interpolates between points. Click to add up to 16 points, drag to
adjust or right-click to remove. With the pointer over the graph, use the arrow
keys for one-unit changes or hold Shift for five. Choose a category to follow
the shared curve, edit an independent curve or keep a fixed FPS. The tabs show
target rates. Battery, visibility, game mode and GPU budget can reduce actual
work further. Lowering FPS keeps transition durations unchanged.

The **Tuner** settings include busiest-core and CPU temperature input, response
and recovery times, a minimum rate and detail reduction for panels and Vortex.
Expand **More** for stepped curves, hysteresis, pause threshold and sampling
interval. A curve at 0% skips the affected animation, even with a minimum FPS.
Switch Auto off to keep the fixed limits only. These controls do not change
hardware fan speeds.

The shell runs a single sampler in `den watch`. Run `den tuner` or
`den tuner --json` to inspect readings, percentages and target frame rates.
The CLI accepts curves as pairs of input and percentage of the capped rate.

    den set desktop:tunerCurve '[[0,100],[40,100],[70,50],[90,20],[100,10]]'
    den set desktop:panelFps 60
    den set desktop:tunerCurvePanels '[[0,100],[60,100],[90,50]]'
    den set desktop:tunerPanels own
    den set desktop:tunerPanels shared

### Hologram, sounds, startup
**Den → Hologram** has a replayable preview. Choose Centre out, Top down, Left to right
or Fade. The frame and content move together. Opening defaults to 520 ms and can be
set from 120 to 1200 ms. Closing takes half as long. Turning motion off skips the transition.
This page also controls widget motion, startup and the greeting voice.
The [rendering guide](docs/THEMING.md) covers icon preferences, the shared
shaders and visual checks for built-in and custom themes.

**Den → Sounds** offers Drone and Servo for soft machinery, Pulse for gated digital cues
and Sweep for longer gliding sounds. Advanced controls set the volume of each of seven
groups relative to the master level. Preview can audition a disabled group and respects
the master switch, volume, and game quiet mode. Files in `~/.config/furarchy/sounds`
such as `panel-open.wav` and `note.wav` take priority. See [Hologram](docs/HOLOGRAM-PLAN.md).

The ambience (Den → Sounds) is three layers that loop without a gap. The whole piece plays, or, with "It lives
with the computer", one layer comes with work and one with what you do. It goes on where it was after a restart.
It gets softer or silent beside other sound, as you like. The Ambience widget controls it. A set is a folder in `~/.local/share/furarchy/sounds` with layer1.wav to
layer3.wav; `shell/assets/sounds/import-gx.py` makes one out of an Opera GX mod you downloaded, for your own use only.

### Bar

Right-click the bar for its menu: options of the part under the pointer, parts to
add, where the bar sits and when it is seen. **Edit the bar** opens a panel beside it,
and the windows move over to make room.

- Drag parts where you want them, or from the panel into the bar. Click one for its
  options, move it with the arrow keys, put it away with its × or **Delete**.
- **Place**: any edge, length and where a shorter bar sits, thickness, and the sidebars
  swapped with their buttons. Those two buttons always stay.
- **Seen**: always, over windows, avoiding windows, or only when needed.
- With several screens: which ones have a bar, and an order of its own for each.
- **Undo** or **Ctrl+Z** goes back one step, **Undo all** to the beginning, **Esc** ends it.

What has no room is left out, the least important first, and the panel says so. In Den
the order is one line with the start, middle and end:

    den set shell:bar.layout "codex, title | workspaces, clock | space, weather, tray"

### Island and right sidebar

Press **Super+.** or click the media pill to open the compact island.
Skip tracks, pause, resume or drag the progress bar to seek. The gauges
show CPU, memory, disk and battery alongside the timers and screenshot
control. Type or click the track title to search. Clearing the query brings
the player and gauges back. Press **Super+.** again to move the island to
the center with the same query. A third press, **Esc**, or a click outside
closes it. Notifications and their actions stay available while you search.
**Super+Tab** opens Desktops, **Super+Shift+V** opens clipboard history and
**Super+Space** keeps its own app launcher.

In either size, click **Image search** to select an area or **Music ID** to
start listening. Click the stop icon to cancel recognition. In the floating
island, use the sliders beside each button to change providers, sources or
other settings. Provider choices last for the current shell session.

Choose **Emoji** or type `:` and a name, then use the arrow keys and **Enter**
to copy a match. The picker reads an existing fuzzel emoji list if present.
Otherwise it uses Python and Fontconfig to index the installed emoji font.
New shortcuts use `furarchy:island`. Existing Den profiles that bind
`quickshell:overviewEmojiToggle` still open the island. Assign `furarchy:emoji`
to a separate shortcut for direct access to the picker.

* **Image search** sends a selection, clipboard image or file to Google Lens
  or SauceNAO through the browser. Only the chosen image or crop is submitted.
  The helper strips metadata and skips public image hosts. It uses ImageMagick,
  `grim`, `wl-clipboard`, and Zenity or KDialog for file selection.
  **Copy text locally** uses Tesseract and installed language packs.
* **Music ID** listens to system audio or the microphone on request. SongRec
  sends a fingerprint to Shazam. Optional AudD sends up to ten seconds of audio
  and needs FFmpeg and `AUDD_API_TOKEN` in the shell environment. Both
  use Python 3, `pactl` and `setpriv`. Choose the time limit before starting.
* **Super+C** opens quick controls and notification history. Click the alert
  count to toggle Do Not Disturb. **Ctrl+Page Up/Down** switches between
  Calendar, To Do and Timer.

### Codex usage

Hover over the Codex logo for limits, reset time and the default model. Click it from
any sidebar tab to open **AI → Codex**. The gauge exits the card editor and
returns to your last usage page. **Chat** keeps your draft when you switch tabs.
The dashboard follows Mirai's theme. Use **Den → Bar → Codex** to hide the gauge
or change its display. The optional daily token goal changes the bar reading only.

| Page | Controls |
| --- | --- |
| Overview | Allowance, credits, pace, context and token history. Choose model, reasoning and speed, then **Save** to change new chat defaults. |
| Activity | Change the time range and explore daily, hourly and project totals. |
| Models | Filter usage by model and effort, and inspect recent samples. |
| Health | Check data sources and workspace status, open a transcript, resume a chat or start the CLI. |

Press **1–4** or **← / →** to change page, **R** to refresh and **Ctrl+Tab** to switch
between Usage and Chat. **E** opens the card editor. Reorder, hide or move cards to
another page. Layouts are stored in `sidebar.codexCards` in the shell settings.
**Esc** exits the editor. Add the optional Codex widget from Den or run either command.

    den widget add codex
    den widget add codex .5 .5 gamebar

#### Local helper

Mirai reuses the [Codex Usage](https://github.com/CyrixJD115/KDE-Codex-Plasmoid)
Rust helper. An existing installation works directly. **Start helper** starts its
user service if it is stopped. For a fresh install, the following optional command
builds the helper, installs it under `~/.local/libexec`, enables and restarts its
systemd user service. It defaults to the sibling checkout shown here.

    apps/install-codex.sh ../KDE-Plugins/Codex-Usage-Plasmoid

The helper needs Cargo to build, `curl`, and a signed-in Codex CLI for account readings.
It uses Konsole for new and resumed CLI sessions. The shell shares a single snapshot
from `127.0.0.1:47631` across screens and widgets. It checks every five seconds with
Usage open and every 30 seconds with only a meter. Checks pause on lock or when no
view needs the data. Disabling AI in Den also disables the connection.
The helper manages account access and CLI settings. The sidebar requests the chat
keyring only when you select Chat.

### Claude usage

Click the Claude logo in either bar orientation or open **AI → Claude**.
Overview, Activity, Models and Health work like the Codex pages. **Ctrl+Tab**
switches between Chat and the last usage tab. Each dashboard remembers its own
page and filters. **E** edits the Claude layout in `sidebar.claudeCards`.
Use **Den → Bar → Claude** for the gauge style, rotating readings and daily goal.

    qs -p shell ipc call sidebarLeft claude
    den widget add claude
    den widget add claude .5 .5 gamebar

**New chat defaults** reads the Claude Code model catalog on this computer.
Choose **Latest** to follow a family alias or a version to pin it. **Save** sets
the user model and its [per-model effort](https://code.claude.com/docs/en/settings-reference#modelsettings)
in `~/.claude/settings.json`. **Auto** clears that model's saved effort. **Extra**
means `xhigh`. On supported models, **Launch Max** starts a single session at
[Max effort](https://code.claude.com/docs/en/model-config#adjust-effort-level)
without changing defaults. Project settings, environment variables and organization
policies can override user defaults.

The built-in Python 3.11+ reader follows `CLAUDE_CONFIG_DIR` and uses Claude Code's
local catalog, cached account readings and project transcripts. It keeps the
activity index in memory, counts each assistant message once and includes cache
reads and writes in token totals. These totals describe local activity. Plan
percentages come from Claude Code. Old readings are marked stale after 15 minutes
and expired windows disappear. If no reading is available, local activity still works.

**R** or the refresh icon asks Claude Code to run its own
[`/usage` command](https://code.claude.com/docs/en/commands) in safe mode.
The **/usage** button opens it in Konsole for interactive checks. Background
polling only reads local files, every five seconds with the dashboard open or
every 30 seconds with a meter. It stops on lock, when AI is disabled or when
no view needs data. **Health** opens new and resumed CLI sessions in Konsole
and shows transcripts with `less`. Tested with Claude Code 2.1.358. Cache formats
can change with CLI updates.

### ZCode usage

Open **AI → ZCode** or click the ZCode logo. Choose a GLM model and reasoning
effort under **New chat defaults**, then **Save**. Local activity and model history
are available while the app is closed.

For live limits while ZCode is closed, select **Connect API** and enter your
individual Coding Plan key in the masked desktop dialog. **Health → Coding Plan API**
shows the last reading and lets you change or remove the key.

For reset cards, quit any open ZCode instance and select **Launch ZCode** on
Overview. Sign in to your Coding Plan in ZCode. The bar badge counts usable
five-hour and weekly reset cards. **Review in ZCode** opens Usage Stats, where
you select a quota and confirm the reset. **R** refreshes the readings. See
[ZCode setup and free reset rules](docs/ZCODE.md) for details.

Use **Den → Bar → ZCode** for the gauge and daily token goal. **E** edits
the independent layout in `sidebar.zcodeCards`.

    qs -p shell ipc call sidebarLeft zcode
    den widget add zcode
    den widget add zcode .5 .5 gamebar

### Extending it

- A setting: one line in `den-core/src/settings/catalog.rs`, and its default if it has none.
- **Den → Widgets** manages the desktop (Super+Shift+W) and Game Bar (Super+G).
  Start a plugin with `den widget new "My meter"` or adapt an existing one with
  `den widget fork score "Match tracker"`. Run `den widget check` to validate
  your catalog. The [widget guide](docs/WIDGETS.md) covers controls, actions and hot reload.
- Create shell add-ons under `shell/addons/NAME/` or with `den addon new`.
  Hyprland plugins live under `plugins/NAME/`. Use `den plugin new`, then `den plugin dev`.
- Claude Code, Codex, ZCode and local models can work on the desktop through Den.
  Start with `den agent list`. The [agent guide](docs/AGENTS.md) covers tasks,
  the sidebar chat and permissions, which steer agents but are not a sandbox.

### Tests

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
    tests/bar.sh build/t-bar                     # drags the bar's parts, swaps the sidebars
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

## Shell (Quickshell)

`shell/` is the desktop: bar, wallpaper, launcher, sidebars, widgets, lock screen.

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
`~/.config/furarchy/shell/config.json` (bar, weather, sidebars and widgets; also the gear in the right sidebar).

Test in an invisible Hyprland, with screenshots. The two halves can run at the same time:
`tests/shell.sh build/t-main` and `PART=extra tests/shell.sh build/t-extra`.
