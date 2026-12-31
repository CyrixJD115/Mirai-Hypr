//! Screenshots: Pawprint's shortcuts and settings, the film that is being made, and
//! the last pictures and films. Pawprint itself does the work.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::{paw, when};
use paw_core::{Choices, keep, read, record};
use rt::{App, Handle};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::{Arc, OnceLock};
use std::time::UNIX_EPOCH;

/// Four rows on a wide window.
const SHOWN: usize = 16;

#[derive(Default)]
struct Shots {
    window: OnceLock<Handle>,
}

impl Page for Shots {
    fn open(&self, _den: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let c = Choices::read();
        // When something in the folders changed, the window asks for them again.
        let stamp: Vec<u128> = [&c.folder, &c.films].iter().map(|d| d.metadata().and_then(|m| m.modified()).ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map_or(0, |t| t.as_millis())).collect();
        let film = record::now().map(|f| json!({ "name": name(&f.file), "since": f.since, "held": f.held, "at": f.at, "paused": f.paused, "finishing": f.finishing, "done": f.done, "bytes": record::size(&f) }));
        let ways: Vec<Value> = paw::offers(den.store.binds()).iter().map(|o| json!({ "name": o.name, "command": o.command, "keys": keys(&o.keys), "there": o.there, "instead": o.instead, "moves": keys(&o.moves) })).collect();
        rt.set("shots", json!({ "ways": ways, "stamp": format!("{stamp:?} {:?} {:?}", c.folder, c.films), "film": film, "folder": short(&c.folder), "films": short(&c.films) }));
    }

    fn follow(&self, _den: &Den) -> Vec<PathBuf> {
        let c = Choices::read();
        vec![c.folder, c.films, paw_core::runtime_dir().join("film.json")]
    }
}

fn name(file: &Path) -> String {
    file.file_name().unwrap_or_default().to_string_lossy().into_owned()
}

/// A path as people write it.
fn short(path: &Path) -> String {
    let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
    path.strip_prefix(&home).map_or_else(|_| path.display().to_string(), |p| format!("~/{}", p.display()))
}

/// `SUPER + SHIFT + R` as people write it: `Super+Shift+R`.
fn keys(all: &str) -> String {
    let one = |k: &str| k.chars().take(1).chain(k.chars().skip(1).flat_map(char::to_lowercase)).collect::<String>();
    all.split('+').map(|k| one(k.trim())).collect::<Vec<_>>().join("+")
}

fn size(bytes: u64) -> String {
    let n = bytes as f64;
    if n >= 1e6 { format!("{:.1} MB", n / 1e6) } else { format!("{:.0} KB", (n / 1e3).max(1.0)) }
}

/// The newest first, with a small picture of each film.
fn recent() -> Vec<Value> {
    // `when` counts minutes on the clock on the wall, files count them in Greenwich.
    let real = std::time::SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
    let shift = when::now() - i64::try_from(real / 60).unwrap_or(0);
    keep::recent(SHOWN).into_iter().map(|k| {
        let at = i64::try_from(k.at / 60).unwrap_or(0) + shift;
        let thumb = if k.film { keep::thumb(&k.file).unwrap_or_default() } else { k.file.clone() };
        json!({ "file": k.file, "name": name(&k.file), "when": when::said(at, when::now()), "film": k.film, "size": size(k.bytes), "thumb": thumb, "at": k.at })
    }).collect()
}

/// Tesseract's names of languages, as people call them, and what the system calls them.
const LANGUAGES: [(&str, &str, &str); 24] = [
    ("eng", "English", "en"), ("deu", "Deutsch", "de"), ("fra", "Français", "fr"), ("spa", "Español", "es"), ("ita", "Italiano", "it"), ("por", "Português", "pt"),
    ("nld", "Nederlands", "nl"), ("pol", "Polski", "pl"), ("ces", "Čeština", "cs"), ("swe", "Svenska", "sv"), ("dan", "Dansk", "da"), ("nor", "Norsk", "nb"), ("fin", "Suomi", "fi"),
    ("tur", "Türkçe", "tr"), ("ukr", "Українська", "uk"), ("rus", "Русский", "ru"), ("ell", "Ελληνικά", "el"), ("heb", "עברית", "he"), ("ara", "العربية", "ar"),
    ("ind", "Indonesia", "id"), ("vie", "Tiếng Việt", "vi"), ("jpn", "日本語", "ja"), ("kor", "한국어", "ko"), ("chi_sim", "简体中文", "zh"),
];

/// What words can be read in, and how to get the system's own language if it is not there.
fn languages() -> Value {
    let all = match read::languages() {
        Ok(all) => all,
        Err(e) => return json!({ "all": [], "missing": "", "get": "sudo pacman -S tesseract tesseract-data-eng", "wrong": e.split(". ").next().unwrap_or(&e) }),
    };
    let called = |code: &str| LANGUAGES.iter().find(|l| l.0 == code).map_or_else(|| code.to_owned(), |l| l.1.to_owned());
    let system = ["LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"].iter().find_map(|k| std::env::var(k).ok().filter(|v| !v.is_empty())).unwrap_or_default();
    let own = LANGUAGES.iter().find(|l| system.split(['_', '.', ':']).next() == Some(l.2)).filter(|l| !all.iter().any(|a| a == l.0));
    json!({ "all": all.iter().map(|l| called(l)).collect::<Vec<_>>(), "missing": own.map_or("", |l| l.1), "get": own.map(|l| format!("sudo pacman -S tesseract-data-{}", l.0)).unwrap_or_default(), "wrong": "" })
}

/// Pawprint, beside this program or in PATH.
fn program() -> PathBuf {
    std::env::current_exe().ok().map(|p| p.with_file_name("pawprint")).filter(|p| p.is_file()).unwrap_or_else(|| "pawprint".into())
}

fn there() -> bool {
    program().is_absolute() || den_core::extras::has("pawprint")
}

fn start(words: &[String]) -> Result<(), String> {
    let mut child = Command::new(program()).args(words).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|_| "Pawprint is not installed")?;
    std::thread::spawn(move || child.wait());
    Ok(())
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Shots::default());
    all.push(("Screenshots", page.clone()));
    let app = app.state("shots", json!({ "ways": [], "stamp": "", "film": null, "folder": "", "films": "" })).state("shotsAbout", Value::Null).list("shotsLast", "file", Vec::<Value>::new());
    let app = s.on(app, "shots.add", |den, command: String| {
        let offer = paw::offers(den.store.binds()).into_iter().find(|o| o.command == command).ok_or("Pawprint has no such command")?;
        let all = paw::add(den.store.binds(), &command)?;
        den.store.set_binds(&format!("Shortcut {}", offer.keys), &all)?;
        let new = keys(&offer.keys);
        Ok(match (offer.instead.as_str(), keys(&offer.moves).as_str()) {
            ("", _) => format!("{new} is there."),
            (gone, "") => format!("{new} is there. {gone} has no keys now."),
            (gone, to) => format!("{new} is there. {gone} moved to {to}."),
        })
    });
    // `true` also looks at what does not change while the page is open.
    let app = app.background("shots.look", move |_, all: bool| {
        let Some(rt) = page.window.get() else { return Ok(()) };
        rt.list("shotsLast", "file", recent());
        if all {
            rt.set("shotsAbout", json!({ "there": there(), "languages": languages() }));
            if !record::rescue().is_empty() {
                rt.list("shotsLast", "file", recent());
            }
        }
        Ok(())
    });
    let app = s.slow(app, "shots.start", |_, _, words: Vec<String>| start(&words));
    let app = s.slow(app, "shots.stop", |_, _, (): ()| record::end(true).map(|f| format!("{} is saved.", name(&f))));
    let app = s.slow(app, "shots.hold", |_, _, on: bool| record::pause(on));
    let app = s.slow(app, "shots.open", |_, _, (file, film): (PathBuf, bool)| if film || !there() { keep::open(&file) } else { start(&["open".into(), file.display().to_string()]) });
    let app = s.slow(app, "shots.copy", |_, _, (file, film): (PathBuf, bool)| if film { keep::copy_file(&file) } else { keep::copy(&paw_core::call::open(&file)?) }.map(|()| "Copied."));
    let app = s.slow(app, "shots.folder", |_, _, file: PathBuf| keep::show(&file));
    s.slow(app, "shots.trash", |_, _, file: PathBuf| keep::trash(&file).map(|()| format!("{} is in the trash.", name(&file))))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sizes_and_paths_for_people() {
        assert_eq!([keys("SUPER + SHIFT + R"), keys("super+Print"), keys("")], ["Super+Shift+R", "super+Print", ""]);
        assert_eq!([size(12), size(14_200), size(3_250_000)], ["1 KB", "14 KB", "3.2 MB"]);
        let home = PathBuf::from(std::env::var_os("HOME").unwrap());
        assert_eq!((short(&home.join("Videos")), short(Path::new("/mnt/a"))), ("~/Videos".into(), "/mnt/a".into()));
    }
}
