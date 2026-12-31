//! Saved looks: the whole desktop as it is, to come back to.

use crate::settings::Store;
use serde::Serialize;
use serde_json::{Map, Value, json};
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Saved {
    pub name: String,
    /// Its theme, and the wallpaper if it has another one than the theme's.
    pub theme: String,
    pub wallpaper: String,
    pub settings: usize,
    pub widgets: usize,
    /// Seconds since 1970.
    pub at: u64,
}

impl Saved {
    /// What is in it, in a few words.
    pub fn about(&self) -> String {
        let theme = crate::packs::short_name(&self.theme);
        let theme = if theme.starts_with("wall-") { "colours from its wallpaper" } else { theme };
        format!("{theme}, {} settings, {} widgets", self.settings, self.widgets)
    }
}

pub fn folder() -> PathBuf {
    crate::config_dir().join("furarchy/looks")
}

fn file(folder: &Path, name: &str) -> Result<PathBuf, String> {
    let name = name.trim();
    if name.is_empty() {
        return Err("give the look a name".into());
    }
    if name.starts_with('.') || name.contains('/') || name.chars().any(char::is_control) {
        return Err("a look's name cannot begin with a dot or have a / in it".into());
    }
    // A file's name has room for 255 bytes, and is a little longer while it is written.
    if name.len() > 200 {
        return Err("this name is too long for a file".into());
    }
    Ok(folder.join(format!("{name}.json")))
}

/// The newest first.
pub fn list() -> Vec<Saved> {
    list_in(&folder())
}

fn list_in(folder: &Path) -> Vec<Saved> {
    let read = |e: std::fs::DirEntry| {
        let path = e.path();
        if path.extension().is_none_or(|x| x != "json") {
            return None;
        }
        let v: Value = serde_json::from_slice(&std::fs::read(&path).ok()?).ok()?;
        let at = e.metadata().ok()?.modified().ok()?;
        Some((at, Saved {
            name: path.file_stem()?.to_str().filter(|n| !n.starts_with('.'))?.to_owned(),
            theme: v["look"]["theme"].as_str().unwrap_or("?").to_owned(),
            wallpaper: v["look"]["wallpaper"].as_str().unwrap_or_default().to_owned(),
            settings: v["settings"].as_object().map_or(0, Map::len),
            widgets: v["widgets"].as_array().map_or(0, Vec::len),
            at: at.duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs()),
        }))
    };
    let mut all: Vec<_> = std::fs::read_dir(folder).into_iter().flatten().flatten().filter_map(read).collect();
    all.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.name.cmp(&b.1.name)));
    all.into_iter().map(|a| a.1).collect()
}

/// Keeps the desktop as it is now. One of the same name is replaced.
pub fn save(s: &Store, name: &str) -> Result<(), String> {
    let f = file(&folder(), name)?;
    let mut v = s.whole();
    v["made_by"] = json!(format!("den {}", env!("CARGO_PKG_VERSION")));
    crate::desktop::write(&f, &serde_json::to_vec_pretty(&v).expect("plain data")).map_err(|e| format!("{}: {e}", f.display()))
}

pub fn wear(s: &mut Store, name: &str) -> Result<(), String> {
    let v = std::fs::read(file(&folder(), name)?).map_err(|_| format!("there is no look '{name}'"))?;
    s.set_whole(&format!("Look {name}"), &serde_json::from_slice(&v).map_err(|e| format!("{name}: {e}"))?)
}

/// To the trash, not away for good.
pub fn remove(name: &str) -> Result<(), String> {
    let out = std::process::Command::new("gio").arg("trash").arg(file(&folder(), name)?).output().map_err(|e| format!("gio: {e}"))?;
    if out.status.success() { Ok(()) } else { Err("it could not be moved to the trash".into()) }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_that_are_files() {
        let at = Path::new("/looks");
        assert_eq!(file(at, " Cosy evening "), Ok("/looks/Cosy evening.json".into()));
        for bad in ["", "  ", ".hidden", "../x", "a/b", "two\nlines", &"狐".repeat(80)] {
            assert!(file(at, bad).is_err(), "{bad:?}");
        }
        assert!(file(at, &"狐".repeat(60)).is_ok(), "as many as the window takes");
    }

    #[test]
    fn newest_first_and_broken_ones_left_out() {
        let dir = std::env::temp_dir().join(format!("den-looks-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let write = |name: &str, text: &str, age: u64| {
            let f = std::fs::File::create(dir.join(name)).unwrap();
            std::io::Write::write_all(&mut &f, text.as_bytes()).unwrap();
            f.set_modified(UNIX_EPOCH + std::time::Duration::from_secs(2_000_000 - age)).unwrap();
        };
        write("Old.json", r#"{"look":{"theme":"furarchy-ember"},"settings":{"a":1,"b":2},"widgets":[{}]}"#, 50);
        write("New.json", r#"{"look":{"theme":"wall-12","wallpaper":"/a.png"}}"#, 1);
        write("Broken.json", "{", 0);
        write(".New.json.7.tmp", "{}", 0);
        let all = list_in(&dir);
        assert_eq!(all.iter().map(|s| (s.name.as_str(), s.about())).collect::<Vec<_>>(), [("New", "colours from its wallpaper, 0 settings, 0 widgets".to_owned()), ("Old", "ember, 2 settings, 1 widgets".into())]);
        assert_eq!((all[0].wallpaper.as_str(), all[1].at), ("/a.png", 1_999_950));
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
