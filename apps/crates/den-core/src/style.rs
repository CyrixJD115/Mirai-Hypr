//! From modern to futuristic. One position from 0 to 100 says how the desktop
//! looks, and each part of the look may stand at one of its own. The table is
//! `shell/core/style.json`, which the shell reads as well.

use serde::Deserialize;
use serde_json::{Map, Value, json};
use std::sync::LazyLock;

static TABLE: LazyLock<Value> = LazyLock::new(|| serde_json::from_str(include_str!("../../../../shell/core/style.json")).expect("shell/core/style.json is ours"));

/// The whole table: names, parts and what each position looks like.
pub fn table() -> &'static Value {
    &TABLE
}

/// From this on it counts as the hologram, for whoever knows only on and off.
pub const HALF: f64 = 50.0;

/// The setting that a part of the look has for a position of its own; below 0 it follows.
pub fn key(part: &str) -> String {
    let mut name = part.to_owned();
    if let Some(first) = name.get_mut(..1) {
        first.make_ascii_uppercase();
    }
    format!("style{name}")
}

/// A place that was chosen on the scale. Profiles from before it have none.
fn chosen(desktop: &Map<String, Value>) -> Option<f64> {
    desktop.get("holoStyle").and_then(Value::as_f64).filter(|p| *p >= 0.0)
}

/// Where the desktop stands. An older profile knows only on and off, and looks as it did.
pub fn position(desktop: &Map<String, Value>) -> f64 {
    chosen(desktop).unwrap_or(if desktop.get("hologram") == Some(&Value::Bool(false)) { 0.0 } else { 100.0 }).min(100.0)
}

/// These three go together: one of them changed may move the others.
const TOGETHER: [&str; 3] = ["holoReveal", "holoStyle", "hologram"];

pub(crate) fn goes_together(key: &str) -> bool {
    TOGETHER.contains(&key)
}

/// The three as they stand, for the way back. In this order they can be [`put`] again.
pub(crate) fn together(desktop: &Map<String, Value>) -> Value {
    json!({ "holoReveal": desktop.get("holoReveal").cloned().unwrap_or(json!("auto")), "holoStyle": chosen(desktop), "hologram": desktop.get("hologram") != Some(&json!(false)) })
}

/// Sets one of the three, and the others so that they agree.
pub(crate) fn put(desktop: &mut Map<String, Value>, key: &str, v: Value) {
    let (at, first) = (position(desktop), chosen(desktop).is_none());
    desktop.insert(key.into(), v);
    match key {
        "holoStyle" if chosen(desktop).is_some() => {
            // It was the default before the scale. Nobody chose it.
            if first && desktop.get("holoReveal").is_some_and(|r| r == "unfold") {
                desktop.insert("holoReveal".into(), json!("auto"));
            }
            desktop.insert("hologram".into(), json!(position(desktop) >= HALF));
        }
        // Only to the other side: "on" says nothing new where it is on already.
        "hologram" if !first && (at >= HALF) != (desktop[key] == true) => {
            desktop.insert("holoStyle".into(), json!(if desktop[key] == true { 100 } else { 0 }));
        }
        // One that is chosen holds everywhere, also where an old profile had a fade.
        "holoReveal" if first && desktop[key] != "auto" => {
            desktop.insert("holoStyle".into(), json!(at as i64));
        }
        _ => {}
    }
}

/// A place by what it is called, or as much of that as is clear: "half", "light futuristic".
/// "Follow" is what a part does without a place of its own.
pub fn find(words: &str) -> Option<f64> {
    let words = words.trim().to_lowercase();
    if words.is_empty() {
        return None;
    }
    if "follows".starts_with(&words) {
        return Some(-1.0);
    }
    let all = || TABLE["names"].as_array().into_iter().flatten().filter_map(|n| Some((n["name"].as_str()?.to_lowercase(), n["at"].as_f64()?)));
    all().find(|(n, _)| *n == words).or_else(|| all().find(|(n, _)| n.starts_with(&words))).map(|(_, at)| at)
}

fn points(what: &str, name: &str) -> &'static [Value] {
    TABLE[what][name].as_array().map(Vec::as_slice).unwrap_or_default()
}

fn number(name: &str, at: f64) -> f64 {
    let p: Vec<(f64, f64)> = points("numbers", name).iter().filter_map(|p| Some((p[0].as_f64()?, p[1].as_f64()?))).collect();
    let Some(next) = p.iter().position(|(x, _)| *x > at) else { return p.last().map_or(0.0, |l| l.1) };
    let ((x0, y0), (x1, y1)) = (p[next.saturating_sub(1)], p[next]);
    if x1 > x0 { y0 + (y1 - y0) * ((at - x0) / (x1 - x0)).clamp(0.0, 1.0) } else { y1 }
}

fn word(name: &str, at: f64) -> Value {
    let p = points("words", name);
    p.iter().rev().find(|p| p[0].as_f64().is_some_and(|x| x <= at)).or(p.first()).map_or(Value::Null, |p| p[1].clone())
}

/// What the table says for a number at the place of its part, without the user's own strengths.
pub(crate) fn plain(desktop: &Map<String, Value>, name: &str) -> f64 {
    let part = TABLE["parts"].as_object().into_iter().flatten().find(|(_, p)| p["has"].as_array().is_some_and(|h| h.iter().any(|h| h == name)));
    number(name, part.map_or_else(|| position(desktop), |(part, _)| place(desktop, part)))
}

/// Where a part stands.
fn place(desktop: &Map<String, Value>, part: &str) -> f64 {
    desktop.get(&key(part)).and_then(Value::as_f64).filter(|p| *p >= 0.0).map_or_else(|| position(desktop), |p| p.min(100.0))
}

/// What stands nearest, to call a position by.
pub fn name(at: f64) -> &'static str {
    let off = |n: &&Value| (n["at"].as_f64().unwrap_or(0.0) - at).abs();
    TABLE["names"].as_array().into_iter().flatten().min_by(|a, b| off(a).total_cmp(&off(b))).and_then(|n| n["name"].as_str()).unwrap_or_default()
}

/// All of it as it is drawn, with the user's own choices (glow, lines, grid,
/// reveal, duration) on top. `desktop` is what stands in `hypr-shell.json`.
///
/// Numbers: `at`, `radius` and `cut` (px), `line`, `glow`, `icon`, `grid`, `dots`, `body`, `shade`, `shadow` (0 to 1,
/// `line` and `glow` up to 2), `duration` (ms), `track` (px between the letters of labels).
/// Words: `name`, `reveal`, and the font for each use as `fonts.main`, `title`, `reading`, `numbers`, `label`,
/// `mono`. Switches: `hologram`, `heavy`, `ticks`, `caps`.
pub fn of(desktop: &Map<String, Value>) -> Map<String, Value> {
    let at = position(desktop);
    let num = |k: &str, or: f64| desktop.get(k).and_then(Value::as_f64).unwrap_or(or);
    let mut out = Map::new();
    let mut fonts = Map::new();
    let family = |v: &Value| TABLE["fonts"][v.as_str().unwrap_or("mono")].clone();
    for (part, about) in TABLE["parts"].as_object().into_iter().flatten() {
        let here = place(desktop, part);
        for has in about["has"].as_array().into_iter().flatten().filter_map(Value::as_str) {
            if !points("numbers", has).is_empty() {
                out.insert(has.into(), json!(number(has, here)));
            } else if part == "type" && has != "caps" {
                fonts.insert(has.into(), family(&word(has, here)));
            } else {
                out.insert(has.into(), word(has, here));
            }
        }
    }
    fonts.insert("mono".into(), family(&json!("mono")));
    let get = |o: &Map<String, Value>, k: &str| o.get(k).and_then(Value::as_f64).unwrap_or(0.0);
    out.insert("line".into(), json!(get(&out, "line") * num("holoLine", 1.0).clamp(0.0, 3.0)));
    out.insert("glow".into(), json!(get(&out, "glow") * num("holoGlow", 1.0).clamp(0.0, 2.0)));
    // Behind everything, not only inside: this one stays when the user wants none in the panels.
    out.insert("dots".into(), out["grid"].clone());
    if desktop.get("holoDots") == Some(&Value::Bool(false)) {
        out.insert("grid".into(), json!(0.0));
    }
    // At 100 it is what the setting says; the others are shorter by as much as the table says.
    out.insert("duration".into(), json!((get(&out, "duration") * num("holoDuration", 520.0) / 520.0).clamp(120.0, 1200.0).round()));
    // Whoever chose one has it everywhere. Before the scale, off was a fade whatever the file said.
    let reveal = desktop.get("holoReveal").and_then(Value::as_str).unwrap_or("auto");
    if reveal != "auto" && (chosen(desktop).is_some() || at >= HALF) {
        out.insert("reveal".into(), json!(reveal));
    }
    out.insert("at".into(), json!(at));
    out.insert("name".into(), json!(name(at)));
    out.insert("hologram".into(), json!(at >= HALF));
    out.insert("heavy".into(), json!(desktop.get("holoFrame").is_some_and(|f| f == "heavy")));
    out.insert("ticks".into(), json!(desktop.get("holoFrame").is_some_and(|f| f == "ticks")));
    out.insert("fonts".into(), fonts.into());
    out
}

/// The same for programs that draw with it.
#[derive(Clone, PartialEq, Debug, Deserialize)]
pub struct Style {
    pub at: f32,
    pub name: String,
    pub hologram: bool,
    pub radius: f32,
    pub cut: f32,
    pub line: f32,
    pub glow: f32,
    pub icon: f32,
    pub grid: f32,
    pub body: f32,
    pub shade: f32,
    pub shadow: f32,
    pub duration: f32,
    pub reveal: String,
    pub heavy: bool,
    pub ticks: bool,
    pub track: f32,
    pub caps: bool,
    pub fonts: Fonts,
}

/// The family for each use.
#[derive(Clone, PartialEq, Debug, Deserialize)]
pub struct Fonts {
    pub main: String,
    pub title: String,
    pub reading: String,
    pub numbers: String,
    pub label: String,
    pub mono: String,
}

impl Style {
    pub fn read(desktop: &Map<String, Value>) -> Self {
        serde_json::from_value(of(desktop).into()).expect("the table has all of it")
    }

    /// As the settings on the disk say.
    pub fn now() -> Self {
        Self::read(crate::theme::settings().as_ref().and_then(Value::as_object).unwrap_or(&Map::new()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(v: Value) -> Map<String, Value> {
        of(v.as_object().unwrap())
    }

    #[test]
    fn nobody_s_desktop_changes_on_upgrade() {
        let on = at(json!({ "hologram": true, "holoReveal": "unfold", "holoDuration": 520, "holoGlow": 1.0, "holoLine": 1.0 }));
        assert_eq!((&on["at"], &on["cut"], &on["glow"], &on["grid"], &on["line"], &on["duration"], &on["reveal"]), (&json!(100.0), &json!(14.0), &json!(1.0), &json!(1.0), &json!(1.0), &json!(520.0), &json!("unfold")));
        assert!(on["fonts"].as_object().unwrap().values().all(|f| f == "JetBrainsMono Nerd Font"), "one font for all, as before");
        assert_eq!(on["hologram"], true);
        let off = at(json!({ "hologram": false, "holoReveal": "unfold" }));
        assert_eq!((&off["at"], &off["radius"], &off["cut"], &off["reveal"], &off["hologram"]), (&json!(0.0), &json!(24.0), &json!(0.0), &json!("fade"), &json!(false)));
        assert_eq!(at(json!({ "hologram": true, "holoReveal": "scan" }))["reveal"], "scan");
        assert_eq!(at(json!({ "hologram": false, "holoReveal": "scan" }))["reveal"], "fade", "as it was");
    }

    #[test]
    fn every_place_between_is_one_too() {
        let half = at(json!({ "holoStyle": 50, "hologram": false }));
        assert_eq!((&half["hologram"], &half["name"], &half["reveal"]), (&json!(true), &json!("Half future, half modern"), &json!("sweep")));
        assert_eq!(half["fonts"]["main"], "Space Grotesk");
        assert_eq!(half["fonts"]["numbers"], "JetBrainsMono Nerd Font");
        let mut last = at(json!({ "holoStyle": 0 }));
        for p in 1..=100 {
            let now = at(json!({ "holoStyle": p }));
            for (k, up) in [("cut", true), ("line", true), ("glow", true), ("grid", true), ("icon", true), ("duration", true), ("radius", false), ("shade", false), ("shadow", false)] {
                let (a, b) = (last[k].as_f64().unwrap(), now[k].as_f64().unwrap());
                assert!(if up { b >= a } else { b <= a }, "{k} at {p}: {a} to {b}");
                // No step that is seen: a slider moves over it.
                assert!((b - a).abs() <= if k == "duration" { 9.0 } else { 0.75 }, "{k} at {p}: {a} to {b}");
            }
            last = now;
        }
    }

    #[test]
    fn a_part_may_stand_elsewhere() {
        let v = at(json!({ "holoStyle": 100, "styleType": 0, "styleShape": 25, "holoGlow": 0.5, "holoDots": false }));
        assert_eq!((&v["fonts"]["main"], &v["cut"], &v["radius"], &v["glow"], &v["grid"], &v["caps"]), (&json!("Space Grotesk"), &json!(0.0), &json!(13.0), &json!(0.5), &json!(0.0), &json!(false)));
        assert_eq!(v["reveal"], "unfold", "the others follow the whole");
        assert_eq!(at(json!({ "holoStyle": 900 }))["at"], 100.0);
        assert_eq!(key("shape"), "styleShape");
        for (_, part) in table()["parts"].as_object().unwrap() {
            for has in part["has"].as_array().unwrap().iter().filter_map(Value::as_str) {
                assert!(!points("numbers", has).is_empty() || !points("words", has).is_empty(), "{has}");
            }
        }
    }
    #[test]
    fn who_chooses_a_reveal_gets_it_everywhere() {
        let after = |v: Value, key: &str, to: Value| {
            let mut d = v.as_object().unwrap().clone();
            put(&mut d, key, to);
            d
        };
        // The scale is moved for the first time: the old default goes, a choice stays.
        let old = json!({ "hologram": true, "holoReveal": "unfold" });
        assert_eq!(Value::from(after(old.clone(), "holoStyle", json!(25))), json!({ "hologram": false, "holoReveal": "auto", "holoStyle": 25 }));
        assert_eq!(of(&after(json!({ "holoReveal": "scan" }), "holoStyle", json!(25)))["reveal"], "scan");
        // From then on "unfold" is one as well.
        for p in [0, 25, 50, 100] {
            let d = after(json!({ "holoStyle": p, "holoReveal": "auto" }), "holoReveal", json!("unfold"));
            assert_eq!(of(&d)["reveal"], "unfold", "{p}");
            assert_eq!(after(d.into(), "holoStyle", json!(12))["holoReveal"], "unfold");
        }
        let d = after(json!({ "hologram": false, "holoReveal": "unfold" }), "holoReveal", json!("unfold"));
        assert_eq!((&of(&d)["reveal"], &d["holoStyle"]), (&json!("unfold"), &json!(0)), "chosen in an old profile");
        // On and off, for whoever knows only that.
        assert_eq!(after(json!({ "holoStyle": 30, "hologram": false }), "hologram", json!(true))["holoStyle"], 100);
        assert_eq!(after(json!({ "holoStyle": 62, "hologram": true }), "hologram", json!(false))["holoStyle"], 0);
        assert_eq!(after(json!({ "holoStyle": 62, "hologram": true }), "hologram", json!(true))["holoStyle"], 62);
        assert!(!after(old, "hologram", json!(false)).contains_key("holoStyle"));
    }

    #[test]
    fn places_have_names() {
        for (words, is) in [("half", 50.0), ("Modern", 0.0), ("futuristic", 100.0), ("light futuristic", 62.0), ("heavy modern", 12.0), ("Heavy futuristic, mini modern", 88.0), ("follow", -1.0)] {
            assert_eq!(find(words), Some(is), "{words}");
        }
        assert!(find("baroque").is_none() && find(" ").is_none());
    }

    #[test]
    fn a_program_gets_all_of_it() {
        let all = Style::read(json!({ "holoStyle": 50, "holoFrame": "ticks", "holoGlow": 2 }).as_object().unwrap());
        assert!(all.hologram && all.ticks && all.caps && all.cut == 12.0 && all.glow == 1.0 && all.fonts.main == "Space Grotesk" && all.duration == 360.0);
        assert_eq!(plain(json!({ "holoStyle": 50, "holoGlow": 2, "styleGrid": 0 }).as_object().unwrap(), "glow"), 0.5);
        assert_eq!(plain(json!({ "holoStyle": 50, "styleGrid": 0 }).as_object().unwrap(), "grid"), 0.0);
    }
}
