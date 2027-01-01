//! The start window: what can be taken, how, and what was taken last.

use den_core::settings::Store;
use den_core::{hypr, paw};
use paw_core::call::{Call, Goal};
use paw_core::choice::Then;
use paw_core::{Choices, What, keep};
use rt::Handle;
use serde::Deserialize;
use serde_json::{Value, json};
use std::path::PathBuf;
use std::time::Duration;

/// What was pressed there.
#[derive(Deserialize)]
pub struct Go {
    goal: String,
    pub what: String,
}

/// `SUPER + SHIFT + R` as people write it.
fn keys(all: &str) -> String {
    all.split('+').map(|k| k.trim().chars().take(1).chain(k.trim().chars().skip(1).flat_map(char::to_lowercase)).collect::<String>()).collect::<Vec<_>>().join(" ")
}

/// The settings as they stand, and which keys do the same.
pub fn show(rt: &Handle, store: &Store) {
    let c = Choices::read();
    let after = match c.then {
        Then { copy: true, save: true, .. } => "both",
        Then { copy: true, .. } => "copy",
        Then { save: true, .. } => "save",
        Then { ask: true, .. } => "ask",
        _ => "edit",
    };
    let ways: serde_json::Map<String, Value> = paw::offers(store.binds()).iter().filter(|o| o.there).map(|o| (o.command.to_owned(), keys(&o.keys).into())).collect();
    let short = |p: &PathBuf| std::env::var_os("HOME").and_then(|h| p.strip_prefix(h).ok().map(|r| format!("~/{}", r.display()))).unwrap_or_else(|| p.display().to_string());
    rt.set("home", json!({ "after": after, "words": if c.show_words { "show" } else { "copy" }, "how": c.how, "sound": c.sound, "folder": short(&c.folder), "films": short(&c.films), "keys": ways }));
}

/// The last pictures and films. Those of films are made when they are missing, which takes a moment.
pub fn recent(rt: &Handle) {
    let all = keep::recent(24);
    let row = |k: &keep::Kept, thumb: Option<PathBuf>| {
        let name = k.file.file_name().unwrap_or_default().to_string_lossy().into_owned();
        json!({ "key": format!("{} {}", k.file.display(), k.at), "file": k.file, "name": name, "at": k.at, "film": k.film, "bytes": k.bytes, "thumb": if k.film { thumb.map(|t| t.display().to_string()).unwrap_or_default() } else { k.file.display().to_string() } })
    };
    rt.list("recent", "key", all.iter().map(|k| row(k, None)).collect::<Vec<_>>());
    for k in all.iter().filter(|k| k.film) {
        if let Ok(t) = keep::thumb(&k.file) {
            let row = row(k, Some(t));
            rt.edit_list("recent", |rows| rows.upsert(row));
        }
    }
}

/// The folders to look after while it is open.
pub fn folders() -> [PathBuf; 2] {
    let c = Choices::read();
    [c.folder, c.films]
}

impl Go {
    /// The same as if it had been asked for by words.
    pub fn call(&self, base: &Call) -> Call {
        let c = Choices::read();
        Call {
            goal: match self.goal.as_str() { "film" => Goal::Film, "words" => Goal::Words, _ => Goal::Picture },
            what: match self.what.as_str() { "screen" => Some(What::Screen { name: None }), "desk" => Some(What::Everything), _ => None },
            how: c.how, then: c.then, sound: c.sound, ..base.clone()
        }
    }
}

/// How long a window of ours is still to be seen once it has gone: Hyprland closes it in
/// its own way, and so does the plugin for that.
pub fn fading() -> Duration {
    let all = hypr::json("animations").unwrap_or_default();
    let of = |names: &[&str]| {
        let one = |name: &&str| all[0].as_array().into_iter().flatten().find(|a| a["name"] == **name && (a["overridden"] == true || *name == "global")).cloned();
        names.iter().find_map(one).filter(|a| a["enabled"] != false).and_then(|a| a["speed"].as_f64()).unwrap_or(0.0) * 100.0
    };
    let plugin = hypr::json("getoption plugin:vortex:close_ms").ok().and_then(|v| v["int"].as_f64()).unwrap_or(0.0);
    let on = hypr::json("getoption animations:enabled").ok().is_none_or(|v| v["int"] != 0 && v["bool"] != false);
    let most = if on { of(&["windowsOut", "windows", "global"]).max(of(&["fadeOut", "fade", "global"])).max(plugin) } else { 0.0 };
    Duration::from_millis(60 + most.clamp(0.0, 1200.0) as u64)
}
