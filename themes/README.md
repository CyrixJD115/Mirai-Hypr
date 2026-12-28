# Theme packs

Each subdirectory is a pack. The directory name is the stable ID stored in the
profile. `theme.json` sets the display name, default image and ambient effect.
A minimal example looks like this.

```json
{
  "title": "High tide",
  "wallpaper": "harbour.webp",
  "effect": "drift",
  "mark": []
}
```

Put still images in `backgrounds/`. PNG, JPEG and WebP are supported. The
default picture appears first. The remaining files sort by name. The picker
skips hidden files, folders and duplicate filenames across user and built-in
packs. Personal backgrounds and videos belong in **Den → Wallpapers**.

The effect can be `none`, `drift`, `strands`, `embers`, `aurora` or `grid`.
To add a halo to the default picture, set `mark` to three fractions giving
the centre along each axis and the radius as a fraction of the image width.
An empty array disables the halo.

Start with [Mirai’s colours](mirai/colors.toml). Each colour is a quoted hex
value. For a personal pack, store the files in
`~/.config/furarchy/themes/<id>/`. To change a built-in palette, copy its
`colors.toml` there and edit the copy. Run `den packs` to inspect the resolved
paths, colours and artwork.

For a new **built-in** pack, also copy the palette to
`apps/fyzen-explorer/assets/themes/<id>/` and register it in `palettes.rs`.
Fyzen and Skulk embed these colours for use outside the checkout. Add the
name to their settings choices in Den and Fyzen. The den-core tests compare
every built-in palette against its embedded copy.

The editable [Mirai emblem](../shell/assets/mirai-mark.svg) pairs a sunrise
with an M formed by two ridges. To rebuild the Den icon from the project root,
run `rsvg-convert -w 256 shell/assets/mirai-mark.svg -o apps/den/icon.png`.
First Light was made with OpenAI image generation. Signal, Tide and Afterglow
use original vector artwork. Orbit, Current and Quiet feature the
[original Furarchy fox](../shell/assets/furarchy-mark.png).
