"""Guided install, in-place upgrade and recovery for an existing Arch user."""

import argparse
import os
from pathlib import Path
import platform
import re
import shlex
import shutil
import subprocess
import sys

import deploy
import payload
from terminal import Terminal, MINT, CORAL


APPS = (
    "git", "python", "rust", "gcc", "make", "pkgconf", "qt6-base>=6.8",
    "qt6-declarative>=6.8", "qt6-svg", "qt6-wayland", "qt6-multimedia", "qt6-imageformats",
    "libvterm>=0.3", "wayland", "libxkbcommon", "openssl", "hicolor-icon-theme",
    "ttf-jetbrains-mono-nerd", "ttf-material-symbols-variable", "xdg-utils",
    "grim", "slurp", "wl-clipboard",
)
DESKTOP = ("hyprland>=0.57", "quickshell>=0.3", "qt6-5compat", "kirigami",
           "syntax-highlighting", "jq", "cliphist")


def arguments():
    parser = argparse.ArgumentParser(prog="./install.sh", allow_abbrev=False,
        description="Mirai-Hypr for an existing Arch Linux installation. Run as your regular user.")
    modes = parser.add_mutually_exclusive_group()
    for flag, help_text in (
        ("desktop", "install apps, shell, themes and plugin sources (default)"),
        ("upgrade", "refresh an existing Mirai desktop in place"),
        ("apps-only", "install just the app suite and launchers"),
    ):
        modes.add_argument("--" + flag, dest="mode", action="store_const", const=flag, help=help_text)
    modes.add_argument("--restore", metavar="ID", help="restore a user backup by ID or 'latest'")
    actions = parser.add_mutually_exclusive_group()
    actions.add_argument("--check", action="store_true", help="inspect prerequisites and exit, failing if missing")
    actions.add_argument("--dry-run", action="store_true", help="print a plan without changing anything")
    parser.add_argument("--packages", action="store_true", help="offer sudo pacman -Syu --needed for missing packages")
    parser.add_argument("--autostart", action="store_true", help="add a Hyprland Lua startup hook for the next login")
    parser.add_argument("--yes", "-y", action="store_true", help="accept the selected plan, keeping pacman's prompts")
    parser.add_argument("--no-motion", action="store_true", help="skip the animated reveal")
    parser.add_argument("--plain", action="store_true", help="use plain text")
    args = parser.parse_args()
    if args.restore is not None and (not args.restore or args.autostart or args.packages or args.check):
        parser.error("--restore needs a backup ID or latest and cannot install or check packages or change startup")
    if args.mode == "apps-only" and args.autostart:
        parser.error("--autostart requires a desktop install or upgrade")
    return args


def require_arch():
    if (platform.system() != "Linux" or platform.freedesktop_os_release().get("ID") != "arch"
            or not Path("/etc/arch-release").is_file() or not shutil.which("pacman")):
        raise ValueError("Mirai-Hypr requires Arch Linux itself (ID=arch) with pacman.")
    if Path("/run/archiso").exists():
        raise ValueError("Boot your installed Arch system first. Live media are unsupported.")
    if os.geteuid() == 0:
        raise ValueError("Run ./install.sh as the desktop user without sudo.")


def missing_packages(requirements):
    proc = subprocess.run(["pacman", "-T", *requirements], text=True, stdout=subprocess.PIPE)
    lines = proc.stdout.splitlines()
    if proc.returncode == 0 and not lines:
        return []
    if proc.returncode != 127 or not lines or not set(lines).issubset(requirements):
        raise ValueError("Could not query the local package database with pacman -T.")
    return sorted({name.split(">=")[0] for name in lines})


def toolchain(desktop):
    tools = ["cargo", "rustc", "qmake6", "pkg-config", "g++"]
    if desktop:
        tools.extend(["git", "Hyprland", "qs"])
    missing = [name for name in tools if not shutil.which(name)]
    if missing:
        raise ValueError("Missing from PATH: " + ", ".join(missing))
    for tool in ("rustc", "cargo"):
        version = subprocess.check_output([tool, "--version"], text=True, env=dict(os.environ, RUSTUP_AUTO_INSTALL="0"))
        match = re.match(tool + r" (\d+)\.(\d+)", version)
        if not match or tuple(map(int, match.groups())) < (1, 90):
            raise ValueError("Select Rust and Cargo 1.90 or newer before building.")
    subprocess.run(["pkg-config", "--print-errors", "--exists",
                    "Qt6Quick >= 6.8", "Qt6DBus >= 6.8", "vterm >= 0.3"], check=True)


def approved(args, ui, question):
    if args.dry_run or args.check:
        return False
    if args.yes:
        return True
    if not ui.interactive:
        raise ValueError("Review with --dry-run, then use --yes to apply without a terminal.")
    if ui.confirm(question):
        return True
    print("  Cancelled. No changes made.")
    return False


def run():
    args = arguments()
    require_arch()
    paths = payload.destinations()
    state = payload.xdg("STATE", ".local/state") / "mirai-hypr"
    backups = state / "backups"
    ui = Terminal(args, payload.xdg("CONFIG", ".config") / "furarchy/hypr-shell.json")
    if not ui.color:
        os.environ["CARGO_TERM_COLOR"] = "never"
    ui.banner()
    guided = ui.interactive and not (args.mode or args.restore or args.dry_run or args.check or args.packages or args.autostart)
    if guided:
        choice = ui.choose()
        if choice == "q":
            return
        args.mode = {"2": "upgrade", "3": "apps-only"}.get(choice, "desktop")
        args.check = choice == "4"
        if choice == "5":
            args.restore = "latest"

    if args.restore:
        name, keys = deploy.restore(paths, backups, args.restore)
        ui.heading("Restore user files")
        ui.row("Backup", name)
        for key in keys:
            ui.row("Revert", str(paths[key]))
        ui.row("Packages", "Leave system packages as they are")
        if approved(args, ui, "Restore these files?"):
            with deploy.locked(state):
                deploy.restore(paths, backups, name, apply=True)
            ui.heading("Restored")
        return

    mode = args.mode or "desktop"
    desktop = mode != "apps-only"
    config = paths["hyprland.lua"]
    if mode == "upgrade" and (not paths["den"].is_file() or not shutil.which("Hyprland")):
        raise ValueError("Upgrade needs an existing Den and Hyprland. Choose Desktop for the first install.")

    ui.heading(f"{mode.replace('-', ' ')}  /  {'check' if args.check else 'plan'}")
    ui.row("Platform", "Arch Linux   /   " + platform.machine(), MINT)
    ui.row("Apps", "Den, Fyzen Explorer, Lupus Guard, Pawprint, Skulk")
    ui.row("Executables", str(paths["den"].parent))
    ui.row("Launchers", str(paths["den.desktop"].parent))
    ui.row("User unit", str(paths["skulkd.service"]) + " (keep enablement)")
    existing_hook = False
    startup_warning = None
    if desktop:
        ui.row("Desktop", str(paths["current"]))
        ui.row("Includes", "Quickshell, built-in themes and plugin sources")
        try:
            startup = payload.startup(config)
            existing_hook = config.exists() and config.read_bytes() == startup.content
        except (OSError, ValueError) as error:
            if args.autostart:
                raise
            startup_warning = str(error)
            ui.row("Manual", startup_warning, CORAL)
        if guided and not args.check and mode == "desktop" and not existing_hook and not startup_warning:
            action = "Append startup to" if config.exists() else "Create a starter profile at"
            args.autostart = ui.confirm(f"{action} {config}?")
        if args.autostart and not existing_hook:
            ui.row("Startup", ("Append hook in " if config.exists() else "Create starter at ") + str(config))
        else:
            ui.row("Startup", "Keep existing Mirai hook" if existing_hook else "Keep Hyprland settings as they are")
    ui.row("Backups", str(backups))

    keys = list(paths)
    if not desktop:
        keys.remove("current")
        keys.remove("mirai-hypr")
    if not args.autostart:
        keys.remove("hyprland.lua")
    expected = deploy.snapshot(paths, keys)
    files = payload.launchers(paths)
    requirements = APPS + (DESKTOP if desktop else ())
    if expected["skulkd.service"] not in (None, files["skulkd.service"].signature):
        ui.row("Preserve", "Existing custom skulkd.service", MINT)
        del files["skulkd.service"]
    if args.autostart:
        # Take a fresh copy after snapshotting so edits while answering are preserved.
        startup = payload.startup(config)
        if not config.exists():
            requirements += ("kitty",)

    ui.heading("Preflight")
    missing = missing_packages(requirements)
    if missing:
        ui.row("Missing", " ".join(missing), CORAL)
        command = ["sudo", "pacman", "-Syu", "--needed", *missing]
        ui.row("Full upgrade", shlex.join(command))
        if guided and not args.check:
            args.packages = ui.confirm("Include this full Arch system upgrade in the plan?")
        if not args.packages or args.check:
            ui.row("Packages", "Manual. Recheck after installing the missing dependencies.")
            if args.dry_run:
                return
            raise ValueError("Missing dependencies. Use --packages to opt in to the full system upgrade.")
        ui.row("System", "Pacman will upgrade the whole system before building.", CORAL)
    else:
        toolchain(desktop)
        ui.row("Packages", "Dependencies ready. No package changes.", MINT)
    sources = payload.sources() if desktop and shutil.which("git") else None
    if args.check:
        ui.row("Result", "Ready. No changes made.", MINT)
        return
    if args.dry_run:
        ui.row("Preview", "No changes made. Omit --dry-run to continue.", MINT)
        return
    if not approved(args, ui, "Apply this plan?"):
        return

    with deploy.locked(state):
        if missing:
            ui.heading("Arch system upgrade")
            subprocess.run(command, check=True)
            if missing_packages(requirements):
                raise ValueError("Dependencies still missing after pacman. Run --check.")
            toolchain(desktop)
        ui.heading("Build  /  locked release workspace")
        files.update(payload.build())
        if desktop:
            ui.heading("Verify desktop files")
            files["mirai-hypr"] = payload.launcher(paths["current"])
            files["current"] = payload.publish_release(paths["current"], sources or payload.sources())
        if args.autostart:
            files["hyprland.lua"] = startup
        ui.heading("Back up and switch user files")
        backup = deploy.install(paths, files, expected, backups)
    ui.heading("Installed" if backup else "Already up to date")
    if backup:
        ui.row("Undo", "./install.sh --restore " + backup)
    if desktop:
        if args.autostart or existing_hook:
            ui.row("Start", "Log in to Hyprland again.")
        elif startup_warning:
            ui.row("Start", "Review existing startup before launching Mirai. See docs/INSTALL.md.", CORAL)
        else:
            ui.row("Start", 'In Hyprland, run "$HOME/.local/bin/mirai-hypr" once.')
        ui.row("Session", "No running shell or service was restarted.")
    ui.row("Settings", '"$HOME/.local/bin/den"')


if __name__ == "__main__":
    try:
        run()
    except (KeyboardInterrupt, EOFError):
        sys.exit("\n  Interrupted.")
    except (OSError, ValueError, subprocess.CalledProcessError, KeyError, TypeError) as error:
        sys.exit(f"\n  Mirai stopped. {error}")
