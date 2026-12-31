# Desktop and Game Bar widgets

Open **Den → Widgets** to choose Desktop or Game Bar. Search by name, instance ID,
category or keyword. The numbers in the catalog count copies on that surface.
Adding always creates a new instance. **Duplicate** keeps the plugin and copies
its settings. **Make it my own** makes a separate plugin you can edit.

Den shows your screens with the widgets on them. Drag one there, or go to it with
Tab and use the arrow keys, one logical pixel at a time or ten with Shift. Return
opens its settings. It keeps in line with the middle, the quarters and the others.

- **Desktop** — Use Super+Shift+W to arrange widgets. Click a widget or press
  Tab to select one. Drag to move, scroll to resize, or use the arrow keys for
  one logical pixel at a time. Hold Shift for ten. Enter opens settings,
  Ctrl+D duplicates, Delete removes and Ctrl+F searches the catalog. Press Esc
  to close the current editor. The arrows in Den raise or lower a widget.
- **Game Bar** — Use Super+G. In Compact mode, navigate with Left and Right,
  the wheel or controller shoulder buttons. Use the + page to add a widget
  and the three dots for its actions. The arrows in Den change page order.
  In Spread mode, right-click an empty area or use +. Closing a floating
  widget hides it from Spread and unpins it from view until you show it
  again. Its settings, pin preference and Compact page stay available.
- **Pins** — Pin a widget to keep it visible when the bar closes. Turn on
  click-through for a passive display. Open the bar again to use its controls.
  A copy sent to another surface starts visible with pinning and automatic
  wallpaper placement off.
- **Settings** — Right-click a widget or use the sliders icon. Options come
  from its plugin. Position controls the display, exact X/Y percentages,
  lock and Game Bar behavior. Style includes tilt, opacity, size and a
  custom colour. Tidy up arranges unlocked widgets around locked ones.
  If they cannot fit, it leaves the layout alone.

Use Ctrl+Z and Ctrl+Shift+Z in Arrange for consecutive widget edits. If an
unrelated change is next in Den's history, open Den to review it. Rapid changes
to one control are batched, and commands issued together by a plugin can be
undone in one step.

## Make a plugin

A plugin lives under `$XDG_CONFIG_HOME/furarchy/widgets/<kind>`, usually
`~/.config/furarchy/widgets/<kind>`. The folder name is the kind. Its two
entry files are `widget.json` and `Widget.qml`. A local folder takes precedence
over a built-in with the same name. Only install QML you trust. Widgets run
with the shell's access to your account and can execute programs.

    den widget new "My meter"
    den widget check my-meter
    den widget add my-meter
    den widget add my-meter .8 .3 gamebar

To start with the [scoreboard](../shell/widgets/score/Widget.qml), run
`den widget fork score "Match tracker"`. This copies its files and options into
`match-tracker`. It leaves all instances and the original source alone. Forking
skips hidden directories and rejects symbolic links and special files.
In Den, open a widget, choose **Make it my own** and give it a name. **Make your
own** at the end of the page generates a starter with a chart and audio controls.

The shell watches discovered user plugins. Saving either entry file updates
the desktop, pins and Compact panel. Use **Look again** in Den or `den widget refresh`
to rediscover packages and reload widget entry points without restarting
the shell. Imported helper components may still be cached. `den widget reload`
restarts the entire shell.

`den widget check` checks the active catalog. Supply a kind or a folder path to
inspect one package, including an uninstalled one. Add `--json` for the metadata
and `broken` diagnostics. A failed check exits nonzero. It checks the manifest
and entry files without running plugin code. When the Qt 6 tool is installed
at `/usr/lib/qt6/bin/qmllint` it also checks QML syntax. Inspect `qs log` for
runtime and import errors. A broken package remains visible for repair.

## Declare controls in widget.json

    {
      "api": 1,
      "title": "Counter",
      "symbol": "add_circle",
      "category": "Gaming",
      "keywords": ["tally", "points"],
      "help": "Click to count another point",
      "back": "glass",
      "options": [
        { "key": "points", "title": "Points", "kind": "number", "min": 0, "max": 99, "step": 1, "default": 0 },
        { "key": "show", "title": "Show caption", "kind": "switch", "default": true },
        { "key": "caption", "title": "Caption", "kind": "text", "hint": "Team name", "default": "Home", "when": ["show", true] },
        { "key": "style", "title": "Style", "kind": "choice", "of": [["plain", "Plain"], ["bright", "Highlight"]], "default": "plain" },
        { "key": "ink", "title": "Highlight", "kind": "color", "default": "#22D3EE", "when": ["style", "bright"] }
      ]
    }

Older manifests default to API 1. Category and keywords are optional.
`symbol` is a Material Symbols name. Backgrounds can be `glass` (default),
`solid` or `none`. Each option needs a unique key, title, kind and valid
default. Numbers step from `min`. Choices pair a stored value with a label.
`when` shows a control only when the referenced option equals the given value.
Colours use `#RRGGBB` or `#RRGGBBAA`.

Avoid the host keys `x`, `y`, `scale`, `turn`, `tilt`, `lean`, `locked`, `pin`,
`through`, `away`, `spot`, `opacity`, `tone`, `back`, `screen`, `constructor`
and `__proto__`.

## Render and interact in Widget.qml

    import QtQuick
    import qs.parts
    import qs.widgets

    Base {
        id: root
        implicitWidth: 200
        implicitHeight: 36
        actions: [
            { label: "Reset points", glyph: "replay", enabled: opt("points") > 0,
              run: () => root.updateOption("points", 0) }
        ]
        Label {
            width: parent.width - 42
            height: parent.height
            text: (root.opt("show") ? root.opt("caption") + "  " : "") + root.opt("points")
            color: root.opt("style") === "bright" ? root.colorOf(root.opt("ink")) : root.tone
        }
        Glyph {
            anchors.right: parent.right
            symbol: "add"
            enabled: root.opt("points") < 99
            onClicked: root.updateOption("points", root.opt("points") + 1)
        }
    }

`Base` receives live bindings before `Component.onCompleted`. Give the root
an implicit width and height. Two views of the same ID can exist at once,
for example a pin and its Compact page. Store shared values in declared
options and reserve local properties for transient presentation state.

| API | Use |
|---|---|
| `entry.id`, `entry.kind`, `entry.pin`, `entry.through` | Current instance and its flags |
| `about` | Plugin metadata, including the absolute `folder` |
| `opt(key)` | Saved override or manifest default |
| `updateOption(key, value)` | Edit a declared option on this instance through Den |
| `actions` | Rows for right-click and Compact menus, each with `label`, `run` and optional `glyph` and `enabled` |
| `host.surface` | `desktop`, `gamebar` (Spread and pins), `compact` or `panel` ([a part of a panel](PANELS.md#widgets-in-panels)) |
| `host.screenName`, `host.availableWidth` | Output and width in logical pixels |
| `host.arranging`, `host.barOpen` | Desktop editing state and whether the Game Bar is expanded on a floating instance |
| `tone`, `colorOf(name)` | Selected colour and theme or hex colour conversion |
| `reads: true`, `hears: true` | Subscribe to system readings or audio levels while visible |
| `seen`, `still` | Use `running: root.seen` on timers and `behind: root.still` on Pulse |

## Script the layout

The layout is a JSON array in `~/.config/furarchy/widgets.json`. Each item has
a unique ID. X and Y measure its centre as fractions of the output. An empty
screen means every desktop. The reserved screen `gamebar` places it in the
Game Bar. The following commands assume the first scoreboard has ID `score`.

    den widget list --json
    den widget add score .3 .4 DP-1
    den widget copy score gamebar
    den widget change score a 3 score b 2
    den widget set score home Wolves
    den widget reset score home
    den widget reset score
    den widget undo
    den widget redo

Use `change` for one atomic edit with multiple ID, key and value triples.
`reset` removes one override or all plugin overrides while keeping placement
and style. Den serializes widget edits and rejects invalid layouts. If an
editor has an older copy, rescan before retrying. Preserve a valid file when
editing by hand. The shell keeps its last valid layout during incomplete saves.

## Parts (`qs.parts`)

| Part | What it is | Set | Says |
|---|---|---|---|
| `Title` | head of a widget | `text`, `side`, `tone` | |
| `Label` | words | `text`, `color`, `font.pixelSize`, `track` | |
| `Meter` | named line that fills | `reading`, or `name`, `said`, `value` | |
| `Spark` | the last minute as a line | `reading`, or `values`, `room` | |
| `Ring` | ring gauge | `value`, `segments`, `thickness` | |
| `Slide` | slider, 0 to 1 | `value`, `live` | `moved(v)` |
| `Toggle` | on or off, with a sign | `symbol`, `text`, `on` | `clicked()` |
| `Glyph` | button that is a sign | `symbol`, `size`, `on`, `danger` | `clicked()` |
| `TextButton` | button that is a word | `text`, `size`, `on` | `clicked()` |
| `Trace` | thin line of light | `strength` | |
| `Wire` | figure drawn by light | `figure`, `level` | |
| `Pulse` | the one clock for movement | `behind` | `beat(seconds)` |

Icons use Material Symbols names. Set `tone` on controls and `color` on labels.

## Live data (`qs.core`)

- `Readings.level("cpu")` 0 to 1, `Readings.show("cpu")` as words,
  `Readings.past.cpu` the last minute, `Readings.r` everything there is
  (see it with `den readings`). Readings include cpu, cores, memory, swap, gpu, gpumem,
  disk, read, write, down, up, heat, gpuheat, diskheat, battery, watts, fan,
  load, volume, light, sound, seconds, minutes, hours.
- `Clock.hour`, `.minute`, `.second`; `Sys.uptime`, `.netName`, `.charge`.
- `Live.player`, `.playing`, `.bars`, `.span(seconds)`; `Audio.volume`, `.set(v)`.
- `Ambience.on`, `.toggle()`, `.next(1)`, `.levels`, `.seek(seconds)`.
- `Settings.o` everything Den keeps under `desktop:`; `Theme.neon`, `.amber`,
  `.rose`, `.mint`, `.fg`, `.dim`, `.font`.
- `import qs.services as II` for notifications, timers, clipboard, weather and
  updates. The widgets in `shell/widgets` show how.
- Use `Process` to run a command, as in `shell/widgets/command`.

### Motion and battery life

Use `Pulse` for motion so the desktop frame limits apply. Use a slow timer
for data that changes infrequently and pause it when the widget is hidden.
