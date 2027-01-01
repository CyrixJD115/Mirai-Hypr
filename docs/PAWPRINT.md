# Pawprint

Pictures and films of the screen, and the words and codes in them. It takes an area, a window by itself, a
panel, a screen or all of them. Everything happens on this computer.

    ./install.sh --apps-only     # from the Mirai-Hypr root on Arch Linux
    pawprint                     # choose what to take

**Super+Shift+R** begins a film and ends it. A desktop from before Pawprint made films has that on "Restart the
shell": **Den → Screenshots** offers the new shortcut, says what it replaces, and moves the restart to
**Super+Ctrl+Shift+R** when you add it. The other shortcuts are there too, one press each.

**Print**, **Super+Print** and **Super+Shift+S** open it. The shell's own quick selector, which copies an area at once,
has no keys any more; **Den → Shortcuts** still offers it as "Screenshot".

## The windows

**To choose**, the screens stand still under a layer above everything. What is under the pointer is lit, with its
name and size: a window, a panel, or the screen where nothing else is.

| | |
| --- | --- |
| Click | Take what is lit |
| Wheel, Tab | What lies beneath it, up to all screens |
| Drag | An area, also over several screens. Edges of windows hold it lightly; Ctrl lets go of them, Shift makes it square |
| Space, right click | Hold what is lit as an area, to change it or draw on it first |
| Arrow keys | Move the area by a pixel; Shift by ten, Alt its size. Without an area: to the next window |
| Eight handles | Shift keeps the ratio. The numbers above it can be typed |
| W P S D | Only windows, only panels, this screen, all screens |
| C | Copy the colour under the pointer |
| Enter, double click | Take it. Ctrl C copies, Ctrl S saves, Ctrl E opens the editor |
| Escape | Leave |

The bar beside the area has the same, the pointer, a delay, films, words, and all drawing tools: what is drawn on the
desk is in the picture, and stays editable in the editor.

**The editor** has one key for each tool. A mark stays what it is until the picture goes out: it can be moved, pulled, turned,
coloured, doubled and put above or below another one, and every step goes back with Ctrl Z.

| | |
| --- | --- |
| V C | Select, crop. What is cropped can be had again |
| A L R E P H | Arrow, line, rectangle, ellipse, pen, marker. Shift: straight or square |
| T N I | Words (Enter: done, Shift Enter: another line, F2: change them), steps that count themselves, stamps |
| B M X | Blur, mosaic, cover. **For secrets take cover**: blur and mosaic can sometimes be undone, one flat colour cannot |
| S G | Spotlight: all else gets darker. Magnifier: drag from a place to where it is shown larger |
| Ctrl wheel, Ctrl 0, Ctrl 1 | Zoom, all of it, its real size. Space or the middle button moves the picture |
| [ ] | Turn it. Mirror, width and a frame are on the right |
| Ctrl V, or drop a file | Another picture |
| Enter | Copy and close. Ctrl C copies, Ctrl S saves, Ctrl Shift S saves as PNG, JPEG or WebP, Ctrl T reads the words |

The six dots at the bottom are to drag the picture into another window. Marks that were neither copied nor saved are not thrown away without a question.

**A film** begins after three seconds, or at once with Space. Its pill stands at an edge that is not in the film, on another screen
if need be; when every screen is filmed there is none, and the shortcut or the island ends it. Then the film can be played, cut at both ends, and made into
MP4, WebM or GIF. **Words** go straight to the clipboard, and a short message says which. To have them in a small
window too, with their addresses and codes, set `desktop:pawWords` to `show`.

**`pawprint home`** has all of it as buttons, with the settings and the last pictures and films.

## In a terminal

    pawprint                     # choose an area, a window or a panel, then mark it up
    pawprint window              # the active window, alone; also: screen, all, pointer
    pawprint area "100,40 640x480"
    pawprint panel Dock          # Bar, Island, or what you called a panel
    pawprint open FILE           # a picture you have; - for one that is piped in
    pawprint words               # copy the words in an area; also: words screen, words FILE
    pawprint codes               # the same for QR and bar codes
    pawprint record              # a film; also: record window, screen, all, area "…"
    pawprint record stop         # also: pause, toggle, state
    pawprint cancel              # do not take what --delay waits for

`--copy`, `--save` and `--edit` say what becomes of a picture instead of what you chose in Den. `--delay 5` waits,
`--pointer`, `--border` and `--shadow` have a `--no-` each, `--sound` takes `none`, `desktop`, `microphone` or `both`.

**For scripts and agents** there is `--no-window`: no window, no message, and the file, the words or the state are
printed. A picture is saved unless you say only `--copy`; words are only copied with `--copy`. What cannot be done
is said on the error output, and the program ends with 1.

    pawprint window --no-window                       # prints the file
    pawprint words screen --no-window
    pawprint record screen --no-window && sleep 5 && pawprint record stop --no-window
    pawprint record state                             # {"recording": true, "seconds": 4.2, …}

## Settings

**Den → Screenshots**, `den set ID VALUE`, or Pawprint's own window: they are the same.

| Setting | |
| --- | --- |
| `desktop:pawAfter` | After a picture: `edit`, `ask`, `copy`, `save`, `both` |
| `desktop:pawWords` | Words and codes from the screen: `copy`, or `show` for a window as well |
| `desktop:pawFloat` | Its windows float in the middle of the screen. Off: tiled like any other |
| `desktop:pawPointer`, `pawBorder`, `pawShadow` | With the pointer; a window's border; room and a shadow around it |
| `desktop:pawDelay` | Seconds to wait before |
| `desktop:pawFilm`, `pawFps`, `pawSound` | `mp4`, `webm`, `gif`, `webp`; `30`, `60`, or `0` for as many as the screen shows; `none`, `desktop`, `microphone`, `both` |
| `desktop:pawName` | Name of a file: `{date} {time} {app} {size} {year} {month} {day} {hour} {minute} {second}`. A `/` makes folders |
| `desktop:pawFormat`, `pawQuality` | `png`, `jpeg`, `webp`; quality of a JPEG |
| `shell:screenSnip.savePath`, `shell:screenRecord.savePath` | Where pictures and films go. The quick selector uses the first too |

No file is ever written over: the next one gets a number.

## How it works

- **Pictures** come from `grim`, all screens at the same time. An area over several screens is as sharp as the
  finest of them, and see-through where no screen is.
- **A window** is asked for by itself, so it is whole when others cover it or half of it is off the screen.
  Hyprland gives it square and bare: Pawprint cuts the round corners and draws the border and shadow. One that is
  on no screen at all has no picture, because Hyprland never draws it.
- **A panel** is cut from the screen where the shell says it is seen. What lies above it is in the picture.
- **The pointer** is only in a picture when you want it. Where Hyprland draws it into the screen itself, without
  the graphics chip's help (`cursor:no_hardware_cursors`), it is always in pictures of the screen.
- **Films** are made by `wf-recorder`, with the graphics chip if it can, else with the processor. The pointer is
  always in them. A window is filmed as its place on the screen: what is moved over it is in the film, and it is not followed.
  Several screens are filmed one by one and put together at the end, which takes a while, as GIF and WebP do.
- **A film goes on** when the program that began it is closed: a Pawprint without a window holds the recorder. What it
  records goes to `~/.cache/pawprint` first, so that a film can be held and is not lost when something breaks. If the
  recorder crashes, what there was is kept and you are told; the last seconds may be missing. If even its holder
  was killed, the next film or Den's page brings it back.
- **Words** are read by `tesseract` in all languages that are installed. Light words on dark are turned round
  first; lines keep how far they are in, and the columns of a table stay beside each other. More languages:
  `sudo pacman -S tesseract-data-deu`.
- **QR codes** are read by Pawprint. For bar codes it needs `zbar`.

Programs it can use: `grim`, `wl-clipboard`, `wf-recorder`, `ffmpeg`, `tesseract`, `zbar`, `libpulse`, `libnotify`.
What is missing is said when it is needed.

## For developers

`apps/crates/paw-core` does everything that needs no window, `apps/pawprint` is the windows, made with Rt.
Den's page is `shots` in `apps/mirai`, the shell's side is `shell/core/Paw.qml`.

While something is made, it is written down in `$XDG_RUNTIME_DIR/pawprint`: `film.json` for a film (`since`, `held`
and `at` in milliseconds, `paused`, `finishing`, `done` from 0 to 1, `keeper`), `wait.json` for a countdown
(`until`). Taking `wait.json` away calls it off. `qs ipc call seen places` is what the shell shows of its panels.

The windows are QML in `apps/pawprint/qml`, with Den's own pieces from `apps/mirai/qml` as `../den`: one file each, mapped by
`build.rs`. A mark is drawn once, by `paint.rs`: as a small picture, a tile, that lies on the large one. The window shows the
tiles from files in memory (`$XDG_RUNTIME_DIR/pawprint/w-PID`), the file is made of the same ones. `Studio.qml` is the hand that draws, on the
desk and in the editor; `sheet.rs` has the marks and every step. The layers come from `layer-shell-qt`. Without it they are windows that fill the screens.

    cargo test --manifest-path apps/Cargo.toml -p paw-core -p pawprint
    python3 -I apps/pawprint/tests/window.py apps/target/debug/pawprint build/t-paw   # as a person would, without a screen
    python3 -I apps/pawprint/tests/look.py apps/target/debug/pawprint build/t-look    # pictures of every window: look at them
    apps/pawprint/tests/real.sh apps/target/release/pawprint build/t-real             # real layers, mouse and recorder, and how fast it is there
    tests/pawprint.sh build/paw            # pictures, words and films in an invisible Hyprland with two screens
    tests/pawprint-shell.sh build/paw-sh   # the island and the quick selector with it
    python3 -I apps/mirai/tests/window.py apps/target/debug/mirai-den build/t-shots shots

Neither opens a real screen, microphone or speaker. Without `PAWPRINT=PROGRAM` they build and use `paw`, the engine
as a program without windows (`apps/crates/paw-core/examples`).
