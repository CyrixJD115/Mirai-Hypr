//! From modern to futuristic. One position from 0 to 100 says how the desktop
//! looks, and each part of the look may stand at one of its own. The table is
//! `shell/core/style.json`, which the shell reads as well.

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

/// Where the desktop stands. An older profile knows only on and off, and looks as it did.
pub fn position(desktop: &Map<String, Value>) -> f64 {
    let own = desktop.get("holoStyle").and_then(Value::as_f64).filter(|p| *p >= 0.0);
    own.unwrap_or(if desktop.get("hologram") == Some(&Value::Bool(false)) { 0.0 } else { 100.0 }).min(100.0)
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

/// What stands nearest, to call a position by.
pub fn name(at: f64) -> &'static str {
    let off = |n: &&Value| (n["at"].as_f64().unwrap_or(0.0) - at).abs();
    TABLE["names"].as_array().into_iter().flatten().min_by(|a, b| off(a).total_cmp(&off(b))).and_then(|n| n["name"].as_str()).unwrap_or_default()
}

/// All of it as it is drawn, with the user's own choices (glow, lines, grid,
/// reveal, duration) on top. `desktop` is what stands in `hypr-shell.json`.
///
/// Numbers: `at`, `radius` and `cut` (px), `line`, `glow`, `icon`, `grid`, `body`, `shade`, `shadow` (0 to 1,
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
        let own = num(&key(part), -1.0);
        let here = if own < 0.0 { at } else { own.min(100.0) };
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
    if desktop.get("holoDots") == Some(&Value::Bool(false)) {
        out.insert("grid".into(), json!(0.0));
    }
    // At 100 it is what the setting says; the others are shorter by as much as the table says.
    out.insert("duration".into(), json!((get(&out, "duration") * num("holoDuration", 520.0) / 520.0).clamp(120.0, 1200.0).round()));
    // Profiles from before the scale have "unfold" in the file, which nobody chose: only a position of its own means more.
    let reveal = desktop.get("holoReveal").and_then(Value::as_str).unwrap_or("auto");
    if at >= HALF && desktop.get("holoStyle").and_then(Value::as_f64).is_none_or(|p| p < 0.0) && reveal != "auto" || !matches!(reveal, "auto" | "unfold") {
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
}
