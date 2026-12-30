# The hologram desktop

See [How Mirai themes render](THEMING.md) for the current rules for packs,
icons, shared shaders and screenshots. This page records the design history.

The owner's vision of 2026-12-25, from four videos (three are in `~/Videos/furarchy`: a HUD panel, the Jarvis
boot animation, UI sounds; the fourth is the Metroid Prime Trilogy opening). **Every visual shows live data
of this computer; nothing only pretends.** Everything can be customised.

## Current checkout

Den's Hologram page replays the selected transition. The default centre-out sweep
takes 520 ms to open and 260 ms to close. Top down, left to right, and fade use
the same clock. In Quickshell, put contents directly inside `Holo` when possible.
For an existing panel with a separate `Backing`, wrap the content in
`Reveal { frame: back; … }`. Set `open: 0` and bind `shown` if the panel stays
loaded between appearances. Use `unfold: true` for a new instance on each open.
Avoid a second opacity animation. The shader and the clip both follow `travel`.

The window plugin adds Iris, Fold, Circuit and Veil. Den's Animations page has a
short-lived test window for checking the installed effect. The new Pulse and Sweep
event sets use Servo and Drone ambience respectively when ambience follows the
selected set. [Usage](AI-USAGE.md) covers the Codex dashboard, bar and
widget, plus commands to test everything in private sessions.

## Motion language, seen frame by frame
- **Panel**: two sparks at the ends of a line, the line grows (0.25 s), thickens in the middle, splits and
  slides apart into a frame with chunky corners and notches; the content turns up inside as it opens (0.6 s in all).
- **Closing**: the same backwards: frame to line to two sparks. Quick.
- **Text**: typed behind a sweeping bar, small arrows run along the edges.
- **Rings**: grow from a dot, broken segments, each ring its own speed and direction, white hot middle.
- **Drawn figure**: moving points of light draw outlines; thin lines tie them to a counter.
- **Glitch**: single frames of torn strips with split colours, never longer than 80 ms.
- Colours: near black teal, one bright accent, white for the hottest. Ours follow the theme.
- Sound: short high ticks (6 to 11 kHz) in rows, low swells under openings (around 700 Hz), rising sweeps.

## Answers
- Window effects: hologram build (default), particles assemble, scan and decode. All three, chosen in Den.
- Sounds for windows, panels, buttons, login, alerts, "and everything".
- The look goes on everything: widgets, bar, dock, island, launcher, sidebars, menus, Den.
- Ring core: computer data and sound; right-click chooses what each ring shows.
- Drawn figure: the fox (battery) and a laptop (its parts), customisable.
- Startup: full power-up showing the real parts as they start, with an optional voice. Customisable.
- Movement: smart (still behind windows, slower on battery, off in games), with settings for each.

## Steps
1. One widget system: end-4's clock and weather become our widgets; drag any time; right-click menus.
2. end-4's settings in Den; the gear in the right sidebar opens Den.
3. Window effects.
4. Live readings service, hologram parts and widgets.
5. The look on every panel, and Den.
6. Sounds.
7. Startup and voice.
8. Movement settings.

## State (2026-12-25)
All eight steps are built and installed. Where things are:
- Frames that unfold: `shell/parts/Holo.qml` (shader `holo.frag`), `Backing.qml` behind end-4's panels, `apps/crates/fur-ui/src/holo.rs` in the Rust programs. `shell/core/Layers.qml` keeps Hyprland from sliding them too.
- Drawn figures: `shell/parts/Wire.qml`, drawn by the graphics card from `shell/assets/figures/*.png` (made by `make.py` there).
- Live readings: `den readings` → `shell/core/Readings.qml`; movement: `shell/core/Motion.qml`.
- Sounds: `shell/core/Sounds.qml`, sets made by `shell/assets/sounds/make.py`. `FURARCHY_QUIET=1` only logs them (tests).
- Ambience: `shell/core/Ambience.qml` says how loud each layer is, `den ambience` (`den-core/src/ambience.rs`) plays them.
- Startup: `shell/panels/Startup.qml`, once each login; `den startup` plays it again. Voice: `den voice say WORDS`, needs `espeak-ng` or Piper.
- Settings: Den → Hologram, and Den → Sounds.

Measured with one screen, one core = 100 %: 4.5 % at rest, 13 % with five extra live widgets, under 1 % behind a window or in a game.
With three screens and music playing: see to it that nothing runs an endless animation; the album cover did, and took 15 %.

## After the first look (2026-12-25)
What the user said of it: too thick, the cyan too bright, the sounds annoying. What they want: thin, dark, dense
and calm, like the FURYX site and btop's furarchy-midnight, with amber as the second colour; sounds like drones
and soft machinery; an ambience like Opera GX's Underwave. Done with it:
- Frames are single fine lines with small corners (`holoFrame` fine or heavy, `holoLine` how bright).
- Theme `furarchy-midnight`; its wallpaper effect `strands` grows fibres out of the mark, with light that runs
  faster when the processor works and shakes with the music.
- Scales turn amber, then red, where much is bad news (`Theme.heat`); battery and volume stay calm.
- Sound sets `drone` and `servo`: nothing much above 700 Hz, slow attacks. Hover is off unless asked for.
- The last end-4 settings are in Den. Not taken over, as they have no meaning here: `showOnlyWhenLocked` and
  `styleLocked` (the lock is the SDDM theme), `useSystemFileDialog` (Den has its own picker), `aiStyling`
  (it uploads the wallpaper to Google; the dial's "Choose the dial to suit the wallpaper" does it here),
  `hoverToReveal` and `pinnedOnStartup` (one setting, `dock.hide`), the old on/off of clock and weather (the widget list).

Agreed with the user on 2026-12-25: go without the Metroid Prime opening (its download was refused, it was never seen);
the two lock-clock settings stay out; the merged dock and file-picker settings stay merged.

## Room, music and the game bar (2026-12-26)
- The island hangs below the bar and folds to a line over windows (`shell:island.tuck`); the middle of the bar has equal
  sides, a gap that can be set and a switch for each part. Since then the bar is [a panel](PANELS.md).
- The music: silence at the ends of MP3 layers is cut, 12 ms overlap, the place is remembered in `$XDG_RUNTIME_DIR`.
  `den ambience` takes `mix`, `seek` and `tell` lines and says where it is.
- Imported sounds are brought to one loudness; they were 15 to 20 dB too quiet beside the music.
- The game bar shows any widget (screen `gamebar`, `pin`, `through`). end-4's volume mixer and resources tiles are gone,
  as the App volumes and Performance widgets do the same. Pinned ones never take the keyboard from a game.
- Play time: `den watch` counts it in `~/.local/state/furarchy/playtime.json`.
- `AUDIO=1 build/try.sh …` lets the sandbox see the real PipeWire: only look, never click there.
- Compact game bar (`shell:overlay.compact`, on by default, after Xbox's Compact Mode): one panel, `overlay/CompactBar.qml`,
  with a strip to go through by wheel, drag, arrows, Tab, or LB and RB. `den pad` reads controllers from evdev and keeps
  them from the game while the bar is open. Not yet tried with a real controller.
- Spread out (`overlay.compact` off): `OverlayTaskbar.qml` is a small strip that scrolls; a sign opens or closes its
  window (`away` keeps place and settings), "Tidy up" puts them along both edges. The recorder tile became the widget
  `capture`. Change several widgets in one `den widget change`, never one process each: they overwrite each other.
- Once (2026-12-26) the shell hung at 160 % and 4.7 GB after a screenshot ("QSocketNotifier: Invalid socket"); 12 tries in the
  sandbox did not repeat it. Quickshell 0.3.2-1 was built for Qt 6.12.0 and runs on 6.12.1. `den widget reload` now ends a hung one.
