# What each page of the old Den can do

The list for [the new Den](NEW-DEN.md). A page is done when all of this works
there too, and it is ticked here. Read the page's code in `apps/den/src` again
before you build it: this list says what, not how.

## The window

- [x] Move it by dragging a heading. Close button.
- [x] Search with Ctrl+K or Ctrl+F: arrows, Enter, Escape. Pages, settings, themes to wear. “Bar” and “dock” lead to Panels.
- [x] Undo and redo as buttons and with Ctrl+Z, Ctrl+Shift+Z, Ctrl+Y.
- [x] Ctrl+1 Home, Ctrl+2 Themes. Ctrl+N new theme, Ctrl+S save the theme.
- [x] Tab and Shift+Tab. What has the focus is seen and in sight.
- [x] A message for 5 s, with Undo. A click puts it away.
- [x] A setting that was found gets a light. [ ] Says to turn on Vortex or key sounds when that setting needs them.
- [x] Shows what other programs change. Colour picker, also see-through. Reset for each row.

## Home

- [x] Name, computer. Rings for processor (heat, red above 92 °C), memory, disk (red above 90 %), battery if there is one (red below 20 % on battery).
- [x] The last minute of load and network. Machine, system, kernel, desktop, processor, graphics, screens, packages, time since the start, theme. Its colours.
- [x] Looks every 2 s, only while the page is open and the window in use.

## Themes

- [x] The worn theme: emblem, name, Edit (or Edit a copy), Export into a folder. New theme, import JSON, copy the prompt for an AI, paste JSON.
- [x] Its wallpapers with the current one marked, and All wallpapers.
- [x] Cards: cover or colours, emblem, name, effect and number of wallpapers, check when worn. A click wears it, with undo. Edit own ones, copy, delete own ones that are not worn, after a question; into the trash.
- [x] The rows of settings.

## Theme Studio

- [x] The window wears the draft. Name up to 80 letters. 7 main colours, 5 for the terminal. Picker and hex code; a wrong code is red and changes nothing.
- [x] A small desktop with it. Warns of low contrast: text 4.5, quiet text 3, accent 3.
- [x] Logo: choose, reset. Wallpapers: add many, set the cover, remove. Effect: strands, drift, embers, aurora, grid, none. Colours from the cover.
- [x] Cancel. Save and apply needs a name and valid codes. What went wrong with import and paste is said.

New with this Den:

- [x] Undo and redo within the draft. Leaving asks when something would be lost, also when the window closes.
- [x] Each colour says how well it reads; the second one and those of the terminal count as well, 3 at least. One press repairs all.
- [x] Turn the hue of all, more or less colourful, the base from lifted to nearly black, a second colour that goes with the accent.
- [x] The small desktop at any place between modern and futuristic. Only to look at: a pack never has a place.

## Wallpapers

- [x] Sources as tabs, own ones first. Own ones search while typing, others on Enter. More. “Looking…”, and words when there is nothing.
- [x] For one screen or all. The theme's own. Another file, picture or video. Open my folder.
- [x] Cards with a badge for live ones. Make a theme from one. One download at a time, now with how much is here and a way to stop it.
- [x] The rows, and colours from the wallpaper.

## Looks

- [x] Name up to 60 letters, Save this desktop, Enter too; errors about the name. Newest first, with theme and counts. Put it on, with undo. Remove, into the trash. New: one of the same name is replaced only after a question.

## Animations

- [ ] Vortex: building, stopped after a crash, needs a build, on, off. Rebuild, preview with a real window, switch.
- [ ] The worn pair, large: which part it is at, frames, Replay, Pause.
- [ ] 14 films of effects: a click takes both, Opens and Closes one of them.
- [ ] Styles with films. Slower and faster (×1.25, ×0.8).
- [ ] One by one: time or off, switch, 50–2000 ms, curve with handles, 7 presets, spring with stiffness 20–600 and damping 2–60, how.

## Shortcuts

- [ ] Filter by name, group or keys. Groups. Those used twice in red. Remove, with undo. Those of the mouse are only shown.
- [ ] Record: Hyprland stays silent (12 s at most, ours 10 s), Escape ends it, so do losing the focus and closing. “X has these keys now. It will lose them.”
- [ ] New: run, panel, window, go to, take to; name if wanted; says what is missing.

## App rules

- [ ] From open windows or a class. Per rule: part of the title, 10 switches, where it opens, size, opacity, corners. Remove. How many windows it met.

## Performance

- [ ] Ring with the reading; words for off, waiting, no temperature. Automatic.
- [ ] Everything and each part, with its frames now or “still”. Shared, own curve, fixed. Copy the shared one.
- [ ] Curve: drag, click adds, right click removes, arrow keys. Sliders for the point. Presets. Rows. Reads every second.

## Hologram, Sounds, Fyzen Explorer

- [x] Hologram: preview with Replay that turns back halfway, rows. [ ] “Hear the voice”, “Play the startup”.
- [ ] Sounds: a button to hear each group, the switch for key sounds, which builds its plugin.
- [ ] Fyzen Explorer: missing, or its version, Fyzen's settings, open it.

## Terminal

New with this Den; the old one has its rows.

- [x] The hologram in Kitty: a sample that shows each value at once, what stands in the way, a Kitty to try it.

## Widgets

- [ ] Desktop and Game Bar with counts. Arrange, open the Game Bar. Compact. Search. Look again.
- [ ] Catalogue with counts. Broken ones with the reason and their folder.
- [ ] Each one: set up, pin, show, order, remove with undo, duplicate, copy to the other place, folder. Screen, click-through, away, spot, lock, x and y. Own options with conditions. Tone, back, scale, turn, tilt, lean, opacity.
- [ ] Make one, or make an own one of a given one.

## Agents and Reactions

- [ ] Connect Claude Code and take it away. How much is trusted, for each act: automatic, allow, ask, never; own rules for an agent. The last 25 acts.
- [ ] Reactions: when, with its detail; then run, theme, notify, a task for Claude. Add, switch, remove with undo.

## Plugins

- [ ] List with origin and state. Switch, which builds and tries it. Options when on. Try in a window, build again, folder, remove. Shell add-ons with options. Offers, any address, make one.

## Login & lock

- [ ] Design of the login with its options and colours, preview, use it. Rows and preview of the lock screen. Splash. Boot menu and how long it waits (1–30 s).
- [ ] Asks for the password through `pkexec`, keeps copies in `/var/backups/den`.

## Displays, Sound, Network, Power

- [ ] Displays: a plan to drag, reset, Try it, then 15 s of “Can you see this?”. Per screen on, size, rate, scale, turn, VRR, mirror.
- [ ] Sound: outputs, inputs, programs; mute, 0–150 %, use. Every 1.5 s.
- [ ] Network: Wi-Fi switch, search, cables, 14 networks, password of at least 8, connect. Bluetooth: switch, battery, pair, connect. Every 8 s.
- [ ] Power: profiles, brightness, battery with charge, time, watts, health and cycles; the way to Login & lock. Every 4 s.

## Updates and Backups

- [ ] Updates: list, whether to restart, look again, update, which backs up first and opens a terminal.
- [ ] Backups: every day, back up now, list with sizes, put back with a second press.

## Screenshots, Gaming, Dictation, Lights, Phone

- [ ] Screenshots: 4 shortcuts for Pawprint, to add or show. Rows. Help.
- [ ] Gaming: readings, which screen, warnings, heat of the last minute, fans, CoolerControl, thermal curve, line for Steam with a check, Game Bar. Rows.
- [ ] Dictation: switch, shortcut, models to get and use, language; words when Voxtype is missing.
- [ ] Lights: look for them, glow now, rows; words when OpenRGB is missing.
- [ ] Phone: pair, ring, clipboard, file, forget, charge, every 6 s; words when KDE Connect is missing.
