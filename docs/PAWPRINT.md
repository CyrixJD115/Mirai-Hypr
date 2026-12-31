# Pawprint

Pictures and films of the screen, and the words and codes in them. It takes an area, a window by itself, a
panel, a screen or all of them. Everything happens on this computer.

    ./install.sh --apps-only     # from the Mirai-Hypr root on Arch Linux
    pawprint                     # choose what to take

**Super+Shift+R** begins a film and ends it. A desktop from before Pawprint made films has that on "Restart the
shell": **Den → Screenshots** offers the new shortcut, says what it replaces, and moves the restart to
**Super+Ctrl+Shift+R** when you add it. The other shortcuts are there too, one press each.

**Print** and **Super+Shift+S** still copy an area at once, without a window. The right mouse button hands the
cut-out to Pawprint.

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

    cargo test --manifest-path apps/Cargo.toml -p paw-core
    tests/pawprint.sh build/paw            # pictures, words and films in an invisible Hyprland with two screens
    tests/pawprint-shell.sh build/paw-sh   # the island and the quick selector with it
    python3 -I apps/mirai/tests/window.py apps/target/debug/mirai-den build/t-shots shots

Neither opens a real screen, microphone or speaker. Without `PAWPRINT=PROGRAM` they build and use `paw`, the engine
as a program without windows (`apps/crates/paw-core/examples`).
