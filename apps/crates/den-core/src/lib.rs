//! What every Mirai program shares: the desktop's settings and themes.
//! No window code belongs here.

pub mod pad;
pub mod addons;
pub mod agents;
pub mod desktop;
pub mod events;
pub mod extras;
pub mod gaming;
pub mod greet;
pub mod hypr;
pub mod ambience;
pub mod lch;
pub mod live;
pub mod voice;
pub mod machine;
pub mod packs;
pub mod plugins;
pub mod settings;
pub mod theme;
pub mod theme_file;
pub mod tuner;
pub mod system;
pub mod walls;

use std::path::PathBuf;

/// `~/.config`, or wherever the user moved it.
pub fn config_dir() -> PathBuf {
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    set("XDG_CONFIG_HOME").or_else(|| set("HOME").map(|h| h.join(".config"))).unwrap_or_default()
}

/// Where the desktop's own QML is. Tests point it at a copy.
pub fn shell_dir() -> PathBuf {
    let built = || {
        let d = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../shell");
        d.canonicalize().unwrap_or(d)
    };
    std::env::var_os("FURARCHY_SHELL").map_or_else(built, PathBuf::from)
}

/// `~/.local/state/furarchy`, for what is remembered but not chosen.
pub fn state_dir() -> PathBuf {
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    set("XDG_STATE_HOME").or_else(|| set("HOME").map(|h| h.join(".local/state"))).unwrap_or_default().join("furarchy")
}

/// `My Thing!` as a folder's name: `my-thing`.
pub fn plain_name(name: &str) -> Option<String> {
    let id: String = name.trim().to_lowercase().chars().map(|c| if c.is_ascii_alphanumeric() { c } else { '-' }).collect();
    let id = id.split('-').filter(|p| !p.is_empty()).collect::<Vec<_>>().join("-");
    (!id.is_empty() && id.len() <= 60).then_some(id)
}
