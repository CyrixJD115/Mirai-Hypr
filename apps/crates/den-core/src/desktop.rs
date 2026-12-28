//! The desktop shell's own settings file. The shell watches it, so a change
//! here shows at once. Keys we don't know are kept.

use serde_json::{Map, Value};
use std::io::Write;
use std::path::{Path, PathBuf};

pub fn file() -> PathBuf {
    crate::config_dir().join("furarchy/hypr-shell.json")
}

/// Whole file or nothing, so a watcher never reads half of it.
pub fn write(path: &Path, text: &[u8]) -> std::io::Result<()> {
    let dir = path.parent().unwrap_or(Path::new("."));
    std::fs::create_dir_all(dir)?;
    let tmp = dir.join(format!(".{}.{}.tmp", path.file_name().unwrap_or_default().to_string_lossy(), std::process::id()));
    let mut f = std::fs::File::create(&tmp)?;
    f.write_all(text)?;
    drop(f);
    std::fs::rename(&tmp, path)
}

pub fn read(path: &Path) -> Result<Map<String, Value>, String> {
    match std::fs::read(path) {
        Ok(t) => serde_json::from_slice(&t).map_err(|e| format!("{}: {e}", path.display())),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Map::new()),
        Err(e) => Err(format!("{}: {e}", path.display())),
    }
}

/// Change some keys. A file we can't understand is left alone.
pub fn change(path: &Path, set: &[(&str, Value)]) -> Result<(), String> {
    let mut all = read(path)?;
    for (k, v) in set {
        all.insert((*k).into(), v.clone());
    }
    let text = serde_json::to_vec_pretty(&all).expect("plain data");
    write(path, &text).map_err(|e| format!("{}: {e}", path.display()))
}

/// What the desktop looks like now: theme and, if set, another wallpaper.
#[derive(Clone, PartialEq, Eq, Debug, Default, serde::Serialize, serde::Deserialize)]
#[serde(default)]
pub struct Look {
    pub theme: String,
    pub wallpaper: String,
    /// Screens with a wallpaper of their own.
    #[serde(skip_serializing_if = "std::collections::BTreeMap::is_empty")]
    pub screens: std::collections::BTreeMap<String, String>,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keeps_what_it_does_not_know() {
        let dir = std::env::temp_dir().join(format!("den-desktop-{}", std::process::id()));
        let f = dir.join("s.json");
        change(&f, &[("theme", "a".into())]).unwrap();
        std::fs::write(&f, r#"{"clock24": false, "theme": "a"}"#).unwrap();
        change(&f, &[("theme", "b".into())]).unwrap();
        let all = read(&f).unwrap();
        assert_eq!((&all["clock24"], &all["theme"]), (&Value::Bool(false), &Value::from("b")));
        std::fs::write(&f, "{ broken").unwrap();
        assert!(change(&f, &[("theme", "c".into())]).is_err());
        assert_eq!(std::fs::read_to_string(&f).unwrap(), "{ broken", "left alone");
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
