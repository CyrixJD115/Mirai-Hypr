//! Things on the desktop. Which ones there are is a list the shell reads;
//! what they look like is a folder of QML each, `Widget.qml`, with a
//! `widget.json` that says what can be set. The built-in ones are in the
//! shell, the user's own in `~/.config/furarchy/widgets`.

use super::Kind;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::path::{Path, PathBuf};

pub mod edit;
mod fork;
pub(super) mod manifest;
pub use fork::fork;
pub use manifest::check_folder;

/// One widget on a desktop.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Widget {
    pub id: String,
    pub kind: String,
    /// A screen's name; empty is every screen, and `gamebar` the game bar.
    pub screen: String,
    /// Its middle, from 0 to 1 across the screen.
    pub x: f64,
    pub y: f64,
    pub scale: f64,
    pub turn: f64,
    /// Turned out of the screen: to the side, and back.
    pub tilt: f64,
    pub lean: f64,
    pub locked: bool,
    /// In the game bar: stays over the game, and lets clicks through.
    pub pin: bool,
    pub through: bool,
    /// Closed in the game bar: keeps its place and settings.
    pub away: bool,
    /// `free`, or it looks for a `quiet` or `busy` place on each wallpaper.
    pub spot: String,
    pub opacity: f64,
    /// `accent`, `second`, `text`, `amber`, `red`, `green`, `violet` or a colour.
    pub tone: String,
    /// `none`, `glass` or `solid`.
    pub back: String,
    pub set: Map<String, Value>,
}

impl Default for Widget {
    fn default() -> Self {
        Self { id: String::new(), kind: String::new(), screen: String::new(), x: 0.5, y: 0.5, scale: 1.0, turn: 0.0, tilt: 0.0, lean: 0.0, locked: false, pin: false, through: false, away: false, spot: "free".into(), opacity: 1.0, tone: "accent".into(), back: "none".into(), set: Map::new() }
    }
}

/// Something a kind of widget lets you set.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Opt {
    pub key: String,
    pub title: String,
    #[serde(flatten)]
    pub kind: Kind,
    pub default: Value,
    /// Only counts while another option has this value.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub when: Option<(String, Value)>,
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Type {
    #[serde(default)]
    pub name: String,
    /// Existing two-file packages use version 1.
    #[serde(default = "api")]
    pub api: u32,
    #[serde(default)]
    pub category: String,
    #[serde(default)]
    pub keywords: Vec<String>,
    pub title: String,
    #[serde(default)]
    pub help: String,
    /// Its sign, a name from Material Symbols.
    #[serde(default)]
    pub symbol: String,
    #[serde(default)]
    pub options: Vec<Opt>,
    /// How it begins.
    #[serde(default = "glass")]
    pub back: String,
    /// Made by the user.
    #[serde(default, skip_deserializing)]
    pub own: bool,
    #[serde(default, skip_deserializing)]
    pub folder: PathBuf,
    /// Why this package cannot be loaded.
    #[serde(default, skip_deserializing)]
    pub broken: Option<String>,
}

fn api() -> u32 {
    1
}

fn glass() -> String {
    "glass".into()
}

pub fn own_dir() -> PathBuf {
    crate::config_dir().join("furarchy/widgets")
}

/// Add-ons have their own entry points and do not use the widget API.
pub(crate) fn read_kind(folder: &Path, own: bool, about: &str, any: &[&str]) -> Option<Type> {
    if !any.iter().any(|f| folder.join(f).is_file()) { return None; }
    manifest::read(folder, own, about)
}

pub fn types() -> Vec<Type> {
    let built_in = crate::shell_dir().join("widgets");
    let mut all: Vec<Type> = vec![];
    for (dir, own) in [(own_dir(), true), (built_in, false)] {
        let here = std::fs::read_dir(dir).into_iter().flatten().flatten().filter_map(|e| {
            let path = e.path();
            if !path.join("Widget.qml").is_file() && !path.join("widget.json").is_file() { return None; }
            manifest::widget(&path, own)
        });
        let new: Vec<Type> = here.filter(|t| !all.iter().any(|a| a.name == t.name)).collect();
        all.extend(new);
    }
    all.sort_by(|a, b| (b.own, &a.title).cmp(&(a.own, &b.title)));
    all
}

/// One kind, without reading all of them.
pub fn named(name: &str) -> Option<Type> {
    if crate::plain_name(name).as_deref() != Some(name) { return types().into_iter().find(|t| t.name == name); }
    [(own_dir(), true), (crate::shell_dir().join("widgets"), false)].into_iter().find_map(|(dir, own)| {
        let path = dir.join(name);
        (path.join("Widget.qml").is_file() || path.join("widget.json").is_file()).then(|| manifest::widget(&path, own)).flatten()
    })
}

/// A new one of this kind, with an id nobody has.
pub fn fresh(t: &Type, others: &[Widget]) -> Widget {
    let id = (1..).map(|n| if n == 1 { t.name.clone() } else { format!("{}-{n}", t.name) }).find(|id| !others.iter().any(|w| w.id == *id)).expect("endless");
    // Not exactly on top of the last one.
    let at = 0.5 + (others.len() % 6) as f64 * 0.03 - 0.08;
    Widget { id, kind: t.name.clone(), back: t.back.clone(), x: at, y: at, ..Default::default() }
}

/// A duplicate is a separate instance. Keep the style and plugin options
/// across surfaces, without bringing along a pin or a wallpaper rule.
pub fn duplicate(t: &Type, others: &[Widget], from: &Widget, screen: Option<&str>) -> Widget {
    let mut new = Widget { id: fresh(t, others).id, away: false, ..from.clone() };
    if let Some(to) = screen.filter(|s| *s != from.screen) {
        new.screen = to.to_owned();
        new.pin = false;
        new.through = false;
        new.spot = "free".into();
    } else {
        let offset = |v: f64| if v > 0.92 { v - 0.04 } else { v + 0.04 };
        new.x = offset(from.x);
        new.y = offset(from.y);
    }
    new
}

/// Change one thing by name: a place, a style, or one of the kind's options.
pub fn set(w: &mut Widget, types: &[Type], key: &str, v: Value) -> Result<(), String> {
    let number = |lo: f64, hi: f64| v.as_f64().map(|n| n.clamp(lo, hi)).ok_or_else(|| format!("{key} must be a number from {lo} to {hi}"));
    let one_of = |names: &[&str]| v.as_str().filter(|s| names.contains(s)).map(str::to_owned).ok_or_else(|| format!("{key} must be one of: {}", names.join(", ")));
    match key {
        "x" => w.x = number(0.0, 1.0)?,
        "y" => w.y = number(0.0, 1.0)?,
        "scale" => w.scale = number(0.3, 4.0)?,
        "turn" => w.turn = number(-180.0, 180.0)?,
        "tilt" => w.tilt = number(-60.0, 60.0)?,
        "lean" => w.lean = number(-60.0, 60.0)?,
        "locked" => w.locked = v.as_bool().ok_or("locked must be true or false")?,
        "pin" => w.pin = v.as_bool().ok_or("pin must be true or false")?,
        "through" => w.through = v.as_bool().ok_or("through must be true or false")?,
        "away" => w.away = v.as_bool().ok_or("away must be true or false")?,
        "spot" => w.spot = one_of(&["free", "quiet", "busy"])?,
        "opacity" => w.opacity = number(0.1, 1.0)?,
        "back" => w.back = one_of(&["none", "glass", "solid"])?,
        "tone" => w.tone = if v.as_str().is_some_and(crate::theme::is_color) { v.as_str().unwrap_or_default().to_uppercase() } else { one_of(&["accent", "second", "text", "amber", "red", "green", "violet"])? },
        "screen" => w.screen = v.as_str().ok_or("screen must be a name, or empty for all")?.to_owned(),
        _ => {
            let t = types.iter().find(|t| t.name == w.kind);
            let o = t.and_then(|t| t.options.iter().find(|o| o.key == key)).ok_or_else(|| {
                let own: Vec<&str> = t.into_iter().flat_map(|t| &t.options).map(|o| o.key.as_str()).collect();
                format!("'{key}' can't be set here; there are: x, y, scale, turn, tilt, lean, locked, pin, through, away, spot, opacity, back, tone, screen{}{}", if own.is_empty() { "" } else { ", " }, own.join(", "))
            })?;
            w.set.insert(key.into(), o.check(&v).map_err(|e| format!("{}: {e}", o.title))?);
        }
    }
    Ok(())
}

/// end-4's clock and weather used to be apart from these. Makes the same out of
/// their settings, in the same places. `size` is the screen's.
pub fn adopt(old: &Value, size: (f64, f64), all: &mut Vec<Widget>) -> bool {
    let types = types();
    let mut any = false;
    let places = old["bar"]["weather"]["places"].as_array().map_or(1, Vec::len).max(1) as f64;
    for (name, kind, w, h) in [("clock", "clock", 270.0, 134.0), ("weather", "weather", 330.0, places * 47.0)] {
        let o = &old["background"]["widgets"][name];
        let Some(t) = types.iter().find(|t| t.name == kind && t.broken.is_none()).filter(|_| o["enable"] == true) else { continue };
        let mut new = fresh(t, all);
        new.back = "none".into();
        new.x = ((o["x"].as_f64().unwrap_or(0.0) + w / 2.0) / size.0).clamp(0.02, 0.98);
        new.y = ((o["y"].as_f64().unwrap_or(0.0) + h / 2.0) / size.1).clamp(0.02, 0.98);
        let put: Vec<(&str, Value)> = if name == "clock" {
            let d = &o["digital"];
            new.scale = (d["font"]["size"].as_f64().unwrap_or(90.0) / 90.0).clamp(0.3, 4.0);
            vec![("design", json!(if o["style"] == "cookie" { "dial" } else { "side" })), ("weight", json!((d["font"]["weight"].as_f64().unwrap_or(300.0) / 100.0).round() * 100.0)), ("date", json!(d["showDate"] != false)), ("stacked", json!(d["vertical"] == true)),
                ("line", if o["quote"]["enable"] == true { o["quote"]["text"].clone() } else { json!("") })]
        } else {
            vec![("all", json!(true))]
        };
        put.into_iter().for_each(|(k, v)| { let _ = set(&mut new, &types, k, v); });
        all.push(new);
        any = true;
    }
    any
}

/// Start a widget of the user's own. Returns its folder.
pub fn create(name: &str) -> Result<PathBuf, String> {
    let id = crate::plain_name(name).ok_or("give it a name with letters or numbers")?;
    if types().iter().any(|t| t.name == id) {
        return Err(format!("there is already a widget '{id}'"));
    }
    let dir = own_dir().join(&id);
    std::fs::create_dir_all(own_dir()).and_then(|_| std::fs::create_dir(&dir)).map_err(|e| format!("{}: {e}", dir.display()))?;
    let about = json!({ "api": api(), "title": name.trim(), "category": "System", "keywords": ["monitor", "audio"], "symbol": "star", "help": "A live reading, its history and volume controls", "back": "glass", "options": [
        { "key": "reading", "title": "Shows", "kind": "choice", "of": [["cpu", "Processor"], ["memory", "Memory"], ["gpu", "Graphics"], ["heat", "Heat"], ["down", "Download"], ["battery", "Battery"]], "default": "cpu" },
        { "key": "command", "title": "What the button runs", "kind": "text", "hint": "a command", "default": "notify-send 'Hello from the den'" },
        { "key": "line", "title": "Draw the last minute", "kind": "switch", "default": true },
        { "key": "width", "title": "Width", "kind": "number", "min": 160, "max": 600, "step": 10, "unit": "px", "default": 260 }] });
    let write = |file: &str, text: &[u8]| crate::desktop::write(&dir.join(file), text).map_err(|e| format!("{}: {e}", dir.display()));
    write("widget.json", &serde_json::to_vec_pretty(&about).expect("plain data"))?;
    write("Widget.qml", STARTER.as_bytes())?;
    Ok(dir)
}

const STARTER: &str = r#"import QtQuick
import Quickshell  // Quickshell.execDetached([...]) runs programs
import qs.core     // Theme (colours, font), Clock, Readings, Sys, Live, Audio, Ambience, Settings
import qs.parts    // Title, Meter, Spark, Slide, Toggle, Glyph, Ring, Trace, Label, TextButton
import qs.widgets  // Base

// Save to reload. host.surface is "desktop", "gamebar" or "compact".
// opt("key") reads a setting from widget.json and updateOption saves it
// for this instance. See docs/WIDGETS.md for the full set of controls.
Base {
    id: root
    reads: true // it shows numbers of this computer (Readings)
    implicitWidth: opt("width")
    implicitHeight: col.height

    Column {
        id: col
        width: parent.width
        spacing: 10
        Title { width: parent.width; text: root.about.title; side: Clock.hour + ":" + Clock.minute; tone: root.tone }
        Meter { width: parent.width; reading: root.opt("reading"); tone: root.tone }
        Spark { visible: root.opt("line"); width: parent.width; reading: root.opt("reading"); tone: Theme.amber }
        Row {
            spacing: 6
            Glyph { symbol: "show_chart"; tone: root.tone; on: root.opt("line"); onClicked: root.updateOption("line", !root.opt("line")) }
            Glyph { symbol: "bolt"; tone: root.tone; onClicked: Quickshell.execDetached(["sh", "-c", root.opt("command")]) }
            Glyph { symbol: Audio.muted ? "volume_off" : "volume_up"; on: !Audio.muted; onClicked: Audio.toggleMute() }
            Slide { anchors.verticalCenter: parent.verticalCenter; width: col.width - 114; tone: root.tone; value: Audio.volume; onMoved: v => Audio.set(v) }
        }
    }
}
"#;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_built_in_ones_are_sound() {
        let all: Vec<Type> = types().into_iter().filter(|t| !t.own).collect();
        assert!(all.len() >= 14, "{}", all.len());
        for t in &all {
            assert_eq!(t.broken, None, "{}", t.name);
            for o in &t.options {
                assert!(o.kind.check(&o.default).is_ok(), "{}: {} does not take its own default", t.name, o.key);
            }
        }
    }

    /// Qt's JavaScript is older than a browser's: these do not exist there, and
    /// what uses them stops without a word. Widgets were not saved because of one.
    #[test]
    fn the_shell_only_uses_what_qt_has() {
        fn walk(dir: &Path, found: &mut Vec<String>) {
            for e in std::fs::read_dir(dir).into_iter().flatten().flatten() {
                let p = e.path();
                if p.is_dir() {
                    walk(&p, found);
                } else if p.extension().is_some_and(|x| x == "qml" || x == "js") {
                    let text = std::fs::read_to_string(&p).unwrap_or_default();
                    let bad = |l: &&str| !l.trim_start().starts_with("//") && [".flatMap(", ".flat(", ".replaceAll(", ".findLast(", ".toSorted(", ".toReversed("].iter().any(|w| l.contains(w));
                    found.extend(text.lines().filter(bad).map(|l| format!("{}: {}", p.display(), l.trim())));
                }
            }
        }
        let mut found = vec![];
        walk(&crate::shell_dir(), &mut found);
        assert_eq!(found, Vec::<String>::new());
    }

    #[test]
    fn the_old_clock_and_weather_move_in() {
        let old = json!({ "bar": { "weather": { "places": [{}, {}, {}, {}] } }, "background": { "widgets": { "clock": { "enable": true, "style": "digital", "x": 94.7, "y": 85.5, "digital": { "showDate": true, "vertical": false, "font": { "size": 90, "weight": 300 } }, "quote": { "enable": false, "text": "x" } }, "weather": { "enable": true, "x": 60.9, "y": 266.7 } } } });
        let mut all = vec![];
        assert!(adopt(&old, (1920.0, 1080.0), &mut all));
        assert_eq!(all.iter().map(|w| w.kind.as_str()).collect::<Vec<_>>(), ["clock", "weather"]);
        assert_eq!((&all[0].set["design"], &all[0].set["weight"], &all[0].set["line"], &all[1].set["all"]), (&json!("side"), &json!(300), &json!(""), &json!(true)));
        assert!((all[1].x - 0.1177).abs() < 0.01 && all[0].x < 0.15);
        assert!(!adopt(&json!({}), (1.0, 1.0), &mut all) && all.len() == 2);
    }

    #[test]
    fn placing_and_setting() {
        let t: Type = serde_json::from_value(json!({"name":"note", "title":"Note", "options":[
            {"key":"size","title":"Size","kind":"number","min":1,"max":9,"step":1,"default":3}
        ]})).unwrap();
        let a = fresh(&t, &[]);
        let mut b = fresh(&t, std::slice::from_ref(&a));
        assert_eq!((a.id.as_str(), b.id.as_str()), ("note", "note-2"));
        let types = [t];
        set(&mut b, &types, "x", json!(7)).unwrap();
        set(&mut b, &types, "size", json!(5)).unwrap();
        set(&mut b, &types, "tone", json!("#ff0000")).unwrap();
        assert_eq!((b.x, &b.set["size"], b.tone.as_str()), (1.0, &json!(5), "#FF0000"));
        assert!(set(&mut b, &types, "size", json!(50)).is_err() && set(&mut b, &types, "nope", json!(1)).unwrap_err().contains("size"));
        assert!(set(&mut b, &types, "back", json!("wood")).is_err());
    }
}
