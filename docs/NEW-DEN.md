# Finish the new Den

A prompt for an agent. Start it from the main checkout with:

    Read docs/NEW-DEN.md and do the next stage that is not ticked.

---

Finish the new Den in `apps/mirai`, made with Rt (Rust and QML), until it can do everything the old
Den in `apps/den` does. Bring over the old one's look and animations, and make them better: smoother,
more alive and lighter. It must still be recognisably Den, not a redesign.

## Read first

- `AGENTS.md`, `docs/THEMING.md`, `docs/PANELS.md`, `apps/rt/README.md` and `apps/rt/AGENTS.md`
- All of `apps/mirai`. Its pieces (`Frame`, `Look`, `Line`, `Press`, `Tap`, `Fold`, `Slide`, `Hues`,
  `Emblem`, `Backdrop`) are the ones to build with. `Look.qml` has every colour and duration.
- For each page, its file in `apps/den/src` **before** you write the new one, and `apps/crates/fur-ui`
  for how the old one draws and moves.

Run both programs in a hidden session and take pictures of the same page in each before you begin it.
`apps/mirai/tests/look.py` and `apps/mirai/tests/desk.py` show how.

## What is missing

`apps/mirai/src/nav.rs` is the list. A page marked `Old` is not there at all, one marked `Part` lacks
what is more than a row of settings. Check it again, it may have changed.

| Page | Now | Old code in `apps/den/src` |
| --- | --- | --- |
| Home | missing | `home.rs` |
| Themes, with Theme Studio | part | `themes.rs`, `studio.rs`, `extract.rs` |
| Wallpapers | part | `walls.rs`, `thumbs.rs`, `spots.rs` |
| Looks | missing | `looks.rs` |
| Animations | part | `animations.rs` |
| Shortcuts | missing | `keys.rs` |
| App rules | missing | `rules.rs` |
| Performance | part | `performance.rs` |
| Hologram | done; compare its preview | `appearance.rs` |
| Widgets | missing | `things.rs` |
| Agents, Reactions | missing | `helpers.rs` |
| Plugins | missing | `plugs.rs` |
| Login & lock | part | `login.rs` |
| Displays, Sound, Network, Power, Updates | missing | `system.rs` |
| Backups | part | `system.rs` |
| Sounds, Screenshots, Lights | part | `extras.rs` |
| Gaming | part | `extras.rs`, `extras/games.rs`, `game.rs` |
| Dictation, Phone | missing | `extras.rs` |
| Fyzen Explorer | done; compare | `fyzen.rs` |

For every page, first write down each thing the old one can do: every button, field, list, message,
empty state, error and key. That list is the page's checklist. If you leave something out on purpose, say so.

## Animations to bring over

Old behaviour, and what better means. The durations, the frame limit and the reveal style come from the
user's settings through `Look`. Nothing gets a duration of its own.

| Old Den | In the new one |
| --- | --- |
| Pages arrive piece by piece: a line, a frame, then what is inside | Keep the one shared `clock`. When a page is left, it goes as well, short and backwards |
| The pill in the list on the left springs to its page | There already. Match its feel, also when it is sent elsewhere on the way |
| A theme change spreads over the window from where it was clicked | There, but make it start at the pointer. The colours of all controls follow the same wave |
| The big emblem in its orbit glides to another place and size for each page | Bring it back, as one item that travels. It is never destroyed and made again |
| The living backdrop: dots, a radar sweep, drifting light that trails the pointer | One shader pass, as now. Still when the window has no focus |
| Rings that fill in segments, and lines of the last minute (`gauge.rs`) | Real readings, moving smoothly between two of them |
| Small films of window animations, and the curve editor (`curve.rs`) | The film plays while a curve is dragged |
| Previews of window effects with the plugin's own shader (`effect.rs`) | Still taken from the plugin's source, so that they cannot drift apart |
| The fan curve with points to drag (`fan.rs`), and the colour picker | The same limits and the same keys |
| Things light up under the pointer with a spring | Without a jump when the pointer comes and goes quickly |
| Messages and dialogs come and go | The same frame and reveal as everything else |

The user's taste, which is a rule here:

- Nothing pops in or out. Plan how a thing arrives, how it leaves and how the gap closes.
- An animation never starts again without a reason. A refresh, a saved setting or a new reading must leave
  what is on screen where it is: same scroll position, same focus, same selection.
- What shows progress shows the real one. Every ring, bar and light is a real number of this computer.
- Motion off and Hologram off are both complete looks. Test each alone, and both together.

## Make it light

Measured on 2026-12-29, in a hidden session, on the Hologram page, after a first run:

| | Old Den | New Den |
| --- | --- | --- |
| CPU time to start | 0.32 s | 0.33–0.34 s |
| CPU at rest | 0.1–0.3% of a core | 0.0% |
| Memory (PSS) | about 49 MB | about 86 MB |

Aim for: no more CPU than now at rest **on every page**, a start no slower than now, and under 100 MB on ordinary pages.
Add a script to `apps/mirai/tests` that measures start, rest, memory, and frame times while
scrolling and changing pages, for both programs. Run it after each stage and write the numbers down. If a goal
cannot be met, say so with the number. Do not hide it.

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

## How to build it

- **Logic belongs in `den-core`,** without a window. Much of it is there. What is still in `apps/den/src` beside
  Iced code moves there with its tests, and the old Den uses it from there. Never copy it, and keep the old Den working.
- **`apps/den` stays.** It is also the `den` command, the MCP server and `den watch`. Add no Iced screens to it.
- If Rt lacks something, change Rt in its own repository, as its `AGENTS.md` says, and nothing of Mirai goes in.
- Colours only through `Look`. No colours, fonts or durations written into a page.
- Everything works with the mouse, the keyboard and touch. Focus is always seen.
- Every change takes effect at once and is one step to undo. Ask before what cannot be undone.
- Keep the page names, so that `den legacy NAME` and `mirai-den NAME` lead to the same page. Search finds what is on the new pages.
- Match the code around you: small files, few comments that say why, plain words in the interface.

## Stages

Do one stage at a time and tick it here. Then stop and let me try it.

- [x] **1. Ground:** the list of what each page can do, the measuring script and first numbers, the travelling emblem,
  pages that leave, the wave from the pointer, rings, traces, dialogs. Then **Home**, as proof.
- [ ] **2. Look:** Themes, Theme Studio, Wallpapers, Looks
- [ ] **3. Hyprland and shell:** Animations, Shortcuts, App rules, Performance, Sounds, Widgets
- [ ] **4. System:** Agents, Reactions, Plugins, Login & lock, Backups
- [ ] **5. Computer and extras:** Displays, Sound, Network, Power, Updates, Screenshots, Gaming, Dictation, Lights, Phone
- [ ] **6. Ready to take over:** no `Old` or `Part` left, all pages compared again, the slowest things made faster, the installer
  and its tests ready for it.

Decided on 2026-12-30: it is called **Mirai Den** (未来電 would be the electricity of the future) and is the
Den of this desktop. **Super+,**, `den` and `den open PAGE` lead to it. The old window is **Mirai Den Legacy**,
`mirai-den-legacy` or `den legacy PAGE`, and stays for the pages that are not here yet. `den` itself stays: it has
the commands and what runs in the background. Without `mirai-den` beside it or in PATH it opens the old window.
The installer does not build Mirai Den yet.

## Test it

- Use a private profile and a hidden session. Never change my settings, theme or running shell for a test, and never
  join a network, pair a device, install updates, change the login screen or write system files. Use stand-ins, as the tests there do.
- Each page gets a test in `apps/mirai/tests/window.py` that uses it as a person would, and pictures in `look.py`:
  Mirai, one other theme, a small window, Hologram off, motion off. **Look at the pictures** beside the old Den's.
- Look at several pictures from the middle of an animation too, not only its end.
- Test the empty and the broken: no Hyprland, no network, no battery, no themes of my own, a very long name, a program that is not installed.
- All tests of `den-core`, `den` and `apps/mirai` pass, and QML gives no warnings.

## At the end of a stage

1. Commit it in pieces that make sense. **Do not push.** Do not touch changes in the checkout that are not yours.
2. Build it from the main checkout and replace `~/.local/bin/mirai-den`, keeping the one from before. Leave `den` and the shortcuts as they are,
   unless `den-core` changed something the installed `den` needs. Then ask me.
3. Tell me in a few lines what to try, the numbers before and after, what differs from the old Den and why, and what
   you could not test, such as real Bluetooth, lights or a phone.

If you have to choose between two ways that I would notice, ask me. Otherwise pick the better one and say which.

## Numbers

From `apps/mirai/tests/measure.py`, 3 rounds at 60 Hz in a private KWin without a screen, middle values,
all three in one go. Compare only within one stage: another day the computer is busier.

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

- Not reached: the first frame still comes later than in the old Den, and scrolling takes a little more. Look at it in stage 6.
- The new Den takes only the driver of the chip that draws the desktop, and no other desktop's theme (`src/light.rs`).
  In the first run of that day, still with NVIDIA's driver, it took 81 to 102 MB.
- `tests/beside.py` takes the same page in both Dens, to compare.
- What each page can do is in [the list of pages](NEW-DEN-PAGES.md). Tick it there too.
