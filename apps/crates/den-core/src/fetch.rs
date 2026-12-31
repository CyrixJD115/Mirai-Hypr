//! The theme in fastfetch: its logo drawn with letters, and the machine beside
//! it in its colours. Any pack works, because the drawing is made from its logo.

use crate::packs::{self, Pack};
use crate::{desktop, theme};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};

/// What the output has to fit.
#[derive(Clone, Copy, Debug)]
pub struct Room {
    /// Columns of the terminal.
    pub cols: usize,
    /// How many times taller than wide a letter is.
    pub tall: f32,
    pub color: bool,
    /// The desktop's Hologram switch: light that runs through the lines.
    pub holo: bool,
}

impl Default for Room {
    fn default() -> Self {
        Self { cols: 110, tall: 2.2, color: true, holo: true }
    }
}

const ESC: char = '\u{1b}';
/// Letters across for the logo, at most, and what the text beside it needs.
const LOGO: usize = 40;
const TEXT: usize = 58;

type Rgb = [f32; 3];

fn rgb(code: &str) -> Rgb {
    let p = |i: usize| f32::from(code.get(i..i + 2).and_then(|t| u8::from_str_radix(t, 16).ok()).unwrap_or(0)) / 255.0;
    [p(1), p(3), p(5)]
}

fn mix(a: Rgb, b: Rgb, t: f32) -> Rgb {
    std::array::from_fn(|i| a[i] + (b[i] - a[i]) * t)
}

fn code(c: Rgb) -> String {
    let [r, g, b] = c.map(|v| (v.clamp(0.0, 1.0) * 255.0).round() as u8);
    format!("{r};{g};{b}")
}

fn light(c: Rgb) -> f32 {
    0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]
}

/// Sums over any rectangle of a picture, also between its pixels.
struct Sums {
    w: usize,
    h: usize,
    at: Vec<f64>,
}

impl Sums {
    fn new(w: usize, h: usize, value: impl Fn(usize) -> f32) -> Self {
        let mut at = vec![0.0; (w + 1) * (h + 1)];
        for y in 0..h {
            let mut row = 0.0;
            for x in 0..w {
                row += f64::from(value(y * w + x));
                at[(y + 1) * (w + 1) + x + 1] = at[y * (w + 1) + x + 1] + row;
            }
        }
        Self { w, h, at }
    }

    fn corner(&self, x: f32, y: f32) -> f64 {
        let (x, y) = (f64::from(x).clamp(0.0, self.w as f64), f64::from(y).clamp(0.0, self.h as f64));
        let (i, j) = ((x as usize).min(self.w - 1), (y as usize).min(self.h - 1));
        let (u, v) = (x - i as f64, y - j as f64);
        let p = |i: usize, j: usize| self.at[j * (self.w + 1) + i];
        (p(i, j) * (1.0 - u) + p(i + 1, j) * u) * (1.0 - v) + (p(i, j + 1) * (1.0 - u) + p(i + 1, j + 1) * u) * v
    }

    /// The mean over a rectangle. Outside the picture there is nothing.
    fn mean(&self, x: f32, y: f32, w: f32, h: f32) -> f32 {
        let sum = self.corner(x + w, y + h) - self.corner(x, y + h) - self.corner(x + w, y) + self.corner(x, y);
        (sum / f64::from(w * h)) as f32
    }
}

/// The least or most within `r` pixels, first along the rows, then the columns.
fn spread(from: &[f32], w: usize, h: usize, r: usize, pick: fn(f32, f32) -> f32) -> Vec<f32> {
    let along: Vec<f32> = (0..w * h).map(|i| { let (x, y) = (i % w, i / w); from[y * w + x.saturating_sub(r)..=y * w + (x + r).min(w - 1)].iter().copied().reduce(pick).unwrap_or(0.0) }).collect();
    (0..w * h).map(|i| { let (x, y) = (i % w, i / w); (y.saturating_sub(r)..=(y + r).min(h - 1)).map(|y| along[y * w + x]).reduce(pick).unwrap_or(0.0) }).collect()
}

/// Letters by their shape: 5 by 10 measured spots for each. See assets/glyphs.py.
const SHAPES: &[u8; 95 * SPOTS] = include_bytes!("../assets/glyphs.bin");
const ACROSS: usize = 5;
const DOWN: usize = 10;
const SPOTS: usize = ACROSS * DOWN;

struct Letter {
    char: char,
    ink: [f32; SPOTS],
    square: f32,
}

fn letters() -> Vec<Letter> {
    let mean = |s: &[u8]| s.iter().map(|v| f32::from(*v)).sum::<f32>() / SPOTS as f32;
    // The fullest letter stands for a filled spot.
    let full = SHAPES.chunks_exact(SPOTS).map(mean).fold(0.0, f32::max) / 0.9;
    (b' '..=b'~').zip(SHAPES.chunks_exact(SPOTS))
        .filter(|(c, _)| *c != b'$') // starts a colour in fastfetch
        .map(|(c, s)| {
            let ink: [f32; SPOTS] = std::array::from_fn(|i| f32::from(s[i]) / full);
            Letter { char: c.into(), ink, square: ink.iter().map(|v| v * v).sum() }
        })
        .collect()
}

/// A picture as coloured letters, `cols` across. Each letter is the one whose
/// ink lies most like the picture does there, so edges stay sharp. What has the
/// colour of the ground is left empty.
fn draw(picture: &image::RgbaImage, ground: Rgb, cols: usize, tall: f32) -> Vec<Vec<(char, Rgb)>> {
    let (w, h) = (picture.width() as usize, picture.height() as usize);
    let colors: Vec<Rgb> = picture.pixels().map(|p| [p[0], p[1], p[2]].map(|v| f32::from(v) / 255.0)).collect();
    let seen: Vec<f32> = picture.pixels().zip(&colors).map(|(p, c)| {
        let d = [0.55, 0.75, 0.35].iter().zip(c.iter().zip(ground)).map(|(k, (a, b))| (k * (a - b)).powi(2)).sum::<f32>().sqrt();
        f32::from(p[3]) / 255.0 * (d / 0.16).min(1.0).powf(1.5)
    }).collect();
    let bounds = |seen: &[f32]| {
        let mut on = seen.iter().enumerate().filter(|(_, v)| **v > 0.4).map(|(i, _)| (i % w, i / w));
        let (x, y) = on.next()?;
        Some(on.fold((x, y, x + 1, y + 1), |(a, b, c, d), (x, y)| (a.min(x), b.min(y), c.max(x + 1), d.max(y + 1))))
    };
    let Some((left, _, right, _)) = bounds(&seen) else { return vec![] };
    // Lines much thinner than a letter only leave crumbs.
    let r = ((right - left) as f32 / cols as f32 * 0.3) as usize;
    let calm: Vec<f32> = if r > 0 {
        spread(&spread(&seen, w, h, r, f32::min), w, h, r, f32::max).iter().zip(&seen).map(|(a, b)| a.min(*b)).collect()
    } else {
        seen.clone()
    };
    // A logo of nothing but thin lines stays as it is.
    let kept = calm.iter().sum::<f32>() > 0.5 * seen.iter().sum::<f32>();
    let seen = if kept { calm } else { seen };
    let Some((x0, y0, x1, y1)) = bounds(&seen) else { return vec![] };
    let (x0, y0, wide, high) = (x0 as f32, y0 as f32, (x1 - x0) as f32, (y1 - y0) as f32);

    let dark = light(ground) < 0.5;
    let ink = Sums::new(w, h, |i| {
        let l = light(colors[i]);
        seen[i] * (0.75 + 0.25 * (if dark { l } else { 1.0 - l } * 1.2).min(1.0))
    });
    let letters = letters();
    let mut best: Option<(f32, Vec<usize>, [f32; 4])> = None;
    // Where the grid lies decides how well straight edges come out.
    for shift in 0..25 {
        let (spare, drop) = ((shift % 5) as f32 * 0.25, (shift / 5) as f32 * 0.2);
        let cell = wide / (cols as f32 - spare);
        let row = cell * tall;
        let rows = (high / row + drop).ceil() as usize;
        let (left, top) = (x0 - cell * spare / 2.0, y0 - row * drop);
        let (sw, sh) = (cell / ACROSS as f32, row / DOWN as f32);
        let (mut wrong, mut sum) = (0.0, 0.0);
        let mut picks = Vec::with_capacity(rows * cols);
        for i in 0..rows * cols {
            let (x, y) = (left + (i % cols) as f32 * cell, top + (i / cols) as f32 * row);
            let want: [f32; SPOTS] = std::array::from_fn(|s| ink.mean(x + (s % ACROSS) as f32 * sw, y + (s / ACROSS) as f32 * sh, sw, sh));
            let (total, square) = want.iter().fold((0.0, 0.0), |(a, b), v| (a + v, b + v * v));
            sum += total;
            // Too little for a letter; it would look like a stray mark.
            let (pick, off) = if total < 0.06 * SPOTS as f32 { (0, square) } else {
                letters.iter().enumerate().map(|(n, l)| (n, square + l.square - 2.0 * l.ink.iter().zip(&want).map(|(a, b)| a * b).sum::<f32>()))
                    .min_by(|a, b| a.1.total_cmp(&b.1)).unwrap_or((0, square))
            };
            wrong += off;
            picks.push(pick);
        }
        let score = wrong / f32::max(sum, 1e-6);
        if best.as_ref().is_none_or(|b| score < b.0) {
            best = Some((score, picks, [left, top, cell, row]));
        }
    }
    let Some((_, picks, [left, top, cell, row])) = best else { return vec![] };
    let weight = Sums::new(w, h, |i| seen[i]);
    let part: [Sums; 3] = std::array::from_fn(|k| Sums::new(w, h, |i| seen[i] * colors[i][k]));
    let mut out: Vec<Vec<(char, Rgb)>> = picks.chunks(cols).enumerate().map(|(y, line)| {
        line.iter().enumerate().map(|(x, pick)| {
            let (px, py) = (left + x as f32 * cell, top + y as f32 * row);
            let all = weight.mean(px, py, cell, row).max(1e-4);
            let c: Rgb = std::array::from_fn(|k| part[k].mean(px, py, cell, row) / all);
            // Letters cover only half of their spot, so dark colours need a lift.
            let most = c.iter().copied().fold(1e-3, f32::max).min(1.0);
            (letters[*pick].char, if dark { c.map(|v| v / most * most.powf(0.7)) } else { c })
        }).collect()
    }).collect();
    let blank = |l: &Vec<(char, Rgb)>| l.iter().all(|c| c.0 == ' ');
    while out.last().is_some_and(blank) { out.pop(); }
    while out.first().is_some_and(blank) { out.remove(0); }
    out
}

/// The emblem of a pack, or Mirai's as in the shell, small enough to be quick.
fn emblem(pack: &Pack) -> Option<image::RgbaImage> {
    let open = |path: &str| {
        let i = image::ImageReader::open(path).ok()?.with_guessed_format().ok()?.decode().ok()?;
        let i = if i.width().max(i.height()) > 512 { i.resize(512, 512, image::imageops::FilterType::Triangle) } else { i };
        Some(i.to_rgba8())
    };
    open(&pack.logo).or_else(|| open(&packs::resolve(&theme::folders(), theme::DEFAULT)?.logo))
}

/// Words from a theme file, safe to print.
fn plain(text: &str, most: usize) -> String {
    text.chars().filter(|c| !c.is_control()).take(most).collect()
}

/// Where the light runs to from the accent: a colour that is not much the same.
fn second(colors: &packs::Colors) -> Rgb {
    let turn = |k: &str| crate::lch::from_code(&colors[k]).2;
    rgb(&colors[if crate::lch::apart(turn("accent"), turn("magenta")) > 40.0 { "magenta" } else { "blue" }])
}

struct Ink {
    color: bool,
}

impl Ink {
    fn on(&self, c: Rgb, bold: bool, text: &str) -> String {
        if self.color { format!("{ESC}[{}38;2;{}m{text}{ESC}[0m", if bold { "1;" } else { "" }, code(c)) } else { text.into() }
    }
}

/// The left side: the emblem, the theme's name and its colours.
pub fn logo(pack: &Pack, cols: usize, room: Room) -> Vec<String> {
    let colors = packs::complete(&pack.colors);
    let hue = |k: &str| rgb(colors.get(k).map_or("", String::as_str));
    let ink = Ink { color: room.color };
    let mut lines: Vec<String> = emblem(pack).map(|p| draw(&p, hue("background"), cols, room.tall)).unwrap_or_default().iter().map(|line| {
        let end = line.iter().rposition(|c| c.0 != ' ').map_or(0, |i| i + 1);
        // Neighbours of one colour share it.
        line[..end].chunk_by(|a, b| a.0 == ' ' && b.0 == ' ' || a.0 != ' ' && b.0 != ' ' && code(a.1) == code(b.1)).map(|run| {
            let text: String = run.iter().map(|c| c.0).collect();
            if run[0].0 == ' ' { text } else { ink.on(run[0].1, true, &text) }
        }).collect()
    }).collect();
    let name: Vec<char> = plain(&pack.title, 80).to_uppercase().chars().collect();
    let gap = usize::from(name.len() * 2 <= cols);
    let name = &name[..name.len().min(cols)];
    let wide = name.len() * (1 + gap) - gap.min(name.len());
    let (from, to) = (hue("accent"), if room.holo { second(&colors) } else { hue("accent") });
    let spaced: String = name.iter().enumerate().map(|(i, c)| {
        let c = if *c == '$' { "$$".to_owned() } else { c.to_string() };
        ink.on(mix(from, to, i as f32 / name.len().max(2) as f32), true, &c) + if gap > 0 && i + 1 < name.len() { " " } else { "" }
    }).collect();
    lines.extend([String::new(), " ".repeat((cols - wide.min(cols)) / 2) + &spaced]);
    if room.color {
        let dots: Vec<String> = ["red", "orange", "yellow", "green", "cyan", "blue", "magenta", "foreground"].iter().map(|k| ink.on(hue(k), false, "●")).collect();
        lines.extend([String::new(), " ".repeat(cols.saturating_sub(15) / 2) + &dots.join(" ")]);
    }
    lines
}

/// The whole look, as fastfetch reads it.
pub fn config(pack: &Pack, room: Room) -> Value {
    let colors = packs::complete(&pack.colors);
    let hue = |k: &str| rgb(colors.get(k).map_or("", String::as_str));
    let hex = |k: &str| colors.get(k).map_or("", |c| c.get(..7).unwrap_or(c)).to_owned();
    let (accent, second, ground, quiet) = (hue("accent"), second(&colors), hue("background"), hue("dark_foreground"));
    let beside = room.cols >= 24 + TEXT + 6;
    let cols = if beside { (room.cols - TEXT - 6).min(LOGO) } else { room.cols.saturating_sub(4).clamp(12, LOGO) };
    let art = logo(pack, cols, room);

    let paint = |c: Rgb, text: &str| format!("{{#38;2;{}}}{text}{{#}}", code(c));
    let title = |text: &str, at: f32| {
        let c = if room.holo { mix(accent, second, at) } else { accent };
        let line: String = (0..34).map(|i| paint(mix(c, ground, if room.holo { i as f32 / 34.0 } else { 0.6 }), if room.holo { "━" } else { "─" })).collect();
        // The cut corners of the desktop's frames.
        let name = if room.holo && room.color { format!("{}{{#1;38;2;{};48;2;{}}} {text} {{#}}{}", paint(c, "\u{e0ba}"), code(hue("darker_background")), code(c), paint(c, "\u{e0bc}")) } else { format!("{{#1;38;2;{}}}{text}{{#}} ", code(c)) };
        json!({ "type": "custom", "format": name + &line })
    };
    let groups: [(&str, &[(&str, &str, &str, &str)]); 4] = [
        ("SYSTEM", &[
            ("os", "\u{f17c}", "OS", ""), ("kernel", "\u{f013}", "Kernel", ""), ("host", "\u{f109}", "Host", ""), ("uptime", "\u{f017}", "Uptime", ""),
            ("packages", "\u{f1b2}", "Packages", "{all}{?pacman} · {pacman} pacman{?}{?flatpak-all} · {flatpak-all} flatpak{?}{?appimage} · {appimage} AppImage{?}"),
        ]),
        ("HARDWARE", &[
            ("cpu", "\u{f2db}", "CPU", ""), ("gpu", "\u{f08ae}", "GPU", ""), ("memory", "\u{efc5}", "RAM", "{percentage-bar} {percentage}  {used} / {total}"),
            ("board", "\u{f2db}", "Board", ""), ("bios", "\u{f0ac}", "BIOS", ""), ("battery", "\u{f240}", "Battery", "{capacity-bar} {capacity}  {status}"),
        ]),
        ("DESKTOP", &[
            ("de", "\u{f1fc}", "DE", ""), ("wm", "\u{f2d0}", "WM", ""), ("theme", "\u{f1fc}", "Theme", ""),
            ("terminal", "\u{f120}", "Terminal", ""), ("terminalfont", "\u{f031}", "Font", ""), ("shell", "\u{f054}", "Shell", ""),
        ]),
        ("STORAGE", &[("disk", "\u{f02ca}", "{name:11}", "{size-percentage-bar} {size-percentage}  {size-used} / {size-total}  {filesystem}")]),
    ];
    let count = groups.iter().map(|g| g.1.len() + 1).sum::<usize>() as f32;
    let mut at = 0.0;
    let mut modules = vec![
        json!({ "type": "title", "format": format!("{{#1;38;2;{}}}{{user-name}}{{#}} {} {{#1;38;2;{}}}{{host-name}}{{#}}", code(accent), paint(quiet, "@"), code(if room.holo { second } else { accent })) }),
        json!({ "type": "custom", "format": format!("{} {}", paint(hue("green"), "Mirai"), paint(quiet, "⚡ reborn from Arch")) }),
    ];
    for (name, rows) in groups {
        modules.extend([json!("break"), title(name, at / count)]);
        at += 1.0;
        for (kind, icon, key, format) in rows {
            let c = if room.holo { mix(accent, second, at / count) } else { accent };
            at += 1.0;
            let mut row = json!({ "type": kind, "key": format!(" {icon}  {key}"), "keyColor": format!("38;2;{}", code(c)) });
            if *kind == "theme" {
                // fastfetch would name GTK's. This one everything follows.
                row["type"] = "custom".into();
                row["format"] = plain(&pack.title, 40).replace('{', "{{").into();
            } else if !format.is_empty() {
                row["format"] = (*format).into();
            }
            modules.push(row);
        }
    }
    // Beside a longer list, about its middle.
    let down = if beside { (modules.len() + 6).saturating_sub(art.len()) / 2 } else { 0 }.clamp(1, 8);
    let mut out = json!({
        "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
        "logo": { "type": "data", "source": art.join("\n"), "position": if beside { "left" } else { "top" }, "padding": { "top": down, "left": 2, "right": 4 } },
        "display": {
            "separator": "  ",
            "color": { "output": hex("foreground") },
            "percent": { "type": ["num", "num-color", "bar"], "width": 4, "color": { "green": hex("green"), "yellow": hex("yellow"), "red": hex("red") } },
            "bar": { "width": 10, "border": null, "char": { "elapsed": "━", "total": "━" }, "color": { "elapsed": hex("accent"), "total": hex("muted") } },
        },
        "modules": modules,
    });
    if room.color {
        // Moves the cursor, which has no place in a file.
        out["display"]["key"] = json!({ "width": 17 });
    }
    out
}

const NOTE: &str = "// Written by Den for the theme. It is written again with every theme.\n// Off: den set desktop:dressFetch false, and your own comes back.\n";

/// Plain `fastfetch` follows the theme, or gets back what the user had.
pub fn dress(pack: &Pack, on: bool, holo: bool) -> std::io::Result<()> {
    dress_in(&crate::config_dir().join("fastfetch"), on.then(|| config(pack, Room { holo, ..Room::default() })).as_ref())
}

fn dress_in(dir: &Path, new: Option<&Value>) -> std::io::Result<()> {
    let file = dir.join("config.jsonc");
    // Usually one. More, if they wrote a new one while an older was kept.
    let kept = |n: usize| dir.join(if n == 1 { "config.before-den.jsonc".to_owned() } else { format!("config.before-den-{n}.jsonc") });
    let count = (1..).take_while(|n| kept(*n).symlink_metadata().is_ok()).count();
    let ours = std::fs::read_to_string(&file).is_ok_and(|t| t.starts_with(NOTE));
    let there = file.symlink_metadata().is_ok();
    match new {
        Some(new) => {
            if there && !ours {
                std::fs::rename(&file, kept(count + 1))?;
            }
            desktop::write(&file, format!("{NOTE}{new:#}\n").as_bytes())
        }
        None if ours && count > 0 => std::fs::rename(kept(count), file),
        None if ours => std::fs::remove_file(file),
        None => Ok(()),
    }
}

/// The terminal behind the output.
fn room() -> Room {
    use std::io::IsTerminal;
    let mut room = Room { holo: crate::style::Style::now().hologram, ..Room::default() };
    let wants = std::env::var_os("NO_COLOR").is_none_or(|v| v.is_empty()) && std::env::var_os("TERM").is_none_or(|t| t != "dumb");
    room.color = std::io::stdout().is_terminal() && wants;
    // SAFETY: the kernel fills this plain struct, or says that it did not.
    let mut size: libc::winsize = unsafe { std::mem::zeroed() };
    if unsafe { libc::ioctl(libc::STDOUT_FILENO, libc::TIOCGWINSZ, &mut size) } == 0 && size.ws_col > 0 && size.ws_row > 0 {
        room.cols = size.ws_col.into();
        let tall = f32::from(size.ws_ypixel) / f32::from(size.ws_row) / (f32::from(size.ws_xpixel) / f32::from(size.ws_col));
        if (1.7..=2.8).contains(&tall) {
            room.tall = tall;
        }
    }
    room
}

/// Becomes fastfetch. The first word may name a theme to try; the rest are
/// options for fastfetch itself. Only comes back if that failed.
pub fn run(args: &[std::ffi::OsString]) -> String {
    use std::os::unix::process::CommandExt;
    let named = args.first().and_then(|a| a.to_str()).filter(|a| !a.starts_with('-'));
    let Some(pack) = packs::resolve(&theme::folders(), named.unwrap_or(&theme::active())).or_else(|| packs::resolve(&theme::folders(), if named.is_some() { "" } else { theme::DEFAULT })) else {
        return format!("there is no theme '{}'; try: den theme list", named.unwrap_or_default());
    };
    let args = &args[usize::from(named.is_some())..];
    let mut command = std::process::Command::new("fastfetch");
    // Someone's own look, which fastfetch takes only alone.
    if !args.iter().any(|a| a == "-c" || a == "--config") {
        let room = room();
        let file: PathBuf = crate::state_dir().join("fetch.jsonc");
        if let Err(e) = desktop::write(&file, config(&pack, room).to_string().as_bytes()) {
            return format!("{}: {e}", file.display());
        }
        command.arg("-c").arg(file);
        if !room.color {
            command.args(["--pipe", "true"]);
        }
    }
    match command.args(args).exec() {
        e if e.kind() == std::io::ErrorKind::NotFound => "this needs fastfetch: sudo pacman -S fastfetch".into(),
        e => format!("fastfetch: {e}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn shipped() -> Vec<Pack> {
        packs::list_in(&[Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../themes")])
    }

    #[test]
    fn every_theme_has_a_drawing_of_its_own() {
        let mut seen = std::collections::HashSet::new();
        for pack in shipped() {
            let lines = logo(&pack, LOGO, Room { color: false, ..Room::default() });
            let ink = lines.iter().flat_map(|l| l.chars()).filter(|c| *c != ' ').count();
            assert!((12..=26).contains(&lines.len()) && ink > 200, "{}: {} lines, {ink} letters", pack.name, lines.len());
            assert!(lines.iter().all(|l| l.chars().count() <= LOGO && !l.contains(ESC)), "{}", pack.name);
            assert!(seen.insert(lines), "{} looks like another", pack.name);
        }
        assert_eq!(seen.len(), 8);
    }

    #[test]
    fn letters_follow_the_shape() {
        // A square that fills its cells, then nothing, on a dark ground.
        let p = image::RgbaImage::from_fn(200, 220, |x, _| image::Rgba([255, 255, 255, if x < 100 || x > 150 { 255 } else { 0 }]));
        let art = draw(&p, [0.0; 3], 10, 2.2);
        assert_eq!(art.len(), 5);
        for line in &art {
            assert!(line[1..4].iter().all(|c| c.0 == '@') && line[6].0 == ' ', "{line:?}");
        }
        let empty = image::RgbaImage::new(64, 64);
        assert!(draw(&empty, [0.0; 3], 10, 2.2).is_empty());
        let same = image::RgbaImage::from_pixel(64, 64, image::Rgba([13, 22, 44, 255]));
        assert!(draw(&same, rgb("#0D162C"), 10, 2.2).is_empty(), "the ground's own colour");
    }

    #[test]
    fn fits_the_terminal_and_cleans_the_title() {
        let mut pack = shipped().remove(0);
        pack.title = "A\u{1b}[31m$1{user}".into();
        pack.logo = String::new(); // falls back to the emblem of Mirai
        let at = |cols, color| config(&pack, Room { cols, color, ..Room::default() });
        assert_eq!((at(120, true)["logo"]["position"].as_str(), at(60, true)["logo"]["position"].as_str()), (Some("left"), Some("top")));
        let text = at(20, false).to_string();
        assert!(!text.contains("\\u001b") && text.contains("$$") && text.contains("$1{{user}"), "{text}");
        assert!(at(20, false)["display"]["key"].is_null());
    }

    #[test]
    fn gives_back_the_look_the_user_had() {
        let dir = std::env::temp_dir().join(format!("den-fetch-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let (file, read) = (dir.join("config.jsonc"), |f: &str| std::fs::read_to_string(dir.join(f)).unwrap());
        dress_in(&dir, None).unwrap();
        assert!(!dir.exists(), "off does nothing");
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(&file, "mine").unwrap();
        dress_in(&dir, Some(&json!({ "a": 1 }))).unwrap();
        dress_in(&dir, Some(&json!({ "a": 2 }))).unwrap();
        assert!(read("config.jsonc").contains("\"a\": 2") && read("config.before-den.jsonc") == "mine");
        dress_in(&dir, None).unwrap();
        assert_eq!(read("config.jsonc"), "mine");
        // One they wrote while an older one is kept.
        std::fs::write(dir.join("config.before-den.jsonc"), "older").unwrap();
        dress_in(&dir, Some(&json!({}))).unwrap();
        assert_eq!((read("config.before-den.jsonc"), read("config.before-den-2.jsonc")), ("older".into(), "mine".into()));
        dress_in(&dir, None).unwrap();
        assert_eq!((read("config.jsonc"), read("config.before-den.jsonc")), ("mine".into(), "older".into()), "the newest comes back");
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
