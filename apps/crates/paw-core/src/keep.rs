//! Where pictures and films go: into a file, to the clipboard, or away.

use crate::Choices;
use crate::choice::Format;
use image::{DynamicImage, ImageFormat, Rgb, RgbImage, RgbaImage};
use serde::Serialize;
use std::fs::OpenOptions;
use std::io::{Cursor, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::UNIX_EPOCH;

pub fn png(im: &RgbaImage) -> Result<Vec<u8>, String> {
    encode(im, Format::Png, 100)
}

fn encode(im: &RgbaImage, format: Format, quality: u8) -> Result<Vec<u8>, String> {
    let mut out = Cursor::new(vec![]);
    match format {
        Format::Png => im.write_to(&mut out, ImageFormat::Png),
        Format::Webp => im.write_to(&mut out, ImageFormat::WebP),
        Format::Jpeg => {
            // It has no see-through. White is what a page has behind a picture.
            let flat = RgbImage::from_fn(im.width(), im.height(), |x, y| {
                let [r, g, b, a] = im.get_pixel(x, y).0;
                Rgb([r, g, b].map(|c| ((u32::from(c) * u32::from(a) + 255 * (255 - u32::from(a))) / 255) as u8))
            });
            DynamicImage::ImageRgb8(flat).write_with_encoder(image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, quality))
        }
    }.map_err(|e| e.to_string())?;
    Ok(out.into_inner())
}

pub fn copy(im: &RgbaImage) -> Result<(), String> {
    crate::feed("wl-copy", &["--type", "image/png"], &png(im)?).map(|_| ())
}

pub fn copy_words(text: &str) -> Result<(), String> {
    crate::feed("wl-copy", &["--type", "text/plain"], text.as_bytes()).map(|_| ())
}

/// The file itself, for a file manager or a chat.
pub fn copy_file(file: &Path) -> Result<(), String> {
    crate::feed("wl-copy", &["--type", "text/uri-list"], format!("{}\r\n", address(file)).as_bytes()).map(|_| ())
}

/// `file:///home/…`, with everything but the plainest letters written as numbers.
fn address(file: &Path) -> String {
    use std::os::unix::ffi::OsStrExt;
    let plain = |b: &u8| b.is_ascii_alphanumeric() || b"/-_.~".contains(b);
    let path: String = file.as_os_str().as_bytes().iter().map(|b| if plain(b) { char::from(*b).to_string() } else { format!("%{b:02X}") }).collect();
    format!("file://{path}")
}

/// Words from anywhere as a part of a file's name.
fn tame(words: &str) -> String {
    let plain: String = words.chars().map(|c| if c.is_control() || "/\\:*?\"<>|".contains(c) { ' ' } else { c }).collect();
    let plain = plain.split_whitespace().collect::<Vec<_>>().join(" ");
    plain.trim_matches(['.', ' ']).chars().take(60).collect()
}

/// The user's pattern with what stands for its names. A `/` in it makes folders.
fn named(pattern: &str, title: &str, size: Option<(u32, u32)>, now: &str) -> PathBuf {
    let (date, time) = now.split_once('_').unwrap_or((now, ""));
    let (day, clock): (Vec<&str>, Vec<&str>) = (date.split('-').collect(), time.split('-').collect());
    let part = |of: &[&str], n: usize| of.get(n).copied().unwrap_or_default().to_owned();
    let mut out = pattern.to_owned();
    for (name, with) in [
        ("{date}", date.to_owned()), ("{time}", time.to_owned()), ("{app}", tame(title)), ("{size}", size.map(|(w, h)| format!("{w}x{h}")).unwrap_or_default()),
        ("{year}", part(&day, 0)), ("{month}", part(&day, 1)), ("{day}", part(&day, 2)), ("{hour}", part(&clock, 0)), ("{minute}", part(&clock, 1)), ("{second}", part(&clock, 2)),
    ] {
        out = out.replace(name, &with);
    }
    let parts: PathBuf = out.split('/').map(|p| p.trim().trim_start_matches('.')).filter(|p| !p.is_empty()).map(|p| p.replace('\0', "").chars().take(180).collect::<String>()).collect();
    if parts.as_os_str().is_empty() { now.into() } else { parts }
}

pub(crate) fn name_for(title: &str, size: Option<(u32, u32)>) -> Result<PathBuf, String> {
    let now = String::from_utf8_lossy(&crate::run("date", &["+%Y-%m-%d_%H-%M-%S"])?).trim().to_owned();
    Ok(named(&Choices::read().name, title, size, &now))
}

/// A new, empty file of that name, or of the next one that is free. So nobody else takes it.
pub(crate) fn free(dir: &Path, name: &Path, ending: &str) -> Result<PathBuf, String> {
    let whole = dir.join(name);
    let (dir, stem) = (whole.parent().unwrap_or(dir), whole.file_name().unwrap_or_default().to_string_lossy().into_owned());
    std::fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    for n in 1.. {
        let file = dir.join(if n == 1 { format!("{stem}.{ending}") } else { format!("{stem}_{n}.{ending}") });
        match OpenOptions::new().write(true).create_new(true).open(&file) {
            Ok(_) => return Ok(file),
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {}
            Err(e) => return Err(format!("{}: {e}", file.display())),
        }
    }
    unreachable!("there is always a next number")
}

/// Under a name of its own, never over another file. `title` is what it shows.
pub fn save(im: &RgbaImage, title: &str) -> Result<PathBuf, String> {
    let c = Choices::read();
    let data = encode(im, c.format, c.quality)?;
    let file = free(&c.folder, &name_for(title, Some(im.dimensions()))?, c.format.ending())?;
    std::fs::write(&file, data).map_err(|e| {
        let _ = std::fs::remove_file(&file);
        format!("{}: {e}", file.display())
    })?;
    Ok(file)
}

/// Where the user wants it, in the format its ending says. Asking before another file is lost
/// is up to whoever lets the name be chosen.
pub fn save_as(im: &RgbaImage, file: &Path) -> Result<(), String> {
    let ending = file.extension().map(|e| e.to_string_lossy().to_lowercase());
    let format = match ending.as_deref() {
        Some("png") => Format::Png,
        Some("jpg" | "jpeg") => Format::Jpeg,
        Some("webp") => Format::Webp,
        _ => return Err("its name has to end in .png, .jpg or .webp".into()),
    };
    let data = encode(im, format, Choices::read().quality)?;
    // All of it or nothing: what was there stays until this is whole.
    let part = file.with_file_name(format!(".{}.part", file.file_name().unwrap_or_default().to_string_lossy()));
    let write = || -> std::io::Result<()> {
        std::fs::File::create(&part)?.write_all(&data)?;
        std::fs::rename(&part, file)
    };
    write().map_err(|e| {
        let _ = std::fs::remove_file(&part);
        format!("{}: {e}", file.display())
    })
}

/// A picture or film that was kept.
#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Kept {
    pub file: PathBuf,
    /// Seconds since 1970.
    pub at: u64,
    pub film: bool,
    pub bytes: u64,
}

/// The newest pictures and films in the chosen folders, also those of other programs.
pub fn recent(n: usize) -> Vec<Kept> {
    let c = Choices::read();
    let mut all = vec![];
    // Two levels below, for patterns like `{year}/{month}/{date}`.
    look(&c.folder, false, 2, &mut all);
    look(&c.films, true, 2, &mut all);
    all.sort_by(|a, b| (b.at, &b.file).cmp(&(a.at, &a.file)));
    all.dedup_by(|a, b| a.file == b.file);
    all.truncate(n);
    all
}

/// GIF and WebP can be both; there the folder decides.
fn look(dir: &Path, films: bool, deep: u8, all: &mut Vec<Kept>) {
    for e in std::fs::read_dir(dir).into_iter().flatten().flatten() {
        let (file, Ok(about)) = (e.path(), e.metadata()) else { continue };
        if e.file_name().to_string_lossy().starts_with('.') {
            continue;
        }
        if about.is_dir() {
            if deep > 0 { look(&file, films, deep - 1, all) }
            continue;
        }
        let ending = file.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
        let film = match ending.as_str() {
            "png" | "jpg" | "jpeg" => false,
            "mp4" | "webm" | "mkv" | "mov" => true,
            "gif" | "webp" => films,
            _ => continue,
        };
        // An empty one is still being made.
        if about.len() > 0 {
            let at = about.modified().ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map_or(0, |d| d.as_secs());
            all.push(Kept { file, at, film, bytes: about.len() });
        }
    }
}

/// A small picture of a film, kept in the cache.
pub fn thumb(film: &Path) -> Result<PathBuf, String> {
    use std::hash::{DefaultHasher, Hash, Hasher};
    let about = film.metadata().map_err(|e| format!("{}: {e}", film.display()))?;
    let mut key = DefaultHasher::new();
    (film, about.len(), about.modified().ok()).hash(&mut key);
    let dir = cache_dir().join("thumbs");
    let file = dir.join(format!("{:016x}.jpg", key.finish()));
    if !file.is_file() {
        std::fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
        let part = file.with_extension("part");
        let done = Command::new("ffmpeg").args(["-nostdin", "-v", "error", "-y", "-i"]).arg(film).args(["-frames:v", "1", "-vf", "scale=480:-2", "-f", "mjpeg"]).arg(&part)
            .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status().map_err(|e| crate::missing("ffmpeg", &e))?;
        if !done.success() || std::fs::rename(&part, &file).is_err() {
            return Err("there is no picture in it".into());
        }
    }
    Ok(file)
}

pub(crate) fn cache_dir() -> PathBuf {
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    set("XDG_CACHE_HOME").or_else(|| set("HOME").map(|h| h.join(".cache"))).unwrap_or_default().join("pawprint")
}

/// Where the user can still get it back.
pub fn trash(file: &Path) -> Result<(), String> {
    let out = Command::new("gio").arg("trash").arg("--").arg(file).stdin(Stdio::null()).output().map_err(|e| crate::missing("gio", &e))?;
    if out.status.success() { Ok(()) } else { Err(String::from_utf8_lossy(&out.stderr).trim().trim_start_matches("gio: ").to_owned()) }
}

/// Its folder in the file manager, with it chosen if the file manager can.
pub fn show(file: &Path) -> Result<(), String> {
    let list = format!("['{}']", address(file));
    let to = ["call", "--session", "--timeout", "5", "--dest", "org.freedesktop.FileManager1", "--object-path", "/org/freedesktop/FileManager1", "--method", "org.freedesktop.FileManager1.ShowItems", &list, ""];
    if crate::run("gdbus", &to).is_ok() {
        return Ok(());
    }
    open(file.parent().unwrap_or(file))
}

/// With the program for such files.
pub fn open(file: &Path) -> Result<(), String> {
    let mut child = Command::new("xdg-open").arg(file).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| crate::missing("xdg-open", &e))?;
    std::thread::spawn(move || child.wait());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::Rgba;

    #[test]
    fn names_by_a_pattern() {
        let n = |p: &str, t: &str| named(p, t, Some((640, 480)), "2026-12-31_14-02-03").to_string_lossy().into_owned();
        assert_eq!(n("{date}_{time}", ""), "2026-12-31_14-02-03");
        assert_eq!(n("{app} {size} {hour}h{minute}", "kitty"), "kitty 640x480 14h02");
        assert_eq!(n("{year}/{month}/{day} {second}", ""), "2026/12/31 03");
        assert_eq!(n("{app}", "../../etc/pass:wd\n\u{7}x"), "etc pass wd x", "a title makes no folders");
        assert_eq!(n("../../{date}", ""), "2026-12-31", "nor leads anywhere else");
        assert_eq!(n("/etc/{date}", ""), "etc/2026-12-31");
        assert_eq!(n("{app}", ""), "2026-12-31_14-02-03", "never nothing");
        assert!(n("{app}", &"x".repeat(900)).len() < 200);
    }

    #[test]
    fn nothing_is_written_over() {
        let dir = std::env::temp_dir().join(format!("paw-free-{}", std::process::id()));
        let name = Path::new("a.b/shot 1.5");
        let all: Vec<PathBuf> = (0..3).map(|_| free(&dir, name, "png").unwrap()).collect();
        assert_eq!(all, ["shot 1.5.png", "shot 1.5_2.png", "shot 1.5_3.png"].map(|f| dir.join("a.b").join(f)));
        let mut im = RgbaImage::from_pixel(4, 4, Rgba([10, 20, 30, 255]));
        im.put_pixel(0, 0, Rgba([0, 0, 0, 0]));
        for (name, clear) in [("x.png", true), ("x.webp", true), ("x.JPG", false)] {
            save_as(&im, &dir.join(name)).unwrap();
            let back = image::ImageReader::open(dir.join(name)).unwrap().with_guessed_format().unwrap().decode().unwrap().to_rgba8();
            assert_eq!((back.dimensions(), back.get_pixel(0, 0)[3] == 0), ((4, 4), clear), "{name}");
        }
        assert!(save_as(&im, &dir.join("x.bmp")).is_err() && save_as(&im, &dir.join("no/x.png")).is_err());
        assert_eq!(std::fs::read_dir(&dir).unwrap().count(), 4, "no halves are left");
        let mut found = vec![];
        look(&dir, true, 2, &mut found);
        assert_eq!((found.len(), found.iter().filter(|k| k.film).count()), (3, 1), "empty ones are not there yet");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn addresses_of_files() {
        assert_eq!(address(Path::new("/a b/ü'%.png")), "file:///a%20b/%C3%BC%27%25.png");
    }
}
