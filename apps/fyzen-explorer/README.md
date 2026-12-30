# Fyzen Explorer

Fyzen Explorer is an English-language Linux file manager. It runs on its own or
follows the Mirai desktop through Den. Start with **Ctrl+K** to find a command
or tab, **Ctrl+,** for settings, or **F1** to edit keyboard shortcuts.

## Build and open

The complete application lives in the `apps/fyzen-explorer` Cargo crate, including its QML, shaders, icon, fonts and tests. From the Mirai-Hypr root, run

```sh
cargo build --locked --release --manifest-path apps/Cargo.toml -p fyzen-explorer
./apps/target/release/fyzen-explorer .
```

Pass any number of local directories, files or `file://` URLs. Files in the
same folder are selected together. The special locations are `trash:` and
`recent:`. Use `--` before a filename that begins with a dash.

```sh
./apps/target/release/fyzen-explorer --view list ~/Downloads ~/Pictures
./apps/target/release/fyzen-explorer --select ~/Downloads
./apps/target/release/fyzen-explorer --properties ~/Pictures
./apps/target/release/fyzen-explorer --settings
./apps/target/release/fyzen-explorer --no-dbus --view grid .
./apps/target/release/fyzen-explorer --cyberkde .
```

The crate also builds on its own. Copy the entire `apps/fyzen-explorer`
directory outside the workspace, or unpack the Cargo source archive. From
that standalone source directory, run

```sh
cargo build --release
./target/release/fyzen-explorer .
```

To add just Fyzen Explorer to the desktop launcher, run `./install.sh` in
the crate directory. This script uses Cargo and jq to locate the build.
The prebuilt Linux package includes the same installer. Extract it and run
`./install.sh --binary ./fyzen-explorer` to skip the build.

Both methods install the binary in `~/.local/bin` and the launcher and icon
under `$XDG_DATA_HOME` (normally `~/.local/share`). The suite installer
From the Mirai-Hypr root on Arch Linux, `./install.sh --apps-only` installs
the full suite. See [the desktop installer](../../docs/INSTALL.md). The default install
leaves existing file associations alone.

### Use Fyzen by default in Hyprland

From this crate or the extracted binary package, choose one command.

```sh
./install.sh --hyprland-default
./install.sh --hyprland-default --binary ./fyzen-explorer
```

This option requires `kwriteconfig6`, `update-desktop-database` and a systemd
user session with `hyprland-session.target`. It sets `inode/directory` in
`$XDG_CONFIG_HOME/hyprland-mimeapps.list` (normally under `~/.config`).
Other desktops keep their own folder handlers. File associations and file
picker dialogs are separate from this setting.

Den's **Super+E** shortcut starts a separate Fyzen Home window with every
press. It falls back to `xdg-open "$HOME"` when Fyzen is unavailable. For a
custom binding, use `fyzen-explorer --no-dbus "$HOME"`. **Ctrl+N** opens the
current folder in its own window. Ordinary folder opens still use the shared
D-Bus instance. The desktop entry ID for pins is `org.furarchy.FyzenExplorer`.

The user unit `fyzen-filemanager.service` starts and stops with Hyprland.
It listens for “Show in Folder” and properties requests on the user bus
without opening a window at login. If another file manager already owns
`org.freedesktop.FileManager1`, the helper waits for that process to exit.
The bus name is shared if multiple desktops run concurrently on one user bus.

To check the folder handler in Hyprland, run `xdg-mime query default inode/directory`.
To remove the override and fall back to the shared default, close any Fyzen
windows after transfers finish and run

```sh
systemctl --user disable --now fyzen-filemanager.service
kwriteconfig6 --file "${XDG_CONFIG_HOME:-$HOME/.config}/hyprland-mimeapps.list" \
  --group 'Default Applications' --key inode/directory --delete
```

### File dialogs in Hyprland

Fyzen can also handle file and folder requests through the desktop portal.
This is independent of the folder association and works without Den. To opt
in from this directory or the extracted release, run

```sh
./install.sh --hyprland-portal
# For a prebuilt release use the following command instead.
./install.sh --hyprland-portal --binary ./fyzen-explorer
```

The installer registers a D-Bus activated backend and writes
`~/.config/xdg-desktop-portal/hyprland-portals.conf`. It copies the existing
portal preferences and changes only `org.freedesktop.impl.portal.FileChooser`.
Your general `portals.conf` and other desktops' choices stay in place.
This uses per-user backend discovery, tested with xdg-desktop-portal 1.22.2.

For a writable, regular `~/.config/hypr/hyprland.lua`, the installer adds an
include for a floating picker window and sets `GTK_USE_PORTAL=1` and
`PLASMA_INTEGRATION_USE_PORTAL=1` for Hyprland-launched clients. For a
custom Lua configuration, source the printed `clients.lua` path yourself.
The second setting works with the KDE Qt platform theme. Firefox 162 and
GTK 4 used the portal by default in testing. Apps with private file pickers
may ignore desktop portals.

Log into Hyprland again, or restart `xdg-desktop-portal.service` in the user
session once any active sharing sessions and file dialogs have ended. Existing
applications may need a restart to inherit environment changes. To undo the
integration, run `./portal.sh remove` and log in again.

The picker supports open, save, multiple files, folder selection, batch
destinations, app-defined file filters and **Options**. Use **Ctrl+L** for
an exact path, **Ctrl+F** to filter the folder, **Ctrl+H** for hidden files,
**Ctrl+Shift+N** for a new folder, and **Ctrl+Enter** to confirm. Use
**Ctrl+click**, **Shift+click** or **Ctrl+A** when the caller allows multiple
items. Save requests return paths to the caller. The caller writes the files.

### Build requirements

The build uses Rust 1.90 or newer, a C++17 compiler, pkg-config,
libvterm 0.3 or newer, Qt 6.7 or newer, and the development tools
`qmake6`, `moc`, `rcc` and `qmlcachegen`.
On Arch the Qt packages include `qt6-base`, `qt6-declarative`,
`qt6-multimedia`, `qt6-svg` and `qt6-wayland`. Install `libvterm` too.
The build was tested with Qt 6.12.1. When available at build time,
`KF6WindowSystem` (Arch package `kwindowsystem`) links dialogs to their
calling windows using XDG Foreign on Wayland.
The executable embeds the QML sources and compiled Qt bytecode, fonts, English
catalog, shortcut definitions, standard palettes and the shell’s hologram
shader. It runs outside the checkout with libvterm, the system Qt libraries, platform
plugins and QML modules installed. These include Qt Quick, Shapes, Effects,
Controls Basic, Dialogs and Multimedia. Python is only used by tests.

## Working with files

| Task | Default controls |
| --- | --- |
| Find a command, open tab or terminal session | Ctrl+K |
| Settings, edit shortcuts | Ctrl+comma, F1 |
| Stacks, list, grid, racks | Ctrl+1, Ctrl+2, Ctrl+3, Ctrl+4 |
| Explore a stack or a rack | Arrow keys, Tab, Enter, Escape |
| Change location, filter current view, search recursively | Ctrl+L, Ctrl+I, Ctrl+F |
| Open tab, new window, split pane | Ctrl+T, Ctrl+N, F3 |
| Reopen a closed tab, focus the other pane | Ctrl+Shift+T, Ctrl+F3 |
| Copy or move to the opposite pane | Shift+F5, Shift+F6 |
| Toggle built-in terminal, maximize or restore it | F4, Ctrl+Shift+F4 |
| Open external terminal | Shift+F4 |
| Places, details | F9, F11 |
| Preview, properties | Space, Alt+Enter |
| Select by glob or regular expression | Ctrl+S |
| Rename one or several selected items | F2 |
| Select several items | Drag around them, Ctrl+drag to add |
| Show hidden files, group types | Ctrl+H, Ctrl+G |
| Trash, permanently delete, undo a supported operation | Delete, Shift+Delete, Ctrl+Z |
| Turn admin mode on or off | Ctrl+Alt+A |

The queue shows progress, conflicts and cancellation controls. Closing a
window with active operations keeps it open so a transfer can be finished or
cancelled. Undo history belongs to the current process. Permanent deletion
and emptying Trash require confirmation and cannot be undone. Fyzen Explorer
refuses to turn a failed Trash request into permanent deletion.

Start a drag beside a file to draw a selection around several. In a list,
anywhere right of the name will do. Hold the pointer past the top or bottom
edge to scroll. Dragging a file by its icon or name, or any selected row, moves
the files instead. In Stacks, open a type group to select the files inside.

**F2** edits a single name where it is shown. **Enter** or a click elsewhere
keeps the new name and **Esc** discards it. Several selected items open the
batch rename dialog. The **✕** in the top right corner closes the window.

Drag the split divider to resize the panes. Double-click to recenter it.
Right-click a tab to duplicate it, copy its location or reopen a closed tab.
Fyzen keeps the last 15 closed tabs in memory, including both folders,
view modes, selections and the active side. Use the wheel to scroll a
crowded tab strip.

Click the current folder or empty space in the address bar to edit the full
path. Click a parent folder to go there. When a path is too long, **…** on
the left lists its parent folders. Middle-click a breadcrumb to open it in
a tab. Right-click it for a new window, a terminal or its path. Mouse Back
and Forward buttons navigate the pane under the pointer.

Click the magnifying glass or press **Ctrl+F** to search beside the path.
Typing filters the current folder. Press **Enter** to search subfolders, or
use the funnel to refine the search. **Esc** or **×** closes the search.

The view button shows the current layout. Open it to switch between Stacks,
List, Grid and Racks. In Stacks, the adjacent **Group by type** button groups files
by type. The **⋮** menu contains Split view, Show in groups, Places and
Details. With a tall terminal, the Details panel scrolls independently so
you can reach tags, comments and the preview.

**Racks** shows the folder as a server hall, seen from above its middle aisle.
Every item is a rack, and what it shows is real:

- A folder has a slot for each item inside, folders first and as wide as the
  item is big. A file grows with its size, and its lights are its own bytes,
  read at even steps from its beginning to its end.
- Point at a rack, however far away, and it comes closer. The slots of a
  folder slide out under the pointer. Click one to open that folder or preview
  that file, drag it out, drop files on it, or right-click it for a menu.
- On a file, each light reads out its place in the file, its four bytes and
  the text around them.
- **Double click** anywhere on a rack opens the rack itself.
- The wheel flies along the aisle and the arrow keys walk through it: **↑**
  leads further away. **Tab** goes through the slots of the chosen rack,
  **Enter** opens one, **Space** previews it and **Esc** goes back.

**Show in groups** paints the names of the groups on the floor. Everything else
works as in the other views, from dragging a selection to **F2**. Racks on
network drives stay dark, since Fyzen does not read inside them.

### Files that come and go

Fyzen follows a folder while it changes, whoever changes it. A new file or
folder is written on screen block by block while its name decodes, and the
others make room for it. A deleted one breaks up where it stood before they
close the gap. During a long copy or permanent deletion inside Fyzen, the item
on screen is as complete as the operation: a folder at 60% is 60% there.
Renamed files just move to their new place. Subtle motion and Hologram off
use a short fade, and motion off shows the result at once.

Right-click a file, folder or empty space and choose **Customize menu…**.
Each has an independent layout. Use **F2** to rename an action, **Space** to
show or hide it, and **Ctrl+Up** or **Ctrl+Down** to move it. Choose **Save**
to keep changes. **Settings → Edit menus** also lets you reset a menu.
Availability, permissions and confirmation prompts still apply to renamed
actions. Individual service commands come from the desktop.

### Files of root and of other owners

A backup, a container or a command run with `sudo` can leave files that you may
not change, even inside a folder of your own. When something is refused, Fyzen
says so and offers three ways on.

- **Do it as administrator** repeats only the refused part as root.
- **Take ownership…** makes the files yours, with everything inside and the
  right to read and change them if you leave those boxes ticked. It first counts
  whose files they are. **Ctrl+Z** gives them back while the helper runs. It is also under
  **Administrator** in the context menu and in the properties.
- **Admin mode** shows and changes everything as root until you leave it. Press
  **Ctrl+Alt+A** or **Admin** in the header. The pane turns to the warning
  colour for as long as it is on.

The window itself never runs as root. `pkexec` asks for your password through
the desktop's polkit agent, and starts Fyzen a second time as a helper without a
window that only knows file operations. It ends with the window or with admin
mode. After a single task it stays ready for five minutes, shown as **Admin
ready**, so that the next one needs no password.

What root creates or copies belongs to the owner of the folder it is put in, and
what it deletes goes to your trash. Fyzen does not change the owner of system
folders such as `/etc` and `/usr`, or of another account's home. Files are still
opened by your own programs with your own rights, and there are no thumbnails of
pictures you may not read. A folder that is closed to you is not watched for
changes, so press **F5** there.

## Archives

Install `bsdtar` from libarchive. Right-click a selection and use
**Compress → ZIP here** for a quick copy, or **Create archive…** to choose a
name, destination and format. Supported output formats are ZIP, 7z, tar,
tar.gz, tar.xz and tar.zst. Compressed formats offer **Fast**, **Balanced**
and **Smallest**. The transfer queue tracks the job.

Double-click an archive or press **Space** to inspect it. Filter the listing
by name or path. The preview is read-only and shows up to 2,000 entries or
2 MiB of listing output, with a 20-second timeout. Filtering only changes
the preview. Extraction includes all entries. There is no password prompt.

Right-click to extract here, create a new folder per archive, or choose a
destination. Name conflicts get numbered copies. Fyzen checks the staged
tree for special files and unsafe or broken symbolic links before moving
entries into place.

## Built-in terminal

**F4** starts an interactive shell in the active local directory. The terminal
uses Linux pseudoterminals and libvterm. It runs the executable in `$SHELL`
or falls back to `/bin/sh`. Hiding the panel leaves the session running.
Changing folders leaves shell input alone. Use **+ New Here** to start another
session in the new folder, and switch sessions with the arrows or **Ctrl+K**
from the file view. Drag the top edge to change the panel height. Double-click
it or click **↕** to fill the work area or restore the previous height.
Hover over **↕** to see the action and your current shortcut.

The menus have both terminals. **Open terminal here**, or **Shift+F4**, opens
the one chosen in Den, then `$TERMINAL`, then the first one it finds installed.
**Open built-in terminal** opens the folder in Fyzen's own panel.

While the shell has focus, regular file shortcuts go to the terminal.
Use **Ctrl+Shift+C** and **Ctrl+Shift+V** for the clipboard,
**Shift+PageUp** and **Shift+PageDown** for scrollback, and **Ctrl+Shift+K**
to clear the display and history. Each session keeps up to 2,000 scrollback
lines. Ending a session can interrupt its jobs. Fyzen asks for confirmation
when it detects a running job during window close. Detached sessions are
independent of the window.

## Appearance

Open **Settings** in Fyzen or run `fyzen-explorer --settings`. Choose full,
subtle or disabled motion and adjust the speed from 0.5× to 2×. Preview
Unfold, Sweep, Scan or Fade with **Preview**. The same motion controls apply
to popups, view changes, pane transitions and the terminal. Drag a popup by
its title and double-click the title to recenter it.

Hyprland handles window opening and closing, including new windows launched
with **Super+E** or **Ctrl+N**. Fyzen draws the full window on its first
frame. On other desktops Fyzen runs its own reveal. This works with or
without Den.

In Den, open **Extras → Fyzen Explorer** or run `den open "Fyzen Explorer"`.
The page shows the installed version, opens the app or its settings, and
controls the palette, animations, starting view, terminal text size, Places,
Details, scroll speed, file and folder colors and thumbnails.
Use `den search fyzen explorer` to see the CLI keys.

### Icons and scrolling

Choose **Settings → Icons & scrolling**, also available from **Ctrl+K**.
Pick a desktop icon theme such as Papirus-Dark. **Load theme folder…**
uses an unpacked theme containing `index.theme` in place. **Rescan** finds
new installations. **System** follows the desktop theme detected at launch.
This changes only Fyzen. File and folder icons can independently keep their
original colors or use the holographic palette. Thumbnails can use their
original colors, match the palette, or give way to icons.

Right-click a folder or a file with an extension to assign a specific themed
icon or local image. Folder choices follow the exact path. File choices
apply to the final extension, ignoring case. Use **Reset → Save** to remove
one. Assignments live in `icons.json`, separate from appearance settings.
Fyzen leaves the actual files and directories untouched.

The default wheel step moves five rows in a list or one tile row in a grid.
In Racks it flies along the aisle and stops at a row.
**Scroll speed** changes wheel and touchpad travel from 0.5× to 3× in file
views, panels, tabs and terminal history. Touchpads keep system momentum.
**Ctrl+wheel** zooms the file view independently of scroll speed.

### Shared defaults

Changes made inside Fyzen override individual defaults in
`furarchy/fyzen-explorer/appearance.json`. Click **↶** beside an option to
restore its inherited value, or **Follow Den** to restore them all. Without
Den the same button reads **Reset defaults**. Desktop-wide motion limits
still apply. Switching off motion globally or setting the app frame rate to
zero pauses animations even if Fyzen has a local speed setting.

The default mode reads Den’s `furarchy/hypr-shell.json` under the XDG config
directory and watches the active theme pack. Den and Hyprland are optional at
runtime. The explorer reads Den’s configuration and tuner data directly. Changes apply to the open window. User packs in
`furarchy/themes/<name>` take precedence. The crate includes the stock
Mirai, Furarchy, Aurora, Ember, Midnight, Navy, Synth and Twilight palettes.
New profiles default to Mirai. The original `furarchy-vortex` ID selects Furarchy.
The Mirai frame shader follows
hologram, frame weight, brightness, glow, grid and reveal settings. Software
rendering uses a simpler outlined frame. Motion settings and the Apps tuner
control in-app motion, the standalone reveal and the level of detail.

`--cyberkde` opens an independent window with the original frame design,
always-visible search field, separate view buttons and CyberKDE palette.
It can read an existing CyberKDE color configuration.
Both modes use English. Some internal model keys and component names retain
the reference spelling to support comparisons against the original.

Preferences, shortcuts, places, per-folder views and column visibility live
under `$XDG_CONFIG_HOME/furarchy/fyzen-explorer/` (normally
`~/.config/furarchy/fyzen-explorer/`). The application uses the XDG cache
directory for thumbnails.

## Linux integration

Rust handles directory reads, search, file operations, metadata and desktop
commands. The Qt adapter hosts the GUI, the item model, image providers,
filesystem watches, clipboard, D-Bus and the worker pool. This is a
user-space application and runs with the permissions of its caller. Only the
helper of admin mode, in `src/admin.rs`, runs as root.

- XDG places, bookmarks, recent documents, templates, application associations
  and supported KDE service menus use local desktop files. Opening files uses
  available helpers including `gio`, `kioclient` and `xdg-open`.
- Tags, comments and ratings use the XDG and Baloo extended attributes.
  Filesystem support is required.
- Storage discovery uses Linux mount information and `lsblk`. Device actions
  use `udisksctl` with normal desktop authorization.
- Install `bsdtar` from libarchive for ZIP, 7z, tar and archive extraction.
  Individual compressed streams use gzip, bzip2, xz or zstd. PDF and video
  thumbnails use `pdftoppm` and `ffmpegthumbnailer` or `ffmpeg`.
- A session instance uses `org.furarchy.FyzenExplorer`. Use `--no-dbus` for an
  independent window. Use `--service` to offer the standard
  `org.freedesktop.FileManager1` methods when the name is free.

Fyzen Explorer browses local and mounted filesystems. Mount network storage
before browsing it. Full KIO protocol support is outside this implementation.
The UI skips names that cannot be represented as UTF-8. The reference search
limits are 5,000 results and 4 MiB per file for content search. Regular
expressions use Rust syntax, with some differences from Python.

## Verification

From the crate directory after building the release binary, run

```sh
bin=$(bash tests/find-binary.sh)
cargo fmt -p fyzen-explorer --check
cargo clippy -p fyzen-explorer --all-targets --no-deps -- -D warnings
cargo test -p fyzen-explorer
tests/workflow.sh "$bin"
tests/theme.sh "$bin"
tests/stress.sh "$bin"
tests/motion.sh "$bin"
tests/menus.sh "$bin"
tests/selection.sh "$bin"
tests/live.sh "$bin"
tests/racks.sh "$bin"
tests/archive.sh "$bin"
tests/admin.sh "$bin"
tests/native.sh "$bin"
python3 tests/scroll.py "$bin"
tests/terminal.sh
tests/wayland.sh "$bin" "$(mktemp -d)"
tests/portal-install.sh "$bin"
tests/portal.sh "$bin" "$(mktemp -d)"
```

The offscreen tests use isolated homes. The motion test samples intermediate
frames, rapid switches and instant transitions, then checks restored settings.
The menu test uses the QtTest QML module to exercise toolbar clicks and
shortcuts while resizing the window.
The selection test drags, renames and closes with real mouse events in all
four views, and records which terminal the menu starts.
It also presses Enter in the built-in terminal and refreshes the folder with
animations on, and fails if anything on screen flashes or starts over.
The admin test needs user namespaces, an entry in `/etc/subuid` and a C compiler.
It makes a private world with its own root, a user and a stand-in for `pkexec`,
and checks who owns every file afterwards. It never asks for a password.
The live test creates, renames and deletes files from a shell behind each view
and checks every frame: only new files are written in, only deleted ones break
up, and everything ends up in its place.
The terminal test uses Qt Test, Bash and a real PTY with Linux procfs.
The archive test requires bsdtar. The icon and clipping checks use Pillow.
The scroll test uses PyQt6 for wheel events and exercises all five layouts
with a collection of 5,144 items.
The Wayland suite starts nested KWin and Hyprland inside
Bubblewrap with a private session bus. It tests the installer, desktop-specific
defaults, folder launchers and FileManager1 ownership handoff. It needs `bwrap`,
`kwin_wayland`, `Hyprland`, `hyprctl`, `gdbus`, `dbus-run-session`, `jq`, `grim`,
`kwriteconfig6`, `systemctl`, desktop-file-utils, GIO and xdg-utils.
Install `wl-copy` and `wl-paste` for the shell and external clipboard checks. Set
`FYZEN_DEN=../target/release/den` for the additional live Den CLI test.
The output directory must be empty. It receives screenshots and state logs.

The portal tests verify installation and removal under an isolated home, then
exercise the public FileChooser interface in a private Wayland session. They
also require xdg-desktop-portal, Python with PyGObject, and wl-clipboard.
They cover concurrent callers, mixed filters, option values, Unicode paths,
overwrite prompts, batch collisions, cancellation and client-initiated close.

In the full Mirai-Hypr checkout, `apps/den/tests/fyzen.sh` also clicks
through Den and Fyzen together in a private Hyprland session. Its header
lists the build commands for the test mouse and the two apps.

For comparison tests, point `FYZEN_REFERENCE` at the original
`theme-cyberkde/app/arquivos` directory. These tests require Python,
PyQt6 and Pillow.

```sh
export FYZEN_REFERENCE=/path/to/theme-cyberkde/app/arquivos
ref="$FYZEN_REFERENCE/cyberkde-arquivos.py"
cargo test -p fyzen-explorer -- --include-ignored
python3 tests/compare.py "$bin" "$ref"
python3 tests/visual.py "$bin" "$ref" "$(mktemp -d)"
```

The visual comparison uses identical fixtures in classic mode and counts
exact RGB matches across the entire window, including the clock. The test
fails below 99% per case. The Fyzen branding, English labels, font rendering and
live counters can differ. `--script` runs trusted local test code with the
application’s file access. Never use it with an untrusted script.

## Credits

Adapted from [CyberKDE DATASHARD](https://github.com/jrcn1991/theme-cyberkde/tree/5b1e174e13c03b6053a8fba0df6adba815858583/app/arquivos),
copyright © 2026 Rafael Neves, under [GPL-3.0-or-later](LICENSE). The port
reuses and modifies its QML views, English text, palette values and shortcuts.
It replaces the Python backend with Rust and Qt, adds Den integration and
adapts the window to Mirai’s holographic style. Corporation logos are
excluded. The bundled Orbitron and Rajdhani fonts retain their respective
SIL Open Font Licenses for [Orbitron](assets/fonts/OFL-Orbitron.txt) and
[Rajdhani](assets/fonts/OFL-Rajdhani.txt).
