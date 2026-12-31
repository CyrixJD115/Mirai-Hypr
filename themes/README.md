# Make a Mirai theme

Open **Global Themes → Theme Studio** or run `den open themes`. A theme can
be just a palette, or include a logo, wallpapers and a desktop effect.

Every theme inherits [Mirai's holographic style](../docs/THEMING.md).
Prepare clean artwork and leave the lighting to the desktop. The renderer
adds the edge light and halo. A crisp silhouette with room around it stays
readable on a small bar. Use a bright accent on a dark background and a
second colour that stays distinct from the accent. Check the result at both
ends of **Den → Hologram**, modern and futuristic, and half way. Your wallpaper effect
changes the background independently of frames, icons, movement and accessibility settings.

## Design by hand

1. Pick **New theme** to start with the current colours and empty artwork,
   or **Edit a copy** to keep the whole collection as a starting point.
2. Enter a name. Pick a colour on the left and use the colour picker or a
   six-digit hex value. Check the launcher, bar and terminal in the preview.
   Studio warns when text or accents are difficult to read.
   In the new Den every colour says how well it reads, and **Make it
   readable** repairs all of them at once. **All together** turns every hue,
   makes the theme more or less colourful and takes the base to nearly
   black. The slider under the preview shows your theme from modern to
   futuristic. That place belongs to the desktop and is never in the pack.
3. Choose **Add wallpapers** to select one or more images. Use **Set cover**
   to choose the first picture in the picker. **Use cover colours** samples
   a palette from that picture. You can still adjust individual colours.
4. Choose a logo and a wallpaper effect. A transparent square PNG with a
   simple silhouette works well, even at panel size and in letters, for
   `den fetch`. Without a logo, the desktop uses the Mirai emblem.
5. **Save and apply** installs the theme for your account. To share it,
   click **Export**, choose a parent folder and send the whole new folder.
   The recipient opens **Import JSON** and selects `theme.mirai.json`.

![Editing a copy of Twilight with a live preview in Theme Studio](../docs/theme-studio.png)

## Use your own AI

Click **Copy AI prompt**, paste it into a model of your choice and finish
the last line with an idea like “a rainy greenhouse at night, jade glass
and warm lanterns”. Copy its JSON reply and click **Paste JSON**. You can
review, adjust or cancel the draft before anything is installed.

Den copies a [plain text prompt](create-with-ai.txt). You decide what to
send. This workflow needs no API key in Den. The clipboard accepts colours
and an effect, including JSON inside a Markdown code block. It cannot load
local images, execute commands or fetch URLs. Add your own illustrations or
AI-generated images with the same local artwork controls.

If you already use Den's MCP server, `list_themes` describes the palettes
and artwork. `make_theme` accepts a title, colours, effect, local `logo`
and an ordered `wallpapers` array. Omit `name` to make a new copy. Call
`use_theme` separately to activate it.

## Write a portable theme

Start with [Jade Rain](example.mirai.json), or save this minimal example as
`theme.mirai.json`. It works as a palette without any images.

```json
{
  "title": "High Tide",
  "effect": "drift",
  "colors": {
    "accent": "#56DFEC",
    "background": "#0B1E29",
    "foreground": "#E1F6FA"
  }
}
```

- Use a title of up to 80 characters with at least one letter or number.
  `accent`, `background` and `foreground` are required. The rest of the
  dark palette is filled in. Use `#RRGGBB` for every colour.
- The optional `effect` is `none`, `drift`, `strands`, `embers`, `aurora` or `grid`.
- For a file import, add `"logo": "logo.png"` and
  `"wallpapers": ["backgrounds/harbour.webp", "backgrounds/dusk.jpg"]`
  alongside `colors`. Keep those files inside the JSON file's directory.
  The first picture is the cover. Den copies the artwork into your pack.
- Optional `"mark": [0.5, 0.5, 0.12]` puts a halo on the cover. The values
  are the horizontal and vertical centre fractions and a positive radius
  relative to image width.
- The JSON limit is 128 KiB. Include up to 32 PNG, JPEG or WebP wallpapers.
  Each image may be up to 64 MiB and 50 megapixels, with up to 16,384 pixels
  per side for wallpapers and 4,096 for logos. Unknown fields are rejected.

### Command line

```sh
den theme template > jade.mirai.json
den theme prompt
den theme check jade.mirai.json
id=$(den theme import jade.mirai.json)
den theme "$id"
den theme export "$id" ./jade-for-a-friend
```

`check` validates the design without installing it. `import` prints the new
ID and leaves the current theme alone. A duplicate gets a suffix like `-2`.
`export` needs a new directory. Use `den packs` to inspect resolved assets.

## Installed packs

Personal packs live in `~/.config/furarchy/themes/<id>/`. The directory
name is the stable ID. To edit files directly, start with
[Mirai's colours](mirai/colors.toml), a `logo.png`, a `backgrounds/` folder
and an installed `theme.json` like this one.

```json
{
  "title": "High Tide",
  "logo": "logo.png",
  "wallpaper": "harbour.webp",
  "wallpapers": ["harbour.webp", "dusk.jpg"],
  "effect": "drift",
  "mark": []
}
```

The installed manifest uses filenames relative to `backgrounds/` for the
gallery. An explicit list keeps unrelated images from older installs out
of the picker. Without a list, Den discovers stills in the folder, cover
first, then by filename. A local image of the same name takes priority over
a shipped image. A local `colors.toml` overrides the shipped palette.
Personal videos and per-monitor pictures are available in **Den → Wallpapers**.

For a new built-in pack, copy the palette to `assets/themes/<id>/` in
[Fyzen's repository](https://github.com/CyrixJD115/Fyzen-Explorer) and register it in `palettes.rs` there.
Fyzen and Skulk embed these colours for use outside the checkout. Add the
choice to the settings in Den and Fyzen. The den-core tests check the
embedded palettes and verify that the built-in collections use distinct art.

## Artwork

The [Mirai emblem](../shell/assets/mirai-mark.svg) pairs a sunrise with two
ridges. Orbit, Current and Quiet use the [Furarchy fox](../shell/assets/furarchy-mark.png).
Aurora, Ember, Midnight, Navy, Synth and Twilight have editable `logo.svg`
files in their respective pack folders. Their scenic covers and Mirai's
First Light were made with OpenAI image generation. The crest and horizon
backgrounds, Signal, Tide and Afterglow use original vector artwork.
