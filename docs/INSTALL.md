# Install or upgrade Mirai-Hypr on Arch Linux

Mirai-Hypr runs on **an existing Arch Linux installation only**. Start from
a booted Arch system and a regular desktop account. The installer checks
Linux, `ID=arch`, `/etc/arch-release`, pacman and the live-media marker.
Arch derivatives, other distributions, root sessions and the Arch ISO are
unsupported. There is no disk, partition, bootloader or OS setup.

## First run

As your desktop user:

```sh
curl -fsSL https://raw.githubusercontent.com/CyrixJD115/Mirai-Hypr/main/get.sh | bash
```

[get.sh](../get.sh) checks for Arch, offers to install Git and Python when they are
missing, and keeps a clone in `~/.local/share/mirai-hypr/source` (or
`$MIRAI_SOURCE`). It then starts the installer below. Run the line again to update.
It never overwrites changes you made in that folder. Options go at the end:
`| bash -s -- --check`.

To look at everything first, clone it yourself. This needs Git and Python 3:
`sudo pacman -Syu --needed git python` performs a full system upgrade.

```sh
git clone https://github.com/CyrixJD115/Mirai-Hypr.git
cd Mirai-Hypr
./install.sh --check
./install.sh
```

![Mirai terminal menu with the sunrise mark and five workflows](installer.png)

Move with the arrow keys and press Enter, or press the key of a line.
**Everything** goes on to a checklist: missing Arch packages, optional extras,
starting with Hyprland, and telling installed AI agents about the desktop. Space
switches a line, Enter goes on. Then you see the plan, and nothing is changed until
you answer it with `y`. In a small or plain terminal the same comes as questions.
Choose **Q** to quit.

| Task | Command |
| --- | --- |
| Inspect desktop prerequisites without writing files | `./install.sh --check` |
| Everything, without the menu | `./install.sh --all` |
| Preview all of that | `./install.sh --all --dry-run` |
| Install or repair the desktop, keeping startup manual | `./install.sh --desktop` |
| Refresh an existing Den and Hyprland desktop | `./install.sh --upgrade` |
| Install the five apps and their helpers | `./install.sh --apps-only` |
| Check just the app build requirements | `./install.sh --apps-only --check` |
| Preview the latest available restore | `./install.sh --restore latest --dry-run` |
| Restore a reviewed backup | `./install.sh --restore latest` |

Flags let you make each choice directly. `--yes` accepts the selected plan,
which is required when input or output is redirected. On its own it authorizes
only the default user install. `--packages`, `--extras`, `--autostart` and
`--agents` are independent opt-ins. `--all` stands for the first three. `--dry-run` never applies a plan, even with `--yes`. `--check` exits
unsuccessfully when required packages, tools or source files are missing.

The installer follows Den's Hologram and motion preferences. Use `--no-motion`
to keep the colour without the reveal. `--plain`, `NO_COLOR`, a dumb terminal
or redirected output give plain text. Short terminals get a smaller menu.

## Packages and build

`pacman -T` checks dependencies against the local database. The installer
only offers package changes when requirements are missing. Review the exact
list before agreeing. The optional command is `sudo pacman -Syu --needed`
followed by those packages. **This upgrades the whole Arch system.** Pacman
keeps its own confirmation. See the [pacman manual](https://man.archlinux.org/man/pacman.8.en)
for dependency checks and system upgrades. If you manage packages separately,
install the missing requirements and run `--check` again. No AUR helper is used.

- The suite needs Rust and Cargo 1.90+, GCC, Make, pkgconf, Qt 6.8+ with
  Qt Quick, DBus and the shader tools, and libvterm 0.3+. Arch's `rust` package provides Cargo.
  With rustup, select a working toolchain before installing.
- Desktop mode adds Hyprland 0.57+, Quickshell 0.3+, the required QML modules,
  fonts and desktop utilities. A new starter config also needs Kitty. The
  [package lists](../installer/mirai.py) are shared by check and install.
- The extras are programs Mirai uses when they are there: sound and media
  control, brightness, Bluetooth, the colour picker, screen text, films of the screen and file search.
  `--check` lists the missing ones and does not fail because of them. Fyzen shows
  the icons of AppImages by itself. `libappimage` only helps with rare, old ones.
- Fyzen Explorer and Rt, which Mirai Den and Pawprint are made with, have repositories of their
  own. The installer fetches both, and leaves one alone that is on a branch.
- The first locked Cargo build downloads crates and can take a while. Keep
  `apps/target` for incremental rebuilds or set `CARGO_TARGET_DIR`. The installer
  reads Cargo's reported executables, so custom build paths work. In colour, one
  line shows how far it is, and the whole log is in
  `~/.local/state/mirai-hypr/build.log`.
- The shell includes sources for Vortex and Keysounds. Building these optional
  plugins also needs CMake, Hyprland headers and the libraries in each
  `plugins/*/CMakeLists.txt`. Rebuild plugins after changing Hyprland versions.
- Audio, portal, Bluetooth and network services stay under your control. The
  installer leaves the display manager, login theme, MIME defaults, file
  chooser portals and capture permissions alone. See [Fyzen](https://github.com/CyrixJD115/Fyzen-Explorer)
  and [Skulk](SKULK.md) for optional integration.

## Start and personalize

In a Hyprland session without another Mirai instance, run the launcher.

```sh
"$HOME/.local/bin/mirai-hypr"
```

It puts `~/.local/bin` on the shell's PATH and launches Quickshell against
the installed desktop. In a separate terminal, use `export PATH="$HOME/.local/bin:$PATH"`
to run `den`, `den open themes` or `fyzen-explorer` by name. Add that export
to your own shell profile if desired.

**Existing Hyprland config.** The default keeps your startup intact.
`--autostart` appends one marked [Hyprland startup hook](https://wiki.hypr.land/configuring/core/autostart/)
to `$XDG_CONFIG_HOME/hypr/hyprland.lua`. Your shortcuts and other lines
stay in place. The installer declines to edit a symlink, a legacy-only
`hyprland.conf` setup, a modified marker or a possible existing shell launch.
It checks the main file only. Check included files, session scripts and user
services for other shell launches before opting in. No running session is restarted.

**Moving from a checkout.** If Hyprland already starts `qs -p /path/to/shell`,
install with `--upgrade` and leave `--autostart` off. To switch to the managed
desktop, replace just the old launch inside your existing `hyprland.start`
callback with the following line. Log out and back in when ready.

```lua
hl.exec_cmd('"$HOME/.local/bin/mirai-hypr"')
```

To keep developing directly from the checkout, use `--apps-only` and set
`FURARCHY_SHELL` to the same absolute shell path used by `qs -p` for both
Den and Quickshell. Their paths must match for IPC. With a custom Lua config,
you can also load Den's generated settings once, after your normal settings.

```lua
local config = os.getenv("XDG_CONFIG_HOME")
if not config or config == "" then config = os.getenv("HOME") .. "/.config" end
pcall(dofile, config .. "/hypr/den.lua")
```

**No existing config.** With `--autostart` the installer creates the
[starter profile](../installer/hyprland.lua) plus the startup hook. Choose
Hyprland at your next login. It loads `den.lua` when available. Until Den
takes over shortcuts, use **Super+Return** for Kitty, **Super+Space** for
the launcher, **Super+E** for Fyzen, **Super+,** for Den and **Super+W**
for themes. **Super+Q** closes a window and **Super+Shift+M** logs out.

## Updating and rolling back

Keep the Git clone to build future releases. Review incoming changes before
running the updated installer.

```sh
git pull --ff-only
./install.sh --upgrade --dry-run
./install.sh --upgrade
```

An upgrade uses the checkout as it stands and requires an installed Den and
Hyprland. Use Desktop for a first install. The running shell can stay open
while you work. Start a new Hyprland session when ready to use every change.

| Default location | What changes |
| --- | --- |
| `~/.local/bin` | Eight executables including the Skulk helpers. Desktop mode adds `mirai-hypr`. |
| `~/.local/share/applications` and `icons/hicolor` | Six launchers and icons. The one of the old Den window is not shown in menus. |
| `~/.config/systemd/user/skulkd.service` | User unit. Existing custom copies and enablement are preserved. |
| `~/.local/share/mirai-hypr/releases` | Versioned copies of tracked shell, theme and plugin files |
| `~/.local/share/mirai-hypr/current` | Relative link to the active release |
| `~/.local/state/mirai-hypr/backups` | Private per-install backups and manifests |

The data, config and state locations follow `XDG_DATA_HOME`, `XDG_CONFIG_HOME`
and `XDG_STATE_HOME` when set. Use the same values for install, login and restore.
Personal settings, art and [custom themes](../themes/README.md) under
`~/.config/furarchy` remain separate. Apps-only mode skips the desktop
release, launcher and Hyprland startup. Keep the source checkout available
for Den's bundled packs when you only install the apps.

Mirai skips identical files. Before a change it backs up the affected files,
stages replacements beside their destinations and switches each atomically.
A failed switch rolls back the files already changed. An unchanged run
creates no new backup. Keep the backup ID printed after installation.

```sh
./install.sh --restore latest --dry-run
./install.sh --restore latest
```

Replace `latest` with a printed ID to review a particular backup. Restore
checks the profile paths, current file contents and backup copies before
writing. It refuses to overwrite later edits. Save those edits separately
and reconcile them before retrying. A first-install restore removes only
the files created by that install and restores any previous copies.

Restore covers installer-managed file contents and modes. It leaves Arch
packages, build caches, retained releases, backup directories and settings
changed in apps alone. It never grants file capabilities. After replacing
a previously enabled Skulk helper, re-enable deep capture in Skulk if needed.
