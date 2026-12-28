//! Theme packs: a folder with `colors.toml`, backgrounds and `theme.json`.

use serde::Serialize;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::time::SystemTime;

pub const DEFAULT: &str = "mirai";
pub const FURARCHY: &str = "furarchy-vortex"; // keep existing profile IDs working

/// The colours windows use. Names say what they are for.
#[derive(Clone, PartialEq, Eq, Debug, Serialize)]
pub struct Palette {
    pub accent: String,
    pub second: String,
    pub danger: String,
    pub good: String,
    pub bg: String,
    pub ink: String,
    pub fg: String,
    pub dim: String,
    pub line: String,
}

pub(crate) fn is_color(s: &str) -> bool {
    s.strip_prefix('#').is_some_and(|h| matches!(h.len(), 6 | 8) && h.bytes().all(|b| b.is_ascii_hexdigit()))
}

impl Palette {
    /// Missing or broken colours fall back to Vortex, so a half-written file
    /// never makes a window unreadable.
    pub fn from_colors(c: &BTreeMap<String, String>) -> Self {
        let pick = |k: &str, or: &str| c.get(k).filter(|v| is_color(v)).cloned().unwrap_or_else(|| or.into());
        Self {
            accent: pick("accent", "#00E0F0"),
            second: pick("blue", "#60A8F0"),
            danger: pick("red", "#F06A98"),
            good: pick("green", "#00D8A8"),
            bg: pick("background", "#081020"),
            ink: pick("darker_background", "#000010"),
            fg: pick("foreground", "#E8F4FC"),
            dim: pick("dark_foreground", "#7E9ABC"),
            line: pick("muted", "#305070"),
        }
    }
}

impl Default for Palette {
    fn default() -> Self {
        Self::from_colors(&BTreeMap::new())
    }
}

/// Where packs live. The user's own folder wins.
pub fn folders() -> Vec<PathBuf> {
    let shipped = crate::shell_dir().with_file_name("themes");
    let shipped = if shipped.is_dir() { shipped } else { Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../themes") };
    vec![crate::config_dir().join("furarchy/themes"), shipped]
}

pub(crate) fn read_colors(file: &Path) -> Option<BTreeMap<String, String>> {
    let table: toml::Table = std::fs::read_to_string(file).ok()?.parse().ok()?;
    Some(table.into_iter().filter_map(|(k, v)| Some((k, v.as_str()?.to_owned()))).collect())
}

fn settings() -> Option<serde_json::Value> {
    std::fs::read(crate::config_dir().join("furarchy/hypr-shell.json")).ok().and_then(|t| serde_json::from_slice(&t).ok())
}

/// Appearance is a desktop preference, independent of the current pack.
pub struct Hologram {
    pub on: bool,
    pub heavy: bool,
    pub line: f32,
    pub glow: f32,
    pub grid: bool,
    pub reveal: String,
}

impl Hologram {
    fn from_settings(v: &serde_json::Value) -> Self {
        Self {
            on: v["hologram"] != false,
            heavy: v["holoFrame"] == "heavy",
            line: v["holoLine"].as_f64().unwrap_or(1.0) as f32,
            glow: v["holoGlow"].as_f64().unwrap_or(1.0) as f32,
            grid: v["holoDots"] != false,
            reveal: v["holoReveal"].as_str().unwrap_or("unfold").into(),
        }
    }
}

pub fn hologram_style() -> Hologram {
    Hologram::from_settings(&settings().unwrap_or_default())
}

/// The theme the desktop shows now.
pub fn active() -> String {
    let json = settings();
    let name = json.as_ref().and_then(|v| v["theme"].as_str()).unwrap_or(DEFAULT);
    // It becomes part of a path.
    if name.contains(['/', '\0']) || name.starts_with('.') { DEFAULT.into() } else { name.into() }
}

pub(crate) fn colors_file(folders: &[PathBuf], name: &str) -> Option<PathBuf> {
    folders.iter().map(|d| d.join(name).join("colors.toml")).find(|f| f.is_file())
}

/// A broken local override must not hide a working built-in palette.
pub(crate) fn read_palette(folders: &[PathBuf], name: &str) -> Option<(PathBuf, BTreeMap<String, String>)> {
    folders.iter().find_map(|d| {
        let file = d.join(name).join("colors.toml");
        let colors = read_colors(&file)?;
        colors.values().any(|v| is_color(v)).then_some((file, colors))
    })
}

pub fn palette_of(folders: &[PathBuf], name: &str) -> Palette {
    read_palette(folders, name).map(|(_, c)| Palette::from_colors(&c)).unwrap_or_default()
}

pub fn logo() -> String {
    crate::packs::resolve(&folders(), &active()).map(|p| p.logo).unwrap_or_default()
}

pub fn palette() -> Palette {
    palette_of(&folders(), &active())
}

/// Changes whenever the palette may have changed. Cheap enough to ask often.
pub fn stamp() -> (String, Option<SystemTime>) {
    let name = active();
    let time = colors_file(&folders(), &name).and_then(|f| f.metadata().ok()?.modified().ok());
    (name, time)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hologram_settings_ignore_the_pack_and_keep_user_overrides() {
        let defaults = Hologram::from_settings(&serde_json::json!({}));
        assert!(defaults.on && defaults.grid && !defaults.heavy);
        assert_eq!((defaults.line, defaults.glow, defaults.reveal.as_str()), (1.0, 1.0, "unfold"));
        for name in ["mirai", "furarchy-vortex", "personal"] {
            let h = Hologram::from_settings(&serde_json::json!({
                "theme": name, "hologram": false, "holoFrame": "heavy", "holoLine": 1.5,
                "holoGlow": 0.0, "holoDots": false, "holoReveal": "scan"
            }));
            assert!(!h.on && !h.grid && h.heavy);
            assert_eq!((h.line, h.glow, h.reveal.as_str()), (1.5, 0.0, "scan"));
        }
    }

    #[test]
    fn reads_packs_and_survives_broken_ones() {
        let dir = std::env::temp_dir().join(format!("den-core-{}", std::process::id()));
        let write = |pack: &str, text: &str| {
            std::fs::create_dir_all(dir.join(pack)).unwrap();
            std::fs::write(dir.join(pack).join("colors.toml"), text).unwrap();
        };
        write("ember", "mode = \"dark\"\naccent = \"#FF8A3C\"\nred = \"oops\"\n");
        write("broken", "accent = ");
        let at = [dir.clone()];
        assert_eq!(palette_of(&at, "ember").accent, "#FF8A3C");
        assert_eq!(palette_of(&at, "ember").danger, Palette::default().danger, "a bad colour falls back");
        assert_eq!(palette_of(&at, "broken"), Palette::default());
        assert_eq!(palette_of(&at, "missing"), Palette::default());
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn the_packs_in_this_project_are_complete() {
        let ours = [Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../themes")];
        for name in ["furarchy-ember", "furarchy-aurora", "furarchy-synth"] {
            assert_ne!(palette_of(&ours, name).accent, Palette::default().accent, "{name}");
        }
    }
}
