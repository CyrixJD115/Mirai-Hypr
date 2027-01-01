//! What the user chose for Pawprint, in Den or in its own window. It stands with
//! the rest of the desktop's settings, as `desktop:paw…` in Den's catalogue.

use crate::desk::Place;
use crate::record::Sound;
use crate::take::How;
use den_core::desktop;
use den_core::settings::Store;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};
use std::path::{Path, PathBuf};

/// What becomes of a picture.
#[derive(Clone, Copy, PartialEq, Eq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Then {
    pub copy: bool,
    pub save: bool,
    pub edit: bool,
    pub ask: bool,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Format {
    #[default]
    Png,
    Jpeg,
    Webp,
}

impl Format {
    pub fn ending(self) -> &'static str {
        match self {
            Self::Png => "png",
            Self::Jpeg => "jpg",
            Self::Webp => "webp",
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Video {
    #[default]
    Mp4,
    Webm,
    Gif,
    Webp,
}

impl Video {
    pub fn ending(self) -> &'static str {
        match self {
            Self::Mp4 => "mp4",
            Self::Webm => "webm",
            Self::Gif => "gif",
            Self::Webp => "webp",
        }
    }
}

#[derive(Clone, PartialEq, Debug)]
pub struct Choices {
    pub how: How,
    /// Where pictures and films are kept.
    pub folder: PathBuf,
    pub films: PathBuf,
    pub then: Then,
    /// What was read is shown in a window, and not only copied.
    pub show_words: bool,
    /// Its windows float in the middle of the screen.
    pub float: bool,
    /// A file's name, with `{date}` and the like in it.
    pub name: String,
    pub format: Format,
    /// Of a JPEG, 1 to 100.
    pub quality: u8,
    pub video: Video,
    /// Pictures a second, 0 for as many as the screen shows.
    pub fps: u32,
    pub sound: Sound,
}

impl Default for Choices {
    fn default() -> Self {
        Self::from(&Map::new(), &Value::Null)
    }
}

impl Choices {
    pub fn read() -> Self {
        let shell = std::fs::read(den_core::config_dir().join("furarchy/shell/config.json")).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default();
        Self::from(&desktop::read(&desktop::file()).unwrap_or_default(), &shell)
    }

    /// From the shell's two files. What is not in them, or makes no sense, is as usual.
    fn from(desktop: &Map<String, Value>, shell: &Value) -> Self {
        let get = |k: &str| desktop.get(k).filter(|v| !v.is_null()).cloned().unwrap_or_else(|| den_core::paw::default(k));
        let on = |k: &str| get(k) == true;
        let num = |k: &str| get(k).as_f64().or_else(|| den_core::paw::default(k).as_f64()).unwrap_or(0.0);
        let folder = |part: &str, or: &str| {
            let set = shell[part]["savePath"].as_str().map(str::trim).filter(|p| !p.is_empty());
            whole(set.unwrap_or(or))
        };
        Self {
            how: How { pointer: on("pawPointer"), border: on("pawBorder"), shadow: on("pawShadow"), delay: num("pawDelay").clamp(0.0, 60.0) },
            folder: folder("screenSnip", "~/Pictures/Screenshots"),
            films: folder("screenRecord", "~/Videos"),
            then: match get("pawAfter").as_str() {
                Some("ask") => Then { ask: true, ..Then::default() },
                Some("copy") => Then { copy: true, ..Then::default() },
                Some("save") => Then { save: true, ..Then::default() },
                Some("both") => Then { copy: true, save: true, ..Then::default() },
                _ => Then { edit: true, ..Then::default() },
            },
            show_words: get("pawWords") == "show",
            float: get("pawFloat") != false,
            name: get("pawName").as_str().map(str::trim).filter(|n| !n.is_empty()).unwrap_or("{date}_{time}").to_owned(),
            format: serde_json::from_value(get("pawFormat")).unwrap_or_default(),
            quality: num("pawQuality").clamp(1.0, 100.0) as u8,
            video: serde_json::from_value(get("pawFilm")).unwrap_or_default(),
            fps: num("pawFps").clamp(0.0, 240.0) as u32,
            sound: Sound::named(get("pawSound").as_str().unwrap_or_default()).unwrap_or_default(),
        }
    }

    /// Change one the way Den does it, so that it can be undone there too.
    pub fn set(id: &str, value: Value) -> Result<(), String> {
        let id = if id.contains(':') { id.to_owned() } else { format!("desktop:{id}") };
        let mut store = Store::open();
        store.set(&id, value)?;
        store.flush_checked()
    }
}

/// `~/Pictures`, or `$HOME/Pictures`, as a path from the root.
pub fn whole(path: &str) -> PathBuf {
    let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
    match path.strip_prefix('~').or_else(|| path.strip_prefix("$HOME")) {
        Some("") => home,
        Some(rest) if rest.starts_with('/') => home.join(rest.trim_start_matches('/')),
        _ if Path::new(path).is_absolute() => path.into(),
        _ => home.join(path),
    }
}

fn area_file() -> PathBuf {
    den_core::state_dir().join("pawprint-area.json")
}

/// The area that was chosen the last time.
pub fn last_area() -> Option<Place> {
    serde_json::from_slice(&std::fs::read(area_file()).ok()?).ok()
}

pub fn remember_area(place: Place) {
    let _ = desktop::write(&area_file(), &serde_json::to_vec(&place).unwrap_or_default());
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn as_usual_and_as_chosen() {
        let home = PathBuf::from(std::env::var_os("HOME").unwrap());
        let c = Choices::default();
        assert_eq!((c.folder, c.films), (home.join("Pictures/Screenshots"), home.join("Videos")));
        assert!(c.then.edit && c.how.border && !c.how.pointer && c.sound.desktop && !c.sound.microphone);
        assert_eq!((c.format, c.video, c.fps, c.quality), (Format::Png, Video::Mp4, 60, 90));
        let desktop = json!({ "pawAfter": "both", "pawPointer": true, "pawFormat": "webp", "pawFilm": "gif", "pawFps": 0, "pawSound": "both", "pawDelay": 900, "pawQuality": "no" });
        let c = Choices::from(desktop.as_object().unwrap(), &json!({ "screenSnip": { "savePath": "~/A" }, "screenRecord": { "savePath": "/b/c" } }));
        assert_eq!((c.folder, c.films), (home.join("A"), "/b/c".into()));
        assert!(c.then.copy && c.then.save && !c.then.edit && c.how.pointer && c.sound.microphone && c.sound.desktop);
        assert_eq!((c.format, c.video, c.fps, c.how.delay, c.quality), (Format::Webp, Video::Gif, 0, 60.0, 90));
    }

    #[test]
    fn what_den_offers_is_understood() {
        for s in den_core::settings::catalog().iter().filter(|s| s.id.starts_with("desktop:paw")) {
            let id = s.id.trim_start_matches("desktop:");
            assert!(!den_core::paw::default(id).is_null(), "{id} has a value as usual");
            if let den_core::settings::Kind::Choice { of } = &s.kind {
                let seen: Vec<Choices> = of.iter().map(|(v, _)| Choices::from(json!({ id: v }).as_object().unwrap(), &Value::Null)).collect();
                for (i, c) in seen.iter().enumerate() {
                    assert!(!seen[..i].contains(c), "{id} {:?} does something of its own", of[i].0);
                }
            }
        }
    }
}
