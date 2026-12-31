//! Games, dictation, lights and the phone. Each is done by a program that is
//! good at it (voxtype, OpenRGB, KDE Connect…); this only talks to them.

use crate::settings::Store;
use crate::settings::desk::{Act, Bind, normal};
use crate::system::{ask, gone, heard, talk};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::Command;

pub fn has(program: &str) -> bool {
    std::env::var_os("PATH").is_some_and(|p| std::env::split_paths(&p).any(|d| d.join(program).is_file()))
}

// Sounds ---------------------------------------------------------------------

/// What can be heard of a group of sounds, by the setting that switches it: a name
/// for people and one for the shell's player.
pub fn samples(setting: &str) -> &'static [(&'static str, &'static str)] {
    match setting.strip_prefix("desktop:sounds").unwrap_or_default() {
        "Windows" => &[("Open", "open"), ("Close", "close"), ("Switch", "workspace")],
        "Panels" => &[("Open", "panel-open"), ("Close", "panel-close")],
        "Menus" => &[("Open", "menu-open"), ("Close", "menu-close")],
        "Buttons" => &[("Press", "press"), ("On", "on"), ("Off", "off")],
        "Hover" => &[("Hover", "hover")],
        "Login" => &[("Start", "start"), ("Lock", "lock"), ("Unlock", "unlock")],
        "Alerts" => &[("Note", "note"), ("Alarm", "alarm"), ("Plug", "plug"), ("Unplug", "unplug")],
        _ => &[],
    }
}

/// Is a sample of this group loud enough to be heard? Its own switch may be off.
pub fn audible(s: &crate::settings::Store, setting: &str) -> bool {
    let group = setting.strip_prefix("desktop:sounds").unwrap_or_default();
    s.get("desktop:sounds") == true && s.get("desktop:soundVolume") != 0.0 && s.get(&format!("desktop:soundVolume{group}")) != 0.0
}

/// The keys that run a command, if there are any.
pub fn keys_for<'a>(s: &'a Store, command: &str) -> Option<&'a str> {
    s.binds().iter().find(|b| matches!(&b.act, Act::Run { command: c } if c == command)).map(|b| b.keys.as_str())
}

/// Give a command keys, unless they do something else already.
pub fn add_keys(s: &mut Store, name: &str, command: &str, keys: &str) -> Result<(), String> {
    let mut all = s.binds().to_vec();
    if let Some(b) = all.iter().find(|b| normal(&b.keys) == normal(keys)) {
        return Err(format!("{keys} is taken by {}. Add it under Shortcuts with other keys.", b.name));
    }
    all.push(Bind { keys: keys.into(), name: name.into(), group: "Tools".into(), act: Act::Run { command: command.into() }, locked: false, repeat: false });
    s.set_binds(&format!("Shortcut {keys}"), &all)
}

// Games ----------------------------------------------------------------------

/// Whether a window is a game: by how launchers name them, or by the user's list.
pub fn is_game(class: &str, own: &str) -> bool {
    let c = class.to_lowercase();
    let known = c.starts_with("steam_app_") || c == "gamescope" || c.ends_with(".exe") || c.starts_with("minecraft");
    known || matches_class(&c, own)
}

pub(crate) fn matches_class(class: &str, own: &str) -> bool {
    let c = class.to_lowercase();
    own.split(',').map(|w| w.trim().to_lowercase()).any(|w| !w.is_empty() && c.contains(&w))
}

/// How long was played: each game's seconds on each day, and what is played now.
#[derive(Clone, Default, PartialEq, Debug, serde::Serialize, serde::Deserialize)]
#[serde(default)]
pub struct Playtime {
    pub now: Option<Playing>,
    pub days: std::collections::BTreeMap<String, std::collections::BTreeMap<String, u64>>,
}

#[derive(Clone, Default, PartialEq, Debug, serde::Serialize, serde::Deserialize)]
pub struct Playing {
    pub name: String,
    /// Seconds since 1970.
    pub since: u64,
}

impl Playtime {
    fn file() -> PathBuf {
        crate::state_dir().join("playtime.json")
    }

    pub fn load() -> Self {
        let mut all: Self = std::fs::read(Self::file()).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default();
        all.now = None;
        all
    }

    pub fn save(&self) -> Result<(), String> {
        crate::desktop::write(&Self::file(), &serde_json::to_vec(self).expect("plain data")).map_err(|e| e.to_string())
    }

    /// `seconds` more of the game that runs now.
    pub fn add(&mut self, day: &str, seconds: u64) {
        let Some(now) = &self.now else { return };
        if seconds > 0 {
            *self.days.entry(day.to_owned()).or_default().entry(now.name.clone()).or_default() += seconds;
        }
        while self.days.len() > 400 {
            self.days.pop_first();
        }
    }
}

// Dictation --------------------------------------------------------------------

#[derive(Clone, Default, PartialEq, Debug)]
pub struct Voice {
    pub here: bool,
    /// It runs, and will at the next login.
    pub on: bool,
    pub model: String,
    pub language: String,
    /// Which of `MODELS` are on the disk.
    pub have: Vec<String>,
}

/// Name, what to say about it, download size.
pub const MODELS: [(&str, &str, &str); 5] = [
    ("tiny.en", "Fastest, English, makes mistakes", "75 MB"),
    ("base.en", "Fast, English", "142 MB"),
    ("base", "Fast, every language", "142 MB"),
    ("small.en", "Better, English, takes a moment", "466 MB"),
    ("large-v3-turbo", "Best, every language, slow without a big graphics card", "1.6 GB"),
];

fn model_dir() -> PathBuf {
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    set("XDG_DATA_HOME").or_else(|| set("HOME").map(|h| h.join(".local/share"))).unwrap_or_default().join("voxtype/models")
}

pub fn voice() -> Voice {
    if !has("voxtype") {
        return Voice::default();
    }
    let get = |k| ask("voxtype", &["config", "get", k]).unwrap_or_default();
    let dir = model_dir();
    Voice {
        here: true,
        on: ask("systemctl", &["--user", "is-active", "voxtype"]).is_ok(),
        model: get("whisper.model"),
        language: get("whisper.language"),
        have: MODELS.iter().filter(|m| dir.join(format!("ggml-{}.bin", m.0)).is_file()).map(|m| m.0.to_owned()).collect(),
    }
}

fn known(model: &str) -> Result<(), String> {
    if MODELS.iter().any(|m| m.0 == model) { Ok(()) } else { Err(format!("there is no model '{model}'")) }
}

pub fn voice_on(on: bool) -> Result<(), String> {
    ask("systemctl", &["--user", if on { "enable" } else { "disable" }, "--now", "voxtype"]).map(|_| ())
}

fn voice_again() -> Result<(), String> {
    ask("systemctl", &["--user", "try-restart", "voxtype"]).map(|_| ())
}

/// How much of a model is here, from 0 to 1, by a line of what voxtype says meanwhile.
fn part(line: &str, size: &str) -> Option<f64> {
    let v: Value = serde_json::from_str(line).ok()?;
    let (n, unit) = size.split_once(' ')?;
    // Without an answer about how much there is, about as much as it always is.
    let about = n.parse::<f64>().ok()? * if unit == "GB" { 1e9 } else { 1e6 };
    let all = v["total"].as_f64().filter(|t| *t > 0.0).unwrap_or(about);
    Some((v["bytes"].as_f64()? / all).clamp(0.0, 1.0))
}

/// Use this model, and get it first if it is not here. `got` hears how much of it came.
/// Stopped halfway it goes on from there the next time.
pub fn voice_model(model: &str, got: &mut dyn FnMut(f64)) -> Result<(), String> {
    known(model)?;
    if !model_dir().join(format!("ggml-{model}.bin")).is_file() {
        let size = MODELS.iter().find(|m| m.0 == model).map_or("", |m| m.2);
        let mut c = Command::new("voxtype");
        // Older ones do not know the word for this, but none minds the variable.
        c.args(["setup", "--download", "--model", model, "--quiet"]).env("LC_ALL", "C.UTF-8").env("VOXTYPE_PROGRESS_FORMAT", "json");
        let out = talk(&mut c, None, &mut |l| if let Some(p) = part(l, size) { got(p) }).map_err(|e| gone("voxtype", &e))?;
        heard("voxtype", &out).map_err(|e| format!("{model} did not come: {}", e.trim_start_matches("Error: ")))?;
    }
    ask("voxtype", &["config", "set", "engine", "whisper"])?;
    ask("voxtype", &["config", "set", "whisper.model", model])?;
    // An English model can't listen for others.
    if model.ends_with(".en") {
        ask("voxtype", &["config", "set", "whisper.language", "en"])?;
    }
    voice_again()
}

pub fn voice_language(l: &str) -> Result<(), String> {
    ask("voxtype", &["config", "set", "whisper.language", l])?;
    voice_again()
}

// Lights -----------------------------------------------------------------------

/// The names of what can glow. This makes OpenRGB look at the hardware.
pub fn lights() -> Result<Vec<String>, String> {
    Ok(light_names(&ask("timeout", &["40", "openrgb", "--noautoconnect", "--list-devices"])?))
}

fn light_names(list: &str) -> Vec<String> {
    list.lines().filter_map(|l| l.split_once(": ").filter(|(n, _)| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit())).map(|(_, name)| name.trim().to_owned())).collect()
}

pub fn light(hex: &str) -> Result<(), String> {
    let c = hex.trim_start_matches('#').get(..6).filter(|c| c.bytes().all(|b| b.is_ascii_hexdigit())).ok_or("that is not a colour")?;
    ask("timeout", &["40", "openrgb", "--noautoconnect", "--mode", "static", "--color", c]).map(|_| ())
}

// The phone ----------------------------------------------------------------------

#[derive(Clone, PartialEq, Debug)]
pub struct Phone {
    pub id: String,
    pub name: String,
    pub paired: bool,
    pub near: bool,
    pub charge: Option<i64>,
    pub charging: bool,
}

fn phone_line(l: &str) -> Option<Phone> {
    // - Pixel: 8: 1a2b3c (paired and reachable)
    let (rest, state) = l.trim().strip_prefix("- ")?.rsplit_once(" (")?;
    let (name, id) = rest.rsplit_once(": ")?;
    let state = state.trim_end_matches(')');
    is_id(id).then(|| Phone { id: id.into(), name: name.into(), paired: state.contains("paired") && !state.contains("unpaired"), near: state.contains("reachable") && !state.contains("unreachable"), charge: None, charging: false })
}

fn is_id(id: &str) -> bool {
    !id.is_empty() && id.len() <= 80 && !id.starts_with('-') && id.bytes().all(|b| b.is_ascii_alphanumeric() || b"_-".contains(&b))
}

pub fn phones() -> Result<Vec<Phone>, String> {
    let mut all: Vec<Phone> = ask("timeout", &["10", "kdeconnect-cli", "--list-devices"])?.lines().filter_map(phone_line).collect();
    for p in all.iter_mut().filter(|p| p.paired && p.near) {
        let path = format!("/modules/kdeconnect/devices/{}/battery", p.id);
        let get = |k| ask("busctl", &["--user", "--json=short", "get-property", "org.kde.kdeconnect", &path, "org.kde.kdeconnect.device.battery", k]).ok().and_then(|t| serde_json::from_str::<Value>(&t).ok()).map(|v| v["data"].clone());
        p.charge = get("charge").and_then(|v| v.as_i64()).filter(|c| *c >= 0);
        p.charging = get("isCharging") == Some(json!(true));
    }
    Ok(all)
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Ring {
    Pair,
    Unpair,
    Ring,
    Clipboard,
}

pub fn phone(id: &str, what: Ring) -> Result<(), String> {
    if !is_id(id) {
        return Err("that is not a phone".into());
    }
    let act = match what { Ring::Pair => "--pair", Ring::Unpair => "--unpair", Ring::Ring => "--ring", Ring::Clipboard => "--send-clipboard" };
    ask("timeout", &["40", "kdeconnect-cli", "--device", id, act]).map(|_| ())
}

pub fn phone_file(id: &str, file: &Path) -> Result<(), String> {
    if !is_id(id) {
        return Err("that is not a phone".into());
    }
    let file = file.to_str().ok_or("that name cannot be sent")?;
    ask("timeout", &["40", "kdeconnect-cli", "--device", id, "--share", file]).map(|_| ())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn play_time_adds_up() {
        let mut p = Playtime::default();
        p.add("2026-01-01", 60);
        assert!(p.days.is_empty());
        p.now = Some(Playing { name: "Celeste".into(), since: 5 });
        p.add("2026-01-01", 60);
        p.add("2026-01-01", 30);
        p.add("2026-01-02", 10);
        assert_eq!((p.days["2026-01-01"]["Celeste"], p.days["2026-01-02"]["Celeste"]), (90, 10));
        assert_eq!(serde_json::from_slice::<Playtime>(&serde_json::to_vec(&p).unwrap()).unwrap(), p);
    }

    #[test]
    fn knows_games() {
        assert!(is_game("steam_app_1091500", "") && is_game("Game.exe", "") && is_game("Celeste", "osu, celeste"));
        assert!(!is_game("steam", "") && !is_game("kitty", "") && !is_game("kitty", " , "));
    }

    #[test]
    fn reads_phones_and_lights() {
        let p = phone_line("- My: Phone (old): 1a2b_3c (paired and reachable)").unwrap();
        assert_eq!((p.name.as_str(), p.id.as_str(), p.paired, p.near), ("My: Phone (old)", "1a2b_3c", true, true));
        let p = phone_line("- Tab: abc (unpaired and unreachable)").unwrap();
        assert!(!p.paired && !p.near);
        assert!(phone_line("1 device found").is_none() && phone_line("- x: --pair (reachable)").is_none());
        assert_eq!(light_names("0: ASUS Aura\n  Type: Keyboard\n  Zones: 1: a\n1: G502\n"), ["ASUS Aura", "G502"]);
        assert!(light("--gui").is_err() && voice_model("../x", &mut |_| {}).is_err());
    }

    #[test]
    fn says_how_much_of_a_model_came() {
        assert_eq!(part(r#"{"event":"progress","bytes":50,"total":200,"pct":25.0}"#, "75 MB"), Some(0.25));
        assert_eq!(part(r#"{"event":"progress","bytes":37500000,"total":null,"pct":null}"#, "75 MB"), Some(0.5));
        assert_eq!(part(r#"{"event":"progress","bytes":9000000000,"total":null}"#, "1.6 GB"), Some(1.0));
        assert_eq!((part("  Downloading…", "75 MB"), part(r#"{"event":"done"}"#, "75 MB")), (None, None));
    }
}
