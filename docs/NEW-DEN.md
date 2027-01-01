# Mirai Den

The window for all of the desktop's settings, made with [Rt](https://github.com/CyrixJD115/Rt) in Rust and QML: `apps/mirai`, the program
`mirai-den`. Since 2026-12-31 it has every page the window before it had; [what each page does](NEW-DEN-PAGES.md)
is a list to test by. The installer builds it and fetches Rt for it.

**Super+,**, `den` and `den open PAGE` lead to it. `den` itself stays what it was: the commands, the MCP server and
what runs in the background. The window from before, made with Iced, is **Mirai Den Legacy** (`den legacy PAGE`). It is there
for comparison, no menu shows it, and it gets no new pages.

Read `AGENTS.md`, [the rendering guide](THEMING.md), [the panel guide](PANELS.md) and Rt's README before you change something.

## What holds for every page

- **Logic belongs in `den-core`,** without a window and with tests. Both Dens use it from there.
- If Rt lacks something, change Rt in its own repository, as its `AGENTS.md` says, and nothing of Mirai goes in.
- Colours, fonts, corners and durations only through `Look`, which follows the theme and
  [the place between modern and futuristic](THEMING.md#from-modern-to-futuristic).
- Everything works with the mouse, the keyboard and touch. Focus is always seen.
- Every change takes effect at once and is one step to undo. Ask before what cannot be undone.
- Keep the page names, so that `den open NAME` and `mirai-den NAME` lead to the same page. Search finds what is on a page.
- Match the code around you: small files, few comments that say why, plain words in the interface.

The user's taste, which is a rule here:

- Nothing pops in or out. Plan how a thing arrives, how it leaves and how the gap closes.
- An animation never starts again without a reason. A refresh, a saved setting or a new reading must leave
  what is on screen where it is: same scroll position, same focus, same selection.
- What shows progress shows the real one. Every ring, bar and light is a real number of this computer.
- Motion off and Hologram off are both complete looks. Test each alone, and both together.

## Light

Aim for: nothing drawn at rest, a start as quick as now, and under 100 MB on ordinary pages.

- Only the page that is open exists. Its readings, timers and followed files end with it.
- Nothing draws while nothing changes. Everything stands still when the window is hidden or not in use.
- Lists go through `rt.list` and `rt.edit_list` with a stable key, never a whole new array for one changed row.
  Long ones use a `ListView`.
- Anything slow (network, Bluetooth, packages, thumbnails, wallpaper searches, reading a picture's colours) is a
  `.background` command that can be cancelled. Searches use `Rt.latest`. `.on` stays for what changes settings, in order.
- Pictures load asynchronously, with a `sourceSize` of what is shown.
- Animate `x`, `y`, `scale` and `opacity`, not what makes a whole column lay itself out again. Use shaders
  only where they are seen, and `layer.enabled` only while something needs it.
- Draw on the graphics chip that is awake already, as `fur_ui::prefer_low_power` does.

## How a page is made

Since 2026-12-31 every page has files of its own, so that several can be made at once. For Shortcuts these are
`src/pages/keys.rs`, `qml/pages/Shortcuts.qml` and `tests/pages/keys.py`. `nav.rs`, `main.rs`, `den.rs` and
`Main.qml` know them already and need no change.

**Rust.** `add` registers the commands, named `keys.add`, `keys.remove`…, and pushes the page. Its type implements
`Page` (`src/pages/mod.rs`): `open` puts what is known into the state, `show` brings the state up to date after every change of
the settings, `left` lets go of things, `follow` names more files to watch. `ready` is true by itself; the page
stops being shown as one of the old Den once it no longer uses `Later`.

- `s.on(app, "keys.remove", |den, id: String| …)` changes settings: in order, saved, shown, and one step to undo.
- `s.slow(app, "walls.search", |s, task, words: String| …)` is for the network, programs and disks. `s.lock()` only for a
  moment. Look at `task.is_cancelled()`; a page that reads something every second waits with `task.wait_cancelled(…)`.
- What a page knows between commands is behind its own lock. Take the settings' lock first, then the page's, never the other way.
- State has the page's name (`rt.set("keys", …)`), long lists go through `rt.list` and `rt.edit_list`.
- `find(den, words)` of a page is what the search finds on it.
- Refuse with words for people: `Err("Hyprland does not answer".into())` becomes a message at the bottom of the window.

**QML.** The file begins with `import QtQuick`, `import Rt`, `import ".."` and is a `Page { id: root; … }`. `root.win` is the window:

| | |
| --- | --- |
| `win.part(i)` | how far the i-th thing on the page has arrived: give it to `a` of every `Frame` and `Card` |
| `win.ask(name, args)` | a command; what it refuses is said |
| `win.tell(name, args)` | the same, and the words it answers are said too, also when the page was left meanwhile |
| `win.latest(key, () => …)` | the same while something is dragged: only the last one counts |
| `win.set(id, value)`, `win.step(true)`, `win.go("Themes")` | a setting, undo, another page |
| `win.say(words, bad, undo)` | the message at the bottom, with Undo |
| `win.confirm({ title, text, yes, danger })` | a question; promises true or false |
| `win.choose({ title, filters: [["Pictures", ["png"]]], many, dir, save })` | the desktop's file dialog; promises paths, none if nothing was chosen. A test puts its own there: `root.choose = q => Promise.resolve(["/a.png"])` |
| `win.turn(() => win.ask("…"))` | another view within the page: what is there leaves, that is done, what is new arrives. The page's `name` and `large` stand on top then |
| `win.holding = (next, stay) => …` | something is not saved: whoever wants to leave asks this first, and `next()` goes on |
| `win.active` | whether anyone is looking: nothing is read or drawn when not |

`Card` is a frame with a name, `Field` a line with a control on the right, `Line` a setting, `Sections { win: root.win; from: 4 }` the
catalogue's rows of this page (name them in `rows: [ … ]` of the page, for the search; `beside` puts something more into each row), `Note` words where nothing is, `Thumb` a picture,
`Fold` what comes and goes. `Words` writes; `mono: true` is for numbers, codes, paths and keys, `caps: true` for labels.
`Glyph` draws signs. Name no font, colour, radius or duration: `Look` has them, and they change with
[the style](THEMING.md). Do not ask `Look.hologram` for a shape; `Look.round(12)` knows.
Things that a test or a person needs to find have an `objectName`.

**Tests.** `tests/pages/keys.py` has `SHOTS` for `look.py` and `test(t)` for `window.py`; both take page names to run only those:
`python3 -I apps/mirai/tests/window.py apps/target/debug/mirai-den build/t-window keys`. `t.Desk` is a made-up desktop: `d.answers["j/clients"] = […]`
is what Hyprland says, `d.heard` what it was asked, `d.tool("nmcli", "echo …")` a stand-in for a program and `d.asked("nmcli")` what that was asked.
`Computer(d)` from `tests/pages/_computer.py` is a whole computer of such: networks, sounds, phones, updates and lights that remember
what they are told, are slow (`c.slow`), fail (`c.fail`) or are not installed (`c.without`).

For readings and lists `qml/pages` has `Reader` (a command that goes on while the page is looked at), `Arriving` (the rows of an
`rt.list`, which come and go softly), `Deed` (words with buttons, below each other in a small window), `Waiting` and `Missing`.
What runs programs that may take long goes through `den_core::system::until`: they end when the page is left or Stop is pressed.

`tests/recording.py` presses real keys in a real Hyprland, to see that recorded shortcuts work.

## Test it

- Use a private profile and a hidden session. Never change the user's settings, theme or running shell for a test, and never
  join a network, pair a device, install updates, change the login screen or write system files. Use stand-ins, as the tests there do.
- Each page has a test that uses it as a person would, and pictures: Mirai, one other theme, a small window, Hologram off,
  motion off, and the middle of an animation. **Look at the pictures.**
- Test the empty and the broken: no Hyprland, no network, no battery, no themes of one's own, a very long name, a program that is not installed.
- All tests of `den-core`, `den` and `apps/mirai` pass, and QML gives no warnings.

| | |
| --- | --- |
| `apps/mirai/tests/window.py PROGRAM OUT [PAGE…]` | uses the window; needs no screen |
| `apps/mirai/tests/look.py PROGRAM OUT [NAME…]` | takes the pictures, in a private KWin |
| `apps/mirai/tests/recording.py` | presses real keys in a nested Hyprland while a shortcut is recorded |
| `apps/mirai/tests/beside.py OLD NEW OUT PAGE…` | the same page in both Dens |
| `apps/mirai/tests/measure.py` | start, rest, memory and frames, for both |

KWin is killed at once in a terminal that hands down a realtime limit of 0 (`ulimit -R`), as programs do that the shell
started on a computer without `rtkit`. Run the test with `systemd-run --user --pipe --wait --same-dir` then.

## Not tried for real

Stand-ins only so far: real Wi-Fi and Bluetooth, sound devices, a phone, RGB lights, a dictation model, a real update,
the login screen and boot menu, plugins from the net, touch, and CoolerControl.

## Numbers

From `apps/mirai/tests/measure.py`, 3 rounds at 60 Hz in a private KWin without a screen, middle values,
all in one go. Compare only within one table: another day the computer is busier.

**Every page, 2026-12-31**, 2 rounds, on a busy computer (load 10)

| | Old Den | Mirai Den |
|---|---|---|
| At rest: Hologram, Themes, Network | 0.4 % of a core | 0 %, nothing drawn |
| At rest: Home, with its living backdrop | 15.1 % | 8.9 % |
| At rest: Animations, with its films | 15.8 % | 14.9 % |
| At rest: Gaming | 0.6 % | 2.2 %, its rings glide |
| Memory | 57 to 62 MB | 68 to 92 MB |
| First frame after | 157 ms | 342 ms |
| Scrolling | 11.1 %, nothing late | 13.7 %, nothing late |
| Changing pages | 13.4 % | 14.4 % |

- The first frame came twice as late as in the old Den. Since then the window shows itself before its page is made, and a
  page is read when it is opened: 236 ms instead of 292 ms, measured in one go. What is left is starting Qt itself.

**Stage 1, 2026-12-29**

| | Old Den | New Den before | New Den now |
|---|---|---|---|
| Home, at rest | 10.6 % of a core | no Home yet | 7 % |
| Hologram, at rest | 0.2 % | 0 % | 0 % |
| Memory on Home | 50 MB | – | 84 MB |
| Memory on Hologram | 50 MB | 74 MB | 75 MB |
| First frame after | 101 ms | 182 ms | 196 ms |
| Scrolling | 7.9 %, nothing late | 10.3 % | 9.9 %, nothing late |
| Changing pages | 9.7 % | 6.4 %, without leaving | 9.5 % |

- Not reached: the first frame still comes later than in the old Den, and scrolling takes a little more.
- The new Den takes only the driver of the chip that draws the desktop, and no other desktop's theme (`src/light.rs`).
  In the first run of that day, still with NVIDIA's driver, it took 81 to 102 MB.
- `tests/beside.py` takes the same page in both Dens, to compare.
