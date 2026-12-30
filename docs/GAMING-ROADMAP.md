# Linux gaming support checklist

These are proposed checks for future Mirai releases. See [Gaming](GAMING.md)
for the controls available today.

## HP Victus 15-fa0xxx on Arch

The reference laptop has Intel UHD graphics, a GeForce RTX 3050 Mobile and a
1920 × 1080 internal panel running at 144 Hz. Hyprland reported VRR off during
inspection. Detect the active output and hardware again on every test machine.

- [ ] Keep the desktop on Intel. Offer [NVIDIA PRIME offload](https://download.nvidia.com/XFree86/Linux-x86_64/620.85.02/README/primerenderoffload.html)
  per game. Compare a normal launch with `prime-run %command%` on native Steam.
  Verify the rendering GPU in the game and check idle power after exit.
- [ ] Test [Hyprland fullscreen VRR](https://wiki.hypr.land/configuring/core/monitors/modes/)
  on a supported panel. Move the game to a second display, unplug it and resume
  from sleep. Check the mode, VRR state and measured game FPS independently.
- [ ] Keep both HP fans under firmware control. This laptop exposes RPM and
  `pwm1_enable` alone, with no [PWM duty channel](https://docs.kernel.org/hwmon/sysfs-interface.html).
  Compare temperatures, RPM and frame times on battery and AC for each profile.
- [ ] On controllable hardware, test [CoolerControl 5 Modes](https://docs.coolercontrol.org/cooling/modes).
  Save a tested fan curve assignment for each mode. Map every profile in use,
  including the one restored on exit. An unmapped profile leaves cooling unchanged.
  Check Quiet against `power-saver`, then Balanced and Performance.

## Steam, Proton and controllers

- [ ] Diagnose the native Steam package and [Flathub Steam](https://github.com/flathub/com.valvesoftware.Steam)
  separately. Record the game's [Steam Linux Runtime](https://github.com/ValveSoftware/steam-runtime)
  in both cases. For Flatpak, check its Freedesktop runtime branch and matching
  [MangoHud extension](https://github.com/flightlessmango/MangoHud#flatpak).
  Confirm each launch helper is accessible inside the sandbox before offering it.
- [ ] Test 32-bit and 64-bit Vulkan games. Check both loaders and the relevant
  [Arch Steam driver packages](https://archlinux.org/packages/multilib/x86_64/steam/),
  including `lib32-vulkan-intel` and `lib32-nvidia-utils` on this laptop.
  Repeat with the HUD enabled, including `lib32-mangohud` for 32-bit games.
- [ ] Compare a Linux title and a Windows title using Steam's default Proton.
  On regression, record the app ID and Proton build, compare a known good build
  and use [`PROTON_LOG=1`](https://github.com/ValveSoftware/Proton#runtime-config-options)
  for one run. Keep logs local and preserve saves and prefixes.
- [ ] Check [Steam Input device rules](https://github.com/ValveSoftware/steam-devices)
  on the host. Test USB, Bluetooth and hotplug with Steam Input on and off.
  Confirm Super+G consumes each navigation press once and releases the pad on close.

## Before shipping an update

- [ ] Group pending kernel, driver, Steam runtime and overlay changes in Den.
  Defer prompts during play. Follow [Arch's full upgrade guidance](https://wiki.archlinux.org/title/System_maintenance#Partial_upgrades_are_unsupported)
  and review Flatpak updates separately. Let the player start installation.
- [ ] Run Den tests and `tests/shell.sh <output-dir>` before a live trial.
  After Hyprland updates, [rebuild Vortex](DEVELOPING.md#vortex-plugin) and run
  `tests/nested.sh <output-dir>` in a separate output directory.
- [ ] Compare the same scene, settings and power source before and after an update.
  Record median FPS and 99th-percentile frame time with and without Gamescope.
  Verify profile restoration on exit and crash, plus manual overrides during play.
