<p align="center"><img src="shell/assets/mirai-mark.svg" width="104" alt="Mirai sunrise over twin peaks"></p>

<h1 align="center">Mirai-Hypr</h1>

<p align="center">
Mirai (未来, “future”) is a holographic desktop environment built around Hyprland, for Arch Linux.<br>
One theme for everything, panels you build yourself, and an undo for every change.
</p>

<p align="center">
<a href="#about-mirai">About</a> ·
<a href="#install">Install</a> ·
<a href="docs/DESKTOP.md">Using it</a> ·
<a href="themes/README.md">Themes</a> ·
<a href="docs/DEVELOPING.md">Contributing</a> ·
<a href="docs/ROADMAP.md">Roadmap</a>
</p>

![The desktop with Fyzen Explorer, a terminal, a map of the workspaces and a timeline above, and a dock with racks and meters below](docs/desktop.webp)

## About Mirai

| <img src="themes/furarchy-vortex/logo.png" width="96" alt="The fox tail of Furarchy"> | <img src="themes/mirai/logo.png" width="96" alt="The sunrise over two peaks of Mirai"> |
| :---: | :---: |
| **Furarchy**, where it began | **Mirai**, what it became |

This project began as **Furarchy**, and grew into something larger. Mirai is more than a look for Hyprland:
it is a desktop environment of its own, for a time when people and AI agents share a computer. Hyprland draws
the windows. The panels, the settings and the apps around them are made here, in Rust and QML.
**[Rt](https://github.com/CyrixJD115/Rt)**, a framework made along with it, gives Rust apps a Qt Quick interface
without any C++.

It is the idea of [CyrixJD115](https://github.com/CyrixJD115), and largely designed and written by AI: Claude, and
ChatGPT, mostly Astra. Furarchy lives on as a theme, the dev's favourite.
**It is still an alpha**, with much more to come. [The whole story](docs/ABOUT.md)

## Install

For **existing Arch Linux installations only**. Run this as your regular user:

```sh
curl -fsSL https://raw.githubusercontent.com/CyrixJD115/Mirai-Hypr/main/get.sh | bash
```

You choose what to install and see the whole plan before anything changes. What it replaces is backed up,
and **Restore** brings it back. Run the same line again to update.

If packages are missing, it offers to install them with `pacman -Syu --needed`. **That upgrades the whole system**,
and pacman asks once more. Arch derivatives and live media are not supported. The [install guide](docs/INSTALL.md)
covers all options, backups, and moving from a setup of your own. You can also read [the script](get.sh) first, or
clone this repository and run `./install.sh`.

## What you get

| | |
| --- | --- |
| **[Panels](docs/DESKTOP.md#panels)** | Any number, on any edge and screen, edited in place with the mouse, the keys or a controller |
| **[Themes](themes/README.md)** | Eight, each with wallpapers and effects, and a studio for your own |
| **Den** | Every setting of the desktop and Hyprland in one app and one command, with a history |
| **[Island](docs/DESKTOP.md#island-and-right-sidebar)** | Music, timers, search, image search and song recognition in one place |
| **[Widgets](docs/WIDGETS.md)** | On the desktop, in panels and over games |
| **[Gaming](docs/GAMING.md)** | Game mode, power profiles, frame limits and readings |
| **[Agents](#talk-to-your-desktop)** | Claude Code, Codex, ZCode, opencode and local models can work on the desktop, with the permissions you give |

And five apps that follow the theme:

| App | |
| --- | --- |
| **[Fyzen Explorer](https://github.com/CyrixJD115/Fyzen-Explorer)** | Files in stacks, lists, grids or server racks, with a terminal and an admin mode |
| **[Mirai Den](docs/NEW-DEN.md)** | The control centre |
| **[Skulk](docs/SKULK.md)** | Your connections on a globe that zooms down to the streets |
| **[Pawprint](docs/PAWPRINT.md)** | Pictures and films of the screen: marks them up, frames them, and reads the words in them |
| **Lupus Guard** | Two-factor codes |

## Panels of your own

![Editing the dock: a drawer with parts on the left, and the options of the racks beside them](docs/panels.webp)

Right-click a panel and choose **Edit panels**. Drag parts in, along and between panels, and search for any
setting by name. Each copy of a part has its own options.

- **Parts:** apps, workspaces, live window pictures, meters, a timeline of the day, any widget, and drawers with
  panels inside them. Or build one from pieces, without code, and share it.
- **Shapes:** floating, islands, notch, wave, arch, orbit and more. Panels that meet in a corner become one frame.
- **By themselves:** rules change a panel on battery or in fullscreen, and profiles switch whole arrangements.
- **Dropping:** a file, folder or app dropped on a panel stays there as a button.

## Talk to your desktop

Do you use Claude Code, Codex, ZCode or opencode? One command gives all of them the desktop and a guide to it:

```sh
den agent connect
```

Or let an agent do it. Paste this into one that has a terminal:

```text
Set yourself up for my Mirai desktop. Run `den agent list`, then `den agent connect` with your name from
that list. Read the guide it names. Then tell me in a few lines what you can do here, and ask me before
you change anything.
```

After a restart it can do things like *"put a slim panel on the left with CPU and memory"*. Its changes through Den
are in the history and can be undone, and Den asks you before the risky ones. The [agent guide](docs/AGENTS.md) covers
trust, local models, planned tasks and other agents. None of this is needed: Mirai works the same without AI.

## Themes

| Mirai · First Light | Furarchy · Orbit |
| :--- | :--- |
| [![Coastal railway beneath a coral sunrise](themes/mirai/backgrounds/01-first-light.webp)](themes/mirai/) | [![Furarchy fox on a cyan orbital grid](themes/furarchy-vortex/backgrounds/01-orbit.webp)](themes/furarchy-vortex/) |

Mirai, Furarchy, Aurora, Ember, Midnight, Navy, Synth and Twilight have three wallpapers each. Press **Super+W** to
choose one. **Theme Studio** makes new ones, from a picture or [with an AI of your choice](themes/README.md).

![The theme picker with all eight themes](docs/theme-picker.png)

## First keys

| Keys | | Keys | |
| --- | --- | --- | --- |
| **Super+Space** | Launcher | **Super+W** | Themes and wallpapers |
| **Super+,** | Den | **Super+C** | Quick controls and notifications |
| **Super+E** | Files | **Super+A** | Left sidebar |
| **Super+Return** | Terminal | **Super+Tab** | Workspaces |
| **Super+.** | Island | **Super+/** | All shortcuts |
| **Print** | Take an area, a window or a panel | **Super+Shift+R** | Record it, and end the film |

Change them in **Den → Shortcuts**. An existing Hyprland setup keeps its own.

Everything also works in a terminal:

```sh
den search blur          # find a setting
den theme synth          # change the theme
den fetch                # fastfetch, with the theme's logo in letters
den panel list           # panels and their parts
den undo                 # take the last change back
den about                # where all this comes from
```

## Guides

| For using it | For building on it |
| --- | --- |
| [About Mirai](docs/ABOUT.md) | [What is planned](docs/ROADMAP.md) |
| [Install, update and restore](docs/INSTALL.md) | [Working on Mirai](docs/DEVELOPING.md): layout, tests, plugins |
| [Panels, island, sound and performance](docs/DESKTOP.md) | [How panels work](docs/PANELS.md) |
| [Themes](themes/README.md) | [Theme rendering](docs/THEMING.md) |
| [Codex, Claude and ZCode usage](docs/AI-USAGE.md) | [Widgets](docs/WIDGETS.md) |
| [Agents on the desktop](docs/AGENTS.md) | [Contributor rules](AGENTS.md) |

## Credits

The shell builds on [illogical-impulse](https://github.com/end-4/dots-hyprland) by end-4, so `shell/` is
[GPL-3](shell/LICENSE). [Quickshell](https://quickshell.org) draws it, and [Rt](https://github.com/CyrixJD115/Rt)
joins Rust and QML in Mirai Den.
