# About Mirai

| <img src="../themes/furarchy-vortex/logo.png" width="120" alt="The fox tail of Furarchy"> | <img src="../themes/mirai/logo.png" width="120" alt="The sunrise over two peaks of Mirai"> |
| :---: | :---: |
| **Furarchy**, where it began | **Mirai**, what it became |

Mirai (未来) means *future*. It is a desktop environment of its own, built around Hyprland,
for a time when people and AI agents share a computer.

`den about` tells the short version in a terminal. The new Den has it as a page.

![The About page of the new Den: the emblems of Furarchy and Mirai with a line of light between them, the story in five cards, and who makes it](about.webp)

## It began as Furarchy

Furarchy was a desktop for Arch Linux. It went through several forms, one of them around KDE Plasma, with changed
versions of [KWin](https://github.com/CyrixJD115/furarchy-kwin) and [SDDM](https://github.com/CyrixJD115/furarchy-sddm).
On Hyprland it grew: panels to build yourself, one place for every setting,
apps, and tools for AI agents. That was no longer the same project, so it got a name that says where it is going.

Furarchy is still here:

- **As a theme.** The fox tail, cyan on deep navy, with three wallpapers of its own. It is the dev's
  favourite. Wear it with `den theme furarchy`, and go back with `den theme mirai`.
- **In the folders.** Your settings stay in `~/.config/furarchy`, so nothing was lost with the new name.

![The Furarchy theme's first wallpaper: a fox on a cyan orbital grid](../themes/furarchy-vortex/backgrounds/01-orbit.webp)

## More than Hyprland

Hyprland is the compositor: it places the windows, draws them and moves them. Mirai is what makes a desktop of it.

| | |
| --- | --- |
| **The shell** | [Panels](PANELS.md), the island, the launcher, sidebars, [widgets](WIDGETS.md) and the lock screen |
| **Den** | Every setting of the desktop and of Hyprland, in one app and one command, with undo |
| **Apps** | [Fyzen Explorer](https://github.com/CyrixJD115/Fyzen-Explorer) for files, [Skulk](SKULK.md) for your connections, [Pawprint](PAWPRINT.md) for pictures and films of the screen, Lupus Guard for two-factor codes |
| **Window effects** | Plugins for Hyprland, such as the vortex that windows come out of |
| **One look** | A [theme](../themes/README.md) dresses all of it at once, down to the terminal and [fastfetch](THEMING.md#fastfetch) |

## Made with agents in mind

On most desktops an agent has to guess: read files, take pictures, press keys. Here it gets
[tools made for it](AGENTS.md). It can see what is open, change a setting, build a widget or make a theme.
You decide what it may do. What it changes through Den is in the history, and you can take it back.

None of it is needed. Without any AI, everything works the same.

## Rust, QML and Rt

The apps and everything behind them are written in Rust, the shell in QML. Between the two there is usually a
layer of C++. **[Rt](https://github.com/CyrixJD115/Rt)** takes that away. It is a framework by the same author:
you write Rust and QML, and it puts the real Qt Quick engine between them. Save a QML file, and the open window follows.

Rt is an alpha too, and has just had a large update:

- **Work in the background,** with progress, and a way to cancel it
- **Lists that change row by row,** so a long one stays smooth
- **`cargo rt`** starts a project, checks your tools and packages the finished app
- **Four examples,** from a notes app to a log viewer, and tests on five versions of Qt, from 6.8 to 6.12

[Mirai Den](../apps/mirai) is the first app of the desktop made with Rt. The window from before stays beside it as
Mirai Den Legacy, until the new one can do everything. The other apps are to follow, one at a time.

## Who makes it

- **[CyrixJD115](https://github.com/CyrixJD115)** is the mind behind it: the ideas, the look, and where it goes.
- **Claude**, by Anthropic, and **ChatGPT**, by OpenAI and mostly Astra, did much of the design and wrote most of the code.

So Mirai is not only made for working with agents. It is made by working with them.

It also stands on the work of others. The shell builds on
[illogical-impulse](https://github.com/end-4/dots-hyprland) by end-4, and [Quickshell](https://quickshell.org) draws
it. [Hyprland](https://hyprland.org) and [Qt](https://www.qt.io) are underneath.

## Still an alpha

This is the beginning. Some of it is in use every day, some is new, and much more is planned: see the
[roadmap](ROADMAP.md). Things will change, and some will break. If you try it, keep your backups, and
[say what you find](https://github.com/CyrixJD115/Mirai-Hypr/issues).
