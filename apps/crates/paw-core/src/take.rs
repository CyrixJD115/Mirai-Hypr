//! Pictures of the screen.

use crate::desk::{self, Desk, Place, Screen, Sort, Thing};
use crate::dress;
use image::RgbaImage;
use serde::{Deserialize, Serialize};
use std::os::fd::AsRawFd;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(tag = "what", rename_all = "lowercase")]
pub enum What {
    /// All screens as they stand beside each other.
    Everything,
    /// By its name; without one the screen in use.
    Screen { name: Option<String> },
    /// By its address; without one the active window.
    Window { id: Option<String> },
    /// Whatever is under the pointer.
    Pointer,
    Panel { id: String },
    Area { place: Place },
}

#[derive(Clone, Copy, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct How {
    pub pointer: bool,
    /// Of a window alone: with the border Hyprland draws, and with room and a shadow around it.
    pub border: bool,
    pub shadow: bool,
    /// Seconds to wait before.
    pub delay: f64,
}

impl Default for How {
    fn default() -> Self {
        Self { pointer: false, border: true, shadow: false, delay: 0.0 }
    }
}

#[derive(Clone)]
pub struct Shot {
    pub image: RgbaImage,
    pub place: Place,
    /// Pixels of the picture for one unit of the desk.
    pub scale: f64,
    /// For the name of the file: the window's program, or the screen.
    pub title: String,
}

/// How long a program may take that asks Hyprland for a picture. It answers with the
/// next frame, and for a window that is on no screen there is never one.
const PATIENCE: Duration = Duration::from_millis(1500);

fn grim(args: &[&str]) -> Result<Child, String> {
    let child = Command::new("grim").args(args).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().map_err(|e| crate::missing("grim", &e))?;
    // A picture goes through in a few pieces instead of a hundred.
    if let Some(out) = &child.stdout {
        // SAFETY: only makes the pipe larger, and it may refuse.
        unsafe { libc::fcntl(out.as_raw_fd(), libc::F_SETPIPE_SZ, 1 << 20) };
    }
    Ok(child)
}

/// What grim answers, or why it does not.
fn answer(mut child: Child) -> Result<Vec<u8>, String> {
    use std::io::Read;
    let (mut out, mut err) = (child.stdout.take().ok_or("no way out")?, child.stderr.take().ok_or("no way out")?);
    let (tell, hear) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        let mut all = Vec::with_capacity(8 << 20);
        let _ = tell.send(out.read_to_end(&mut all).map(|_| all));
    });
    let all = match hear.recv_timeout(PATIENCE) {
        Ok(all) => all.map_err(|e| e.to_string())?,
        Err(_) => {
            let _ = child.kill();
            let _ = child.wait();
            return Err("Hyprland gives no picture of it".into());
        }
    };
    if child.wait().is_ok_and(|s| s.success()) {
        return Ok(all);
    }
    let mut said = String::new();
    let _ = err.read_to_string(&mut said);
    Err(if said.trim().is_empty() { "grim did not work".into() } else { format!("grim: {}", said.trim()) })
}

/// The simplest format there is, which costs next to nothing to write and read.
pub fn ppm(data: &[u8]) -> Option<RgbaImage> {
    let (mut at, mut words) = (0, [0usize; 3]);
    if data.get(..2)? != b"P6" {
        return None;
    }
    at += 2;
    for word in &mut words {
        while data.get(at)?.is_ascii_whitespace() { at += 1 }
        while let Some(d) = data.get(at).filter(|d| d.is_ascii_digit()) {
            *word = *word * 10 + usize::from(d - b'0');
            at += 1;
        }
    }
    let [w, h, most] = words;
    let data = data.get(at + 1..)?;
    // More than 255 shades take two bytes, the larger first.
    let step = if most > 255 { 2 } else { 1 };
    let data = data.get(..w.checked_mul(h)?.checked_mul(3 * step)?)?;
    let mut out = vec![255u8; w * h * 4];
    if step == 1 {
        for (o, i) in out.chunks_exact_mut(4).zip(data.chunks_exact(3)) {
            o[..3].copy_from_slice(i);
        }
    } else {
        for (o, i) in out.chunks_exact_mut(4).zip(data.chunks_exact(6)) {
            for c in 0..3 {
                o[c] = ((usize::from(i[c * 2]) << 8 | usize::from(i[c * 2 + 1])) * 255 / most) as u8;
            }
        }
    }
    RgbaImage::from_raw(w as u32, h as u32, out)
}

/// These screens as they are now, all at the same time.
pub fn screens<'a>(of: impl IntoIterator<Item = &'a Screen>, pointer: bool) -> Result<Vec<(Place, RgbaImage)>, String> {
    let pointer: &[&str] = if pointer { &["-c"] } else { &[] };
    let began: Vec<(Place, Child)> = of.into_iter().map(|s| Ok((s.place, grim(&[pointer, &["-t", "ppm", "-o", &s.name, "-"]].concat())?))).collect::<Result<_, String>>()?;
    std::thread::scope(|t| {
        let all: Vec<_> = began.into_iter().map(|(p, child)| t.spawn(move || Ok((p, ppm(&answer(child)?).ok_or("grim gave no picture")?)))).collect();
        all.into_iter().map(|a| a.join().map_err(|_| "the picture broke".to_owned())?).collect()
    })
}

/// Rows from one picture into another. Whole rows at once: a picture of every screen has
/// millions of pixels.
fn rows(from: &RgbaImage, (x, y): (u32, u32), to: &mut RgbaImage, (tx, ty): (u32, u32), (w, h): (u32, u32)) {
    let (wide, broad, long) = (from.width() as usize * 4, to.width() as usize * 4, w as usize * 4);
    let (from, to): (&[u8], &mut [u8]) = (from, to);
    for row in 0..h as usize {
        let a = (y as usize + row) * wide + x as usize * 4;
        let b = (ty as usize + row) * broad + tx as usize * 4;
        to[b..b + long].copy_from_slice(&from[a..a + long]);
    }
}

/// Larger, for a screen beside a finer one. The `image` crate takes seconds for a whole screen.
fn grown(im: &RgbaImage, (w, h): (u32, u32)) -> RgbaImage {
    // Where each new pixel lies between two old ones, and how far from the first, of 256.
    let between = |new: u32, old: u32| -> Vec<(usize, usize, u32)> {
        (0..new).map(|i| {
            let at = ((f64::from(i) + 0.5) * f64::from(old) / f64::from(new) - 0.5).clamp(0.0, f64::from(old - 1));
            (at as usize, (at as usize + 1).min(old as usize - 1), (at.fract() * 256.0) as u32)
        }).collect()
    };
    let (across, down) = (between(w, im.width()), between(h, im.height()));
    let (wide, from) = (im.width() as usize * 4, im.as_raw());
    let mut out = RgbaImage::new(w, h);
    let mut line = vec![0u32; wide];
    for (to, (a, b, far)) in out.chunks_exact_mut(w as usize * 4).zip(down) {
        for ((l, a), b) in line.iter_mut().zip(&from[a * wide..][..wide]).zip(&from[b * wide..][..wide]) {
            *l = u32::from(*a) * (256 - far) + u32::from(*b) * far;
        }
        for (p, (a, b, far)) in to.chunks_exact_mut(4).zip(&across) {
            for (c, v) in p.iter_mut().enumerate() {
                *v = ((line[a * 4 + c] * (256 - far) + line[b * 4 + c] * far) >> 16) as u8;
            }
        }
    }
    out
}

/// A place on the desk out of the pictures of its screens, and how many pixels of it
/// are one unit of the desk. As sharp as the sharpest screen it touches; where
/// no screen is, there is nothing.
pub fn cut(parts: &[(Place, RgbaImage)], place: Place) -> Result<(RgbaImage, f64), String> {
    let scale = |(p, im): &(Place, RgbaImage)| f64::from(im.width()) / p.w.max(1.0);
    let hit: Vec<_> = parts.iter().filter_map(|part| Some((part, part.0.within(&place)?))).collect();
    let edges = |from: f64, to: f64, scale: f64, max: u32| {
        let at = |v: f64| (v * scale).round().clamp(0.0, f64::from(max)) as u32;
        let first = at(from).min(max.saturating_sub(1));
        (first, (at(to).max(first + 1) - first).min(max - first))
    };
    let of = |part: &(Place, RgbaImage), seen: Place| {
        let ((p, im), s) = (part, scale(part));
        let ((x, w), (y, h)) = (edges(seen.x - p.x, seen.x - p.x + seen.w, s, im.width()), edges(seen.y - p.y, seen.y - p.y + seen.h, s, im.height()));
        let mut out = RgbaImage::new(w, h);
        rows(im, (x, y), &mut out, (0, 0), (w, h));
        out
    };
    match &hit[..] {
        [] => Err("there is no screen there".into()),
        // The most common one stays exactly as it was on the screen.
        [(part, seen)] => Ok((of(part, *seen), scale(part))),
        _ => {
            let s = hit.iter().map(|(p, _)| scale(p)).fold(0.0, f64::max);
            let whole = Place::around(hit.iter().map(|h| h.1));
            let mut out = RgbaImage::new((whole.w * s).round().max(1.0) as u32, (whole.h * s).round().max(1.0) as u32);
            for (part, seen) in &hit {
                let ((x, w), (y, h)) = (edges(seen.x - whole.x, seen.x - whole.x + seen.w, s, out.width()), edges(seen.y - whole.y, seen.y - whole.y + seen.h, s, out.height()));
                if *seen == part.0 && part.1.dimensions() == (w, h) {
                    rows(&part.1, (0, 0), &mut out, (x, y), (w, h));
                    continue;
                }
                let mut im = of(part, *seen);
                if im.dimensions() != (w, h) {
                    im = grown(&im, (w, h));
                }
                rows(&im, (0, 0), &mut out, (x, y), (w, h));
            }
            Ok((out, s))
        }
    }
}

fn wait_file() -> PathBuf {
    crate::runtime_dir().join("wait.json")
}

/// Counts down before a picture or a film. `false` when it was called off, by `quit` or
/// from anywhere else with `cancel`. The island shows it.
pub fn wait(seconds: f64, quit: &AtomicBool) -> bool {
    if seconds <= 0.0 {
        return !quit.load(Ordering::Relaxed);
    }
    let (file, whole) = (wait_file(), Duration::from_secs_f64(seconds.min(60.0)));
    let until = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default() + whole;
    let note = format!("{{\"until\": {}, \"pid\": {}}}\n", until.as_millis(), std::process::id());
    let noted = den_core::desktop::write(&file, note.as_bytes()).is_ok();
    let (end, mut go) = (Instant::now() + whole, true);
    // Without its note, or with that of another, this one is not wanted any more.
    let wanted = || !noted || std::fs::read(&file).is_ok_and(|now| now == note.as_bytes());
    while go && Instant::now() < end {
        std::thread::sleep((end - Instant::now()).min(Duration::from_millis(40)));
        go = !quit.load(Ordering::Relaxed) && wanted();
    }
    if wanted() {
        let _ = std::fs::remove_file(&file);
    }
    go
}

/// Is something being waited for? Then it does not happen.
pub fn cancel() -> bool {
    std::fs::remove_file(wait_file()).is_ok()
}

/// What `What` means now: a place on the screens, or a window.
pub enum Found {
    Place(Place, String),
    Window(Thing),
}

/// The shell knows what is seen of its panels. Nothing else needs to wait for its answer.
pub fn desk_for(what: &What) -> Result<Desk, String> {
    if matches!(what, What::Pointer | What::Panel { .. }) { desk::look() } else { desk::quick() }
}

pub fn find(what: &What, desk: &Desk) -> Result<Found, String> {
    let thing = |t: &Thing| if t.sort == Sort::Window { Found::Window(t.clone()) } else { Found::Place(t.place, t.title.clone()) };
    Ok(match what {
        What::Everything => Found::Place(desk.all, "Desk".into()),
        What::Screen { name: None } => desk.screen().map(|s| Found::Place(s.place, s.name.clone())).ok_or("there is no screen")?,
        What::Screen { name: Some(n) } => desk.screens.iter().find(|s| s.name == *n).map(|s| Found::Place(s.place, s.name.clone())).ok_or_else(|| format!("there is no screen \u{201C}{n}\u{201D}"))?,
        What::Window { id } => {
            let clients = den_core::hypr::json("clients")?;
            let id = match id {
                Some(id) => id.clone(),
                None => den_core::hypr::json("activewindow")?["address"].as_str().ok_or("no window is active")?.to_owned(),
            };
            // Also one that is not to be seen: it is asked for by itself.
            let c = clients.as_array().into_iter().flatten().find(|c| c["address"] == *id).ok_or("that window is not there any more")?;
            Found::Window(desk::window(c, desk))
        }
        What::Panel { id } => desk.panel(id).map(thing).ok_or("that panel is not there any more")?,
        What::Pointer => {
            let at = den_core::hypr::json("cursorpos")?;
            desk.at(at["x"].as_f64().unwrap_or(0.0), at["y"].as_f64().unwrap_or(0.0)).map(thing).ok_or("there is nothing under the pointer")?
        }
        What::Area { place } => Found::Place(*place, "Area".into()),
    })
}

/// Hyprland leaves the pointer out of a window's picture. It is what differs between two
/// pictures of the screen around it, one with it and one without.
fn point(im: &mut RgbaImage, window: &Thing, whole: Place, desk: &Desk) {
    let Ok(at) = den_core::hypr::json("cursorpos") else { return };
    let (x, y) = (at["x"].as_f64().unwrap_or(f64::MIN), at["y"].as_f64().unwrap_or(f64::MIN));
    // It may be over another window that lies above this one.
    if desk.at(x, y).is_none_or(|t| t.id != window.id) {
        return;
    }
    let Some(around) = (Place { x: x - 48.0, y: y - 48.0, w: 96.0, h: 96.0 }).within(&window.place) else { return };
    let look = |pointer| cut(&screens(desk.screens.iter().filter(|s| s.place.has(x, y)), pointer)?, around);
    let (Ok((with, scale)), Ok((without, _))) = (look(true), look(false)) else { return };
    let own = f64::from(im.width()) / whole.w.max(1.0);
    if with.dimensions() != without.dimensions() || (own - scale).abs() > 0.01 {
        return;
    }
    let from = [(around.x - whole.x) * scale, (around.y - whole.y) * scale].map(|v| v.round().max(0.0) as u32);
    for (px, py, p) in with.enumerate_pixels().filter(|(x, y, p)| without.get_pixel(*x, *y) != *p) {
        if let Some(to) = im.get_pixel_mut_checked(px + from[0], py + from[1]) {
            *to = *p;
        }
    }
}

pub fn take(what: &What, how: &How) -> Result<Shot, String> {
    if !wait(how.delay, &AtomicBool::new(false)) {
        return Err("called off".into());
    }
    let desk = desk_for(what)?;
    let part = |place: Place, title: String| {
        let touched = desk.screens.iter().filter(|s| s.place.within(&place).is_some());
        let (image, scale) = cut(&screens(touched, how.pointer)?, place)?;
        Ok(Shot { image, place: place.within(&desk.all).unwrap_or(place), scale, title })
    };
    match find(what, &desk)? {
        Found::Place(place, title) => part(place, title),
        Found::Window(t) => {
            let about = dress::Window::ask(&t.id)?;
            let alone = || -> Result<RgbaImage, String> {
                let png = answer(grim(&["-T", &about.stable, "-t", "png", "-l", "1", "-"])?)?;
                let mut image = image::load_from_memory(&png).map(|i| i.to_rgba8()).map_err(|e| e.to_string())?;
                if how.pointer {
                    point(&mut image, &t, about.place, &desk);
                }
                Ok(image)
            };
            let (image, place) = match alone() {
                Ok(image) => (image, about.place),
                Err(_) if t.place.w < 1.0 => return Err("that window is on no screen, so there is no picture of it".into()),
                // An older Hyprland or grim: as it is seen on the screen.
                Err(_) => part(t.place, String::new()).map(|s| (s.image, t.place))?,
            };
            let scale = f64::from(image.width()) / place.w.max(1.0);
            let (image, more) = dress::dress(image, scale, &about, how.border, how.shadow);
            let place = Place { x: place.x - more, y: place.y - more, w: place.w + more * 2.0, h: place.h + more * 2.0 };
            Ok(Shot { image, place, scale, title: t.app })
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::Rgba;

    fn plain(w: u32, h: u32, c: [u8; 3]) -> RgbaImage {
        RgbaImage::from_pixel(w, h, Rgba([c[0], c[1], c[2], 255]))
    }

    #[test]
    fn grims_plain_pictures() {
        let im = ppm(b"P6\n2 1\n255\n\x01\x02\x03\xff\x00\x10").unwrap();
        assert_eq!(im.into_raw(), [1, 2, 3, 255, 255, 0, 16, 255]);
        // Ten bits for a colour, as HDR screens have.
        let im = ppm(b"P6 1 1 1023\n\x03\xff\x02\x00\x00\x00").unwrap();
        assert_eq!(im.into_raw(), [255, 127, 0, 255]);
        for bad in [&b""[..], b"P5\n1 1\n255\n\0\0\0", b"P6\n2 2\n255\n\0", b"P6\n99999999999 99999999999 255\n"] {
            assert!(ppm(bad).is_none());
        }
    }

    #[test]
    fn areas_over_screens_of_any_scale() {
        // On the left at twice the size, on the right half a screen lower and as it is.
        let left = (Place { x: -100.0, y: 0.0, w: 100.0, h: 50.0 }, plain(200, 100, [255, 0, 0]));
        let right = (Place { x: 0.0, y: 25.0, w: 80.0, h: 60.0 }, plain(80, 60, [0, 0, 255]));
        let both = [left, right];
        let (im, s) = cut(&both, Place { x: -100.0, y: 0.0, w: 10.0, h: 20.0 }).unwrap();
        assert_eq!((im.dimensions(), s), ((20, 40), 2.0));
        let (im, s) = cut(&both, Place { x: 70.0, y: 80.0, w: 100.0, h: 100.0 }).unwrap();
        assert_eq!((im.dimensions(), s), ((10, 5), 1.0), "what hangs over the edge is left away");
        let (im, s) = cut(&both, Place { x: -10.0, y: 0.0, w: 20.0, h: 50.0 }).unwrap();
        assert_eq!((im.dimensions(), s), ((40, 100), 2.0));
        assert_eq!((im.get_pixel(5, 5).0, im.get_pixel(30, 80).0, im.get_pixel(30, 5).0), ([255, 0, 0, 255], [0, 0, 255, 255], [0; 4]), "nothing where there is no screen");
        let mut two = plain(2, 1, [0, 0, 0]);
        two.put_pixel(1, 0, Rgba([200, 100, 0, 255]));
        assert_eq!(grown(&two, (4, 2)).pixels().take(4).map(|p| p[0]).collect::<Vec<_>>(), [0, 50, 150, 200]);
        assert!(cut(&both, Place { x: 500.0, y: 0.0, w: 5.0, h: 5.0 }).is_err());
        // One and a half: the edges fall on whole pixels.
        let odd = [(Place { x: 0.0, y: 0.0, w: 100.0, h: 100.0 }, plain(150, 150, [9; 3]))];
        assert_eq!(cut(&odd, Place { x: 1.0, y: 1.0, w: 3.0, h: 1.0 }).unwrap().0.dimensions(), (4, 1));
        assert_eq!(cut(&odd, Place { x: 99.9, y: 99.9, w: 0.1, h: 0.1 }).unwrap().0.dimensions(), (1, 1), "never nothing");
    }

    #[test]
    fn a_wait_can_be_called_off() {
        let _one = crate::tests::own_runtime_dir();
        let quit = AtomicBool::new(false);
        assert!(wait(0.0, &quit) && wait(0.05, &quit) && !cancel());
        std::thread::scope(|t| {
            let long = t.spawn(|| wait(30.0, &AtomicBool::new(false)));
            while !cancel() { std::thread::sleep(Duration::from_millis(5)) }
            assert!(!long.join().unwrap());
            let long = t.spawn(|| wait(30.0, &quit));
            std::thread::sleep(Duration::from_millis(20));
            quit.store(true, Ordering::Relaxed);
            assert!(!long.join().unwrap());
        });
        assert!(!wait_file().exists());
    }
}
