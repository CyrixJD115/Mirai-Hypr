//! What every Mirai program shares: the desktop's settings and themes.
//! No window code belongs here.

pub mod about;
pub mod pad;
pub mod addons;
pub mod agents;
pub mod board;
pub mod curve;
pub mod desktop;
pub mod events;
pub mod extract;
pub mod extras;
pub mod fetch;
pub mod film;
pub mod fyzen;
pub mod gaming;
pub mod greet;
pub mod hypr;
pub mod job;
pub mod keys;
pub mod kitty;
pub mod ambience;
pub mod lch;
pub mod light;
pub mod live;
pub mod look;
pub mod looks;
pub mod voice;
pub mod machine;
pub mod packs;
pub mod paw;
pub mod plugins;
pub mod rules;
pub mod runner;
pub mod screens;
pub mod settings;
pub mod shell;
pub mod spots;
pub mod studio;
pub mod style;
pub mod theme;
pub mod theme_file;
pub mod thumbs;
pub mod tuner;
pub mod system;
pub mod walls;
pub mod when;

use std::path::PathBuf;

/// `~/.config`, or wherever the user moved it.
pub fn config_dir() -> PathBuf {
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    set("XDG_CONFIG_HOME").or_else(|| set("HOME").map(|h| h.join(".config"))).unwrap_or_default()
}

/// Keep the launch path literal. Quickshell uses it for instance discovery.
/// A checkout build must still be able to preview its own QML alongside an install.
pub fn shell_dir() -> PathBuf {
    if let Some(dir) = std::env::var_os("FURARCHY_SHELL").filter(|s| !s.is_empty()) {
        return dir.into();
    }
    if let (Some(home), Ok(exe)) = (std::env::var_os("HOME").map(PathBuf::from), std::env::current_exe()) {
        // The binary directory may itself be a symlink. Only resolve that
        // directory, never the path passed to Quickshell.
        if exe.parent() == home.join(".local/bin").canonicalize().ok().as_deref() {
            let data = std::env::var_os("XDG_DATA_HOME").filter(|s| !s.is_empty())
                .map(PathBuf::from).unwrap_or_else(|| home.join(".local/share"));
            let managed = data.join("mirai-hypr/current/shell");
            if managed.join("shell.qml").is_file() {
                return managed;
            }
        }
    }
    let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../shell");
    dir.canonicalize().unwrap_or(dir)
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
