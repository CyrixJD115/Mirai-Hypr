# Panels

Everything at the edge of a screen is a panel: what used to be the bar and the dock are two
of them. A panel has an edge, screens, a shape and parts; each part has options of its own.

- `shell/panel/catalog.json` says what a panel and each part lets you set. The shell and Den
  both read it. A new option is one line there and `opt("key")` where it counts.
- `~/.config/furarchy/panels.json` has the user's panels, with only what differs from the catalog.
  Only Den writes it (`den panel …`), so every change has a step back.
- `shell/panel/` draws them.

## Inside the shell

`Panels` (`import qs.panel`) is the one place that knows the layout.

| `Panels` | |
|---|---|
| `ready`, `layout`, `catalog`, `mainScreen` | `layout` is `{ main, panels: [{ id, name, screens, set, parts: [{ id, kind, set }] }] }` |
| `panel(id)`, `part(id)`, `home(partId)`, `kind(name)` | the data, the panel a part is in, a kind from the catalog |
| `panelOpt(panel, key)`, `partOpt(part, key)` | the value, or the default |
| `setPanel(id, key, value)`, `setPart(id, key, value)`, `setScreens(id, names)` | shown at once, saved shortly after |
| `addPanel(name, set, kinds)`, `copyPanel(id)`, `removePanel(id)` | the first two answer the new id |
| `addPart(panelId, kind, index, set)`, `copyPart(id)`, `removePart(id)`, `movePart(id, panelId, index)`, `stepPart(id, by)` | `index` is one of `parts`, or -1 for the end |
| `undo()`, `redo()`, `undoAll()`, `canUndo`, `canRedo`, `problem` | `undoAll` goes back to when editing began |
| `editing`, `editPanel`, `editScreen`, `picked` | ids; `picked` is a part or empty |
| `drag`, `drop`, `grab(what)`, `dragTo(x, y)`, `land()`, `letGo()` | `what` is `{ id }` of a part or `{ kind }` of a new one. Points are of the whole desktop. `drop` is `{ panel, screen, index }` |
| `views` | by `panelId@screenName`: the windows, each a *host* |
| `reach(screenName, edge)` | what always visible panels take there, in pixels |
| `islandSpot(screenName)` | `{ edge, centre, thick }`, or null when the island is not in a panel |
| `act(name, command, screenName)` | does one of the catalog's actions |
| `menu(screenName, x, y, panelId, partId)` | opens the menu; the point is on that screen |
| `hostOf(item)` | the host around any item |

A **host** is the window of one panel on one screen (`Panel.qml`).

| host | |
|---|---|
| `pid`, `me`, `opt(key)`, `screen`, `screenName` | which one, its data and options |
| `edge`, `vertical`, `far` | `far` is the bottom or the right |
| `thick`, `icon`, `textScale`, `magnify`, `design` | sizes in pixels, and the shape in use |
| `depth` | from the screen's edge to the inner edge of the panel |
| `shown`, `out`, `hovered`, `awake` | `out` goes from 0 (away) to 1. `awake` is false while nobody can see it: stop timers and readings then |
| `hold(item, on)` | keeps the panel out while something of it is open |
| `away` | the `Edges` value a popup goes to |
| `pointer` | along the panel, or -1 |
| `project(at)` | where a resting place along the panel is, with what grows under the pointer |

A **part** is `parts/<Kind>.qml` and starts from `Part`. It gets `host` and `me`, and has `opt(key)`,
`vertical`, `tone` and `begin` (its resting place along the panel). It says how large it is with
`implicitWidth` and `implicitHeight`, and may set:

| part | |
|---|---|
| `wanted` | false: it takes no room, such as a battery where there is none |
| `flexible` | it takes what is left |
| `ideal` | for one that shortens itself, such as **Map**: the length it would take if it were alone. Such parts share the room, and `room` is what this one gets |
| `zooms` | its icons grow under the pointer; it then reads `zoom` |
| `clicked(button)`, `scrolled(up)` | signals; the slot sends them unless the user chose another action |
| `ownInput` | true: the part has mouse areas of its own for the left button |

## Drawers

The part `drawer` opens a panel of its own out of the one it is in. That panel is one like any other, with
`within` set to the drawer's id: it has a look, options and parts, a drawer among them if you like. Its edge and
screens are those of the panel it comes from. In the editor it opens when you pick it, and also when you hold a
part over it, to drop the part inside. A copy of a drawer has its own of everything in it; removing one removes all
that is in it, except the last button of a sidebar.

    den panel part bar drawer            # answers drawer; its panel is the last in den panel list
    qs -p SHELL ipc call panels drawer drawer    # opens or closes it, for a shortcut

`Panels.inside(partId)` is the panel in a drawer, `openDrawer(partId, screenName, on)` opens it, and a host in a
drawer has `inner` and `up`, the host it comes from.

## Shapes

`design` is `hug`, `floating`, `plain`, `islands`, `notch`, `wave`, `arch`, `bare` or `orbit`. `Slab.qml` draws the
three that are cut from one piece; `slope` is how long their slopes are, or how far the arch bows. Panels that hug
two edges and fill them become one frame, as an L, a U or all the way round: the one with the whole edge draws
the corner.

## Rules, signals and profiles

A **rule** gives a panel or a part other values while something holds, and nothing of that is written down.
Its conditions all have to hold. `hidden` is an option only rules have. From 22:00 until 6:00 is a night. While
you edit, rules rest.

    den panel set bar rules '[{"when": [{"what": "charging", "how": "is", "value": false}], "set": {"thick": 32}}]'

What can be asked stands in the catalog as `facts`, each with its `ops`; a new one is an entry there and a case
in `Facts.qml`. Only what some rule asks for is looked up. The options of parts are read with `opt(key)`,
which already knows the rules; never read `me.set` for one.

A **signal** is a name that is on or off. A click can switch it (`onClick`: `signal`, `command`: the name), so
can `den panel signal NAME [on|off]`, and any rule can listen. So one part changes another. The fact `pointed`
does the same for the pointer on a part.

A **profile** is another arrangement of all panels, under `profiles` in the file. `layout` in the shell, and
`den panel` with its tools for agents, mean the one that is shown. It is chosen by hand, or comes by itself while its
conditions hold and leaves again after; what the user chooses meanwhile stays. Which one is shown is kept in
`~/.local/state/furarchy/panel-profile`, as going from one to another changes neither.

    den panel profile add Work
    den panel profile set Work when '[{"what": "screens", "how": "above", "value": 1}]'
    den panel profile Work               # also next, previous, Everyday

## Keys, a controller, and what is dropped

**Panels by keyboard** (`furarchy:panelKeys`; choose keys for it in Den under Shortcuts, or
`qs -p SHELL ipc call panels walk`) puts a light on one part. Arrows move it, Enter presses, Tab goes to the next
panel, Escape back out of a drawer and away. `M` opens the menu, `E` the editor, `1` to `9` press at once. A controller does the
same while it is on: cross, A, B, both shoulders, Start for the menu and Select for the editor. `Walk.qml` finds what
can be pressed by `Accessible.role: Accessible.Button` and presses it with `onPressAction`, so give both to every
button of a part with `ownInput`. In the editor A lifts a part and
the cross moves it, X copies, Y removes, and the shoulders undo and redo. A part without it is one thing, and gets `clicked`.

Files, folders, addresses and apps can be dropped on any place of a panel. A file becomes a **Button** that opens it,
an app an **Apps** part with only that one. Held over a drawer they open it. A part that takes something
itself has a `DropArea` of its own, as **Apps** does to open files with an app.

## Views

- **Window pictures** (`windows`): the open windows as small live pictures, by workspace. `every` is how often a
  picture is new; at 0 only when something changes. Pointing at one shows it large and moving.
- **Map** (`map`): the workspaces to scale. Drag a window from one to another.
- **Racks** (`racks`): the open apps as units with lights for the processor, memory and disk they use, with all their
  processes. One reader (`ViewLoad.qml`) serves all of them, and only while one can be seen.
- **Timeline** (`timeline`): the day as a line, with apps in use, notifications, songs, and what agents did and
  will do. The apps and songs are kept in memory only (`ViewDay.qml`).

## Widgets in panels

The part `widget` shows any [widget of the desktop](WIDGETS.md), also your own. It is drawn small in
the panel where it stays legible, and behind an icon where it does not; `how` settles it. Pointing at
the icon opens the widget, a click keeps it open. Its options are kept in the part as `own.<key>` and
belong to this copy alone:

    den panel part bar widget            # answers widget
    den panel set widget widget calendar
    den panel set widget own.monday true

## Parts of your own

The part `made` is put together from pieces, without code. Add **Build your own** in the editor, or one of
the ready-made ones, and add icons, texts, rings, bars, graphs, pictures, buttons and gaps to it. Drag the
pieces into order. With the keyboard, Enter goes into the list, the arrows go from piece to piece, with Alt
they move it, Enter unfolds it, Ctrl+D copies and Delete removes it.

- A text names values in braces: `{cpu}`, `{temp}`, `{song}`, `{time:HH:mm}`, `{cpu:1}` (digits after the
  point). `{{` is a brace. The editor lists all of them under **Values**.
- A gauge shows one value, by its name alone: `cpu`. *Empty at* and *Full at* are its ends.
- **Only while** and **Red while** ask something: `cpu > 80 and not muted`, `app = kitty`, `down > 1M`.
  `and` binds more than `or`. What is not known is never true.
- **Asks this command** runs a command every so often. `{out}` is its first line, `{out.2}` the second, and
  if it prints JSON, `{out.weather.0.temp}` looks into that.
- What is not known shows as `–` or as an empty gauge. Nothing is looked up while the panel is hidden.

**Save as a part of my own** keeps it in `~/.config/furarchy/parts/<name>/part.json`, and it is offered
beside all others. Each one you add is a copy that can be changed freely.

    den panel own                        # yours, and those to begin with
    den panel save made "My load"        # made: the part's id
    den panel place my-load bar 2
    den panel share my-load > load.json  # to give away
    den panel paste < load.json          # one from somebody else
    den get https://github.com/who/what  # a project with a part.json
    den panel forget my-load

A `part.json` has `title`, `help`, `symbol`, `pieces`, `set` (options of the part) and `options`, which it
lets others set: `{own.city}` in a text, `$OWN_CITY` in a command. See `shell/panel/made/` for some. A picture
lies beside it. It cannot hold QML, and Den checks all of it before it is kept.

A part that was pasted or downloaded shows a lock when it has commands. A click lists them, and none
runs before you allow it there, for this one part. An agent's change to commands, `from` or `allowed` counts as
running one.

`shell/panel/Made.js` reads the texts and conditions for the shell, `den-core/src/settings/panels/made.rs`
for Den. A new source is a line in the catalog's `sources` and a case in `parts/BitSources.qml`; a new kind
of piece an entry in `pieces` and a component in `parts/BitPiece.qml`. Both parsers are held to `tests/made.json`.
