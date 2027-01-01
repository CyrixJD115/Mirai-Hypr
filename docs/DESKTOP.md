# Using the desktop

What the parts of Mirai do, and their keys. [Installing](INSTALL.md), [themes](../themes/README.md),
[gaming](GAMING.md), [usage of coding agents](AI-USAGE.md) and [agents on the desktop](AGENTS.md) have pages of their own.

## Panels

Everything at the edge of a screen is a panel. The bar and the dock are the two you start
with; make as many as you like, on any edge and any screen. Right-click one for its menu, or
choose **Edit panels**: a drawer opens, and the windows move over to make room.

- Drag parts along a panel, from one panel to another, or out of the drawer. Click a part for
  its settings, move it with the arrow keys, put it away with **Delete**. The same part may be
  there several times, each with settings of its own.
- A panel has an edge, screens, a length and thickness, and a shape: hugging the corners,
  floating, plain, islands, a notch, a wave, an arch, bare or an orbit. Drag the handles of the ruler
  for its length. Two that hug neighbouring edges become one frame.
- It is always there, dodges windows, hides by itself, or lets windows go over it.
- **Free space** pushes what is around it apart. Two of them keep what is between them in the
  middle of the screen.
- A **Drawer** opens a small panel of its own. Hold a part over it to put the part inside.
- **Window pictures**, **Map**, **Racks** and **Timeline** show the windows live, the workspaces to scale,
  what each app takes from the computer, and the day.
- **Rules** change a panel or a part by themselves: thinner on battery, away while a window has the
  whole screen, or while the pointer is on another part.
- **Profiles** are whole arrangements to go between, by hand or when a second screen is there.
- Drop a file, a folder or an app on a panel, and it stays there as a button. Drag apps out of Start.
- Give **Panels by keyboard** a shortcut in Den to go through them with the arrows or a controller.
- **Undo** or **Ctrl+Z** goes back one step, **Undo all** to the beginning, **Esc** ends it.

What has no room is left out, the least important first. The last button of each sidebar stays.
Your bar and dock from before become panels the first time. From a terminal:

    den panel list                  # the panels and their parts, with ids
    den panel kinds                 # what there is to add
    den panel part bar clock        # one more clock
    den panel set bar thick 40
    den panel undo

[How panels work](PANELS.md) is for those who want to write a part.

### Apps and Start

- Click the emblem for **Start**. Type to search, press **Tab** for all apps,
  use the arrows and **Enter** to launch, or press **Esc** to close.
  Middle-click the emblem for the regular launcher.
- Right-click an app in Start or press **Ctrl+P** to pin or unpin it. Drag
  a pinned icon along the panel to reorder it, and release outside the pins to cancel.
- Click or scroll over a running app to switch windows. Middle-click for a
  new window. Right-click for previews and window actions. Several windows of an app share
  one icon, or have one each: that is a setting of the part.
- Drop a file on an app to open it there.
- A **Meter** shows CPU, memory, graphics, temperature, fan speed, disk or battery. A dash
  means a reading is unavailable or paused.

## Island and right sidebar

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
  **Copy text locally** uses Tesseract and installed language packs, through [Pawprint](PAWPRINT.md) when it is installed.
* **Music ID** listens to system audio or the microphone on request. SongRec
  sends a fingerprint to Shazam. Optional AudD sends up to ten seconds of audio
  and needs FFmpeg and `AUDD_API_TOKEN` in the shell environment. Both
  use Python 3, `pactl` and `setpriv`. Choose the time limit before starting.
* **Super+C** opens quick controls and notification history. Click the alert
  count to toggle Do Not Disturb. **Ctrl+Page Up/Down** switches between
  Calendar, To Do and Timer.

## Hologram, sounds, startup
**Den → Hologram** places the whole desktop between modern (round, soft, a font to read) and
futuristic (cut frames of light, the fine grid, one font for all). Nine places have a name, and every
place between is one too. A small desktop shows it while you drag. Corners, light, grid, surfaces, movement
and letters follow, or stand at a place of their own. In a terminal: `den set desktop:holoStyle 62`, or `half`.

How frames open comes with the style, or choose Centre out, Top down, Left to right
or Fade yourself. The frame and content move together. Opening takes 520 ms at the futuristic end and can be
set from 120 to 1200 ms. Closing takes half as long. Turning motion off skips the transition.
This page also controls widget motion, startup and the greeting voice.
The [rendering guide](THEMING.md) covers icon preferences, the shared
shaders and visual checks for built-in and custom themes.

**Den → Sounds** offers Drone and Servo for soft machinery, Pulse for gated digital cues
and Sweep for longer gliding sounds. Advanced controls set the volume of each of seven
groups relative to the master level. Preview can audition a disabled group and respects
the master switch, volume, and game quiet mode. Files in `~/.config/furarchy/sounds`
such as `panel-open.wav` and `note.wav` take priority. See [Hologram](HOLOGRAM-PLAN.md).

The ambience (Den → Sounds) is three layers that loop without a gap. The whole piece plays, or, with "It lives
with the computer", one layer comes with work and one with what you do. It goes on where it was after a restart.
It gets softer or silent beside other sound, as you like. The Ambience widget controls it. A set is a folder in `~/.local/share/furarchy/sounds` with layer1.wav to
layer3.wav; `shell/assets/sounds/import-gx.py` makes one out of an Opera GX mod you downloaded, for your own use only.

## Animation performance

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
