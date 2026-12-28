# Gaming on Mirai

## First game

1. Open **Den → Gaming** or run `den open Gaming`. Turn on **Automatic game mode**.
   Start with **System** to keep the current power plan or select a gaming profile.
2. Under **Frame pacing**, pick **FPS** or **Details** and a frame limit.
   The display readout shows the active mode in Hz. The counter inside the
   game measures rendered frames per second.
3. Copy the **Steam launch options** into the game's **Properties → General → Launch Options**
   in native Steam. Den supplies its full path. For other native launchers,
   prefix the game command with `den game run --`.
4. Press **Super+G**. Home shows the display, cap, profile, temperatures and
   available fan sensors. Open **Aim and FPS** to change the counter and limit.
   When using the expanded bar, open the frame limit widget.

The shell starts `den watch`. It manages desktop effects and power for any
recognized game. The launcher separately enables the selected graphics tools
for games started through it. Removing the Steam launch option stops using
those tools on the next launch. Choose **Off** for both counter and cap to
launch without a Den-managed overlay. The graphics tools start disabled.

## Power and focus

| Choice | Behavior while the game has focus |
| --- | --- |
| System | Keep the current power plan |
| Performance | Request a temporary performance hold |
| Balanced | Select balanced if no other application holds the active profile |
| Quiet | Request a temporary power-saver hold |

**On battery** can override the selection while the laptop is discharging.
The [power profile service](https://upower.pages.freedesktop.org/power-profiles-daemon/gdbus-org.freedesktop.UPower.PowerProfiles.html)
determines availability. Native holds end when the helper exits. Balanced uses
a separate helper that restores the previous plan if Balanced is still active
and no other application holds it. Restoration depends on the service remaining
available. A manual profile change takes precedence.

By default, detection needs a focused fullscreen window. Den recognizes the
Wayland game content type, Steam game classes, Gamescope, Minecraft and
`.exe` windows. **Include windowed games** extends detection to windows.
Add comma-separated parts of the current or initial window class under
**Other game classes** or **Excluded classes**. Exclusions win. To check a
class, run `hyprctl -j clients | jq '.[] | {class,initialClass}'`.

Reducing effects saves Hyprland's current settings and restores only values
that still match the temporary override. **Hide notification banners** keeps
ordinary alerts in history. Critical alerts still follow the global notification
policy. Desktop motion, sounds and ambience have their own game preferences.

## FPS, displays and launch tools

- **Match Hz**, **Half Hz** and **Hz − 3** give 144, 72 and 141 FPS on a
  144 Hz display. **Custom** accepts 10–1000 FPS. Den follows the focused
  monitor unless you select a reference display. Unplugging it falls back
  to focus. This changes the target and Gamescope dimensions. It leaves
  monitor modes and variable refresh rate (VRR) settings alone.
- For live changes, start a game with a counter or limit enabled. Den gives
  [MangoHud](https://github.com/flightlessmango/MangoHud) its own file,
  `$XDG_STATE_HOME/furarchy/game-hud.conf`, normally under `~/.local/state`.
  All Den-managed overlays share that file. Global MangoHud settings stay intact.
  Older MangoHud versions may require a restart to read changes.
- [Gamescope](https://github.com/ValveSoftware/gamescope#options) uses
  `--mangoapp` for the HUD and `-r` for nested refresh. Enable VSync in the
  game and restart it for cap changes. The standalone MangoHud limiter and
  temperature curve apply to the regular launch path.
- **NVIDIA PRIME** wraps the launch in `prime-run`. **Feral GameMode**
  adds [gamemoderun](https://github.com/FeralInteractive/gamemode). Check
  its system-wide power settings before combining it with Quiet. Changing
  wrappers takes effect on the next launch. Den reports missing tools before
  copying the launch option.
- Flatpak Steam has its own runtime and may lack the host Den executable.
  See [MangoHud's Flatpak instructions](https://github.com/flightlessmango/MangoHud#flatpak).
  For 32-bit games check the matching 32-bit graphics and overlay packages.

## Cooling

Den displays CPU temperature, fan RPM and recent samples. A missing sensor
leaves the reading unavailable. The presence of a fan tachometer alone
does not imply [adjustable fan speed](https://docs.kernel.org/hwmon/sysfs-interface.html).
Den never writes raw PWM or embedded controller values.

On supported devices open **CoolerControl** from the cooling panel. Make
a [Graph profile](https://docs.coolercontrol.org/cooling/profiles) and assign
it to the desired channels. In [CoolerControl 5 Modes](https://docs.coolercontrol.org/cooling/modes)
save each configuration and map the system power profiles, including the
desktop plan restored after the game. Unmapped profiles leave the previous
mode active. Firmware-managed devices can still report RPM.

For an optional reduction in rendering work, set a base frame limit, leave
Gamescope off and enable **Temperature-based FPS limit**. Drag points, click
to add or right-click to remove. The curve scales the base cap while a recognized
game has focus. It keeps 100% through 75 °C by default, then 75% at 85 °C and
50% at 95 °C. A 120 FPS cap therefore targets 90 FPS at 85 °C. The watcher
smooths changes and ignores small fluctuations. Losing the sensor or leaving
the game restores the base cap. Firmware thermal protection stays in charge.

## Checks

    den game
    den game doctor --json
    den set desktop:gameHud detail
    den set desktop:gameCap half
    den game run -- vkcube --wsi wayland

The package check reads installed versions and cached Arch upgrades using
[pacman queries](https://man.archlinux.org/man/pacman.8.en). It makes no
network requests or package changes. Steam-managed Proton releases are
separate. See the [Linux gaming checklist](GAMING-ROADMAP.md).

After a release build, run `tests/gaming.sh build/test-game` with a fresh
output path. Add `WITH_VULKAN=1` to capture a live MangoHud test with vkcube.
The nested desktop uses a private home and blocks power changes.
