# Roadmap: modern to futuristic

The scale is there since 2026-12-31. [How Mirai themes render](THEMING.md#from-modern-to-futuristic)
says how it works; this page keeps why it is so, and what is left.

## What the user asked for

"Heavy futuristic mini modern, light futuristic some modern, half future half modern, some
futuristic light modern, heavy modern mini futuristic, and more in between." Finer than five
steps, more modern where wished, and still futuristic where wished.

| Place | Name | Reads as |
| --- | --- | --- |
| 0 | Modern | round raised surfaces with a soft shadow, a sans, plain lines and bars, a fade |
| 12 | Heavy modern, mini futuristic | the same with a fine lit edge |
| 25 | Modern, some futuristic | smaller corners, labels in capitals and mono, what is on is lit, a sweep |
| 38 | Some futuristic, light modern | tight corners, lit lines, marks instead of plain bars |
| 50 | Half future, half modern | two corners cut and two round, half the grid |
| 62 | Light futuristic, some modern | cut frames that unfold, titles in mono |
| 75 | Futuristic, some modern | mono everywhere but in long texts |
| 88 | Heavy futuristic, mini modern | nearly all hologram, with a little of the shadow left |
| 100 | Futuristic | the hologram as it was before the scale, to the pixel |

## What was decided

1. **One value.** An older profile reads as 100 or 0 and looks as it did, but for the letters
   at 0, which are the sans now. `styleType 100` brings the mono back.
2. **The sans is Space Grotesk**, as FURYX has it: geometric, a little technical, and it holds
   up towards either end. It comes with the shell and needs no package.
3. **One shader for every place**, so that opening is the same from 0 to 100. The `Rectangle` in
   `Holo.qml` is left for drawing without a GPU. The shader has 400 instructions a pixel on
   Intel, where the old one had 310.
4. **Corner brackets** (`desktop:holoFrame ticks`) are a third shape beside round and cut, at
   every place. Before the scale there were only fine and heavy.

## What is left

### Fyzen's own copies

[Fyzen's repository](https://github.com/CyrixJD115/Fyzen-Explorer) has the shaders from before
the scale and knows on and off. It works as it did, and stands at one of the two ends. To take part it needs

- `holo.frag` and `icon.frag` with their `.qsb` files, as [the guide](THEMING.md#rebuild-qt-effects) says;
- in `DenFrame.qml` the new uniforms `radius`, `shade`, `shadow`, `ticks` and `steel`, in `Icone.qml` `amount`;
- the place itself: `holoStyle` and the `style…` keys of `hypr-shell.json`, read with the same table;
- the two fonts by use.

Until then `tests/theme-style.sh` accepts exactly the two old files there. Take the exception
out of the test once they are replaced.

### The default pack's colours

Tried on First Light and Tide, at 0, 50 and 100. All the way to `#0A1020` the panels are black
slabs over the pastel hills of Tide. Half the way stays navy, and a stronger mint suits it:

| | Now | Chosen |
| --- | --- | --- |
| `accent` | `#7BF4DB` | `#62F5D6` |
| `background` | `#0D162C` | `#0B1325` |
| `dark_background` | `#0A1123` | `#080E1D` |
| `darker_background` | `#060B19` | `#050914` |
| `lighter_background` | `#172846` | `#15243F` |
| `selection` | `#204055` | `#1B3F52` |
| `muted` | `#405477` | `#3D5173` |

Not changed yet, because Fyzen carries this palette inside itself: its windows would keep the old
navy beside the new one, and a test in den-core holds both files to be the same. Change
`themes/mirai/colors.toml` and Fyzen's `assets/themes/mirai/colors.toml` together, with the
accent in the test of its `settings.rs`.

### Smaller things

- The login screen and the lock screen have a look of their own and do not follow the scale. The
  start animation takes only its letters from it.
- Widgets one made oneself keep a `font.pixelSize` they set. With `px` in a `Label` the size
  follows the font.
- Signal, Tide and Afterglow are abstract and sit closer to modern-futuristic, the scenic packs
  lean atmospheric. Which packs front the look is open.
