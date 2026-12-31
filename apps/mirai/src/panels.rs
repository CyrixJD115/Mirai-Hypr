//! The panels as the window draws them, and what it may do to them.

use crate::den::{Den, number};
use den_core::settings::panels::{Catalog, Layout, Panel, Part, rules};
use den_core::settings::widgets::Opt;
use den_core::settings::{Kind, Store};
use den_core::system::{Screen, plugged};
use rt::Handle;
use serde::Deserialize;
use serde_json::{Map, Value, json};

/// Answers the id of what should be looked at next.
#[derive(Deserialize)]
#[serde(tag = "do", rename_all = "lowercase")]
pub enum Op {
    Set { id: String, key: String, value: Value },
    /// One option, or all of them.
    Reset { id: String, key: Option<String> },
    Add { name: String },
    Copy { id: String },
    Remove { id: String },
    Insert { panel: String, kind: String, place: Option<usize> },
    Move { id: String, panel: String, place: Option<usize> },
    Main { screen: String },
}

/// The screens there are, on the desktop. Without Hyprland there is one to
/// draw on, and the page says so.
pub fn screens() -> (Vec<Screen>, bool) {
    let all: Vec<Screen> = plugged().into_iter().map(|p| p.now).filter(|s| s.on && s.mirror.is_empty()).collect();
    if all.is_empty() { (vec![Screen { name: "Screen".into(), ..Screen::default() }], false) } else { (all, true) }
}

/// As the shell chooses it: the one that is set, else the largest, and of
/// several the one nearest to the middle of them all.
pub fn main_of<'a>(set: &str, all: &'a [Screen]) -> &'a str {
    if let Some(s) = all.iter().find(|s| s.name == set) {
        return &s.name;
    }
    let area = |s: &Screen| s.size().0 * s.size().1;
    let centre = |s: &Screen| s.x as f64 + s.size().0 / 2.0;
    let most = all.iter().map(area).fold(0.0, f64::max);
    let middle = all.iter().map(centre).sum::<f64>() / all.len().max(1) as f64;
    let off = |s: &Screen| (centre(s) - middle).abs();
    all.iter().filter(|s| area(s) >= most).min_by(|a, b| off(a).total_cmp(&off(b))).map_or("", |s| &s.name)
}

/// Every option with the value in force.
fn values(options: &[&Opt], set: &Map<String, Value>) -> Map<String, Value> {
    options.iter().map(|o| (o.key.clone(), set.get(&o.key).unwrap_or(&o.default).clone())).collect()
}

fn of_panel(c: &Catalog, p: &Panel) -> Map<String, Value> {
    values(&c.panel.iter().collect::<Vec<_>>(), &p.set)
}

fn of_part(c: &Catalog, p: &Part) -> Map<String, Value> {
    let own = c.sort(&p.kind).map(|s| s.options.as_slice()).unwrap_or_default();
    values(&own.iter().chain(&c.part).collect::<Vec<_>>(), &p.set)
}

/// About how long a part is, for the plan: only the shell knows it exactly.
/// Below nothing: it takes what is left.
fn length(kind: &str, v: &Map<String, Value>, icon: f64, thick: f64, scale: f64) -> f64 {
    let n = |k: &str| v.get(k).and_then(Value::as_f64).unwrap_or(0.0);
    let on = |k: &str| v.get(k) == Some(&json!(true));
    let count = |keys: &[&str]| keys.iter().filter(|k| on(k)).count() as f64;
    match kind {
        "space" if on("flexible") => -1.0,
        "space" => n("size"),
        "line" => 8.0,
        "apps" => (icon + 8.0) * 6.0,
        "start" => icon.min(thick) * n("size").max(50.0) / 100.0,
        "workspaces" => n("shown").max(1.0) * 26.0 * scale,
        "title" => n("most").min(260.0) * scale,
        "clock" => (60.0 + count(&["seconds"]) * 22.0 + count(&["date"]) * 80.0) * scale,
        "media" => n("width").max(60.0) + 30.0,
        "resources" => count(&["memory", "swap", "cpu"]).max(1.0) * 50.0 * scale,
        "buttons" => count(&["snip", "picker", "record", "keyboard", "mic", "dark", "power"]).max(1.0) * 30.0,
        "island" => n("width"),
        "weather" | "tray" => 90.0 * scale,
        "battery" | "codex" | "claude" | "zcode" => 58.0 * scale,
        _ => 36.0,
    }
}

impl Den {
    /// All of the page about them. The parts of the chosen panel are a list, so
    /// that a chip stays the same one while it moves.
    pub fn show_panels(&self, rt: &Handle) {
        let c = match &self.catalog {
            Ok(c) => c,
            Err(e) => return rt.set("panels", json!({ "problem": e, "all": [], "screens": [] })),
        };
        let layout = &self.store.panels().in_use();
        let (screens, seen) = screens();
        let main = main_of(&layout.main, &screens);
        let all: Vec<Value> = layout.panels.iter().map(|p| {
            // One in a drawer is where the panel is that has the drawer.
            let mut root = p;
            while let Ok((i, _)) = layout.at(&root.within) { root = &layout.panels[i]; }
            let mut v = of_panel(c, p);
            let above = of_panel(c, root);
            for key in ["edge", "where"] { v.insert(key.into(), above[key].clone()); }
            let on: Vec<&str> = screens.iter().map(|s| s.name.as_str()).filter(|s| match v["where"].as_str() {
                Some("main") => *s == main,
                Some("others") => *s != main,
                Some("chosen") => root.screens.iter().any(|n| n == s),
                _ => true,
            }).collect();
            let n = |k: &str| v[k].as_f64().unwrap_or(0.0);
            let parts: Vec<Value> = p.parts.iter().map(|q| {
                let w = of_part(c, q);
                let room = w["before"].as_f64().unwrap_or(0.0) + w["after"].as_f64().unwrap_or(0.0);
                let long = length(&q.kind, &w, n("icon"), n("thick"), n("text") / 100.0);
                json!({ "key": q.id, "sort": q.kind, "long": if long < 0.0 { long } else { long + room }, "frame": w["frame"], "v": w, "set": q.set.keys().collect::<Vec<_>>(), "rules": q.rules.len() })
            }).collect();
            json!({ "key": p.id, "name": p.name, "within": p.within, "rules": p.rules.len(), "screens": p.screens, "on": on, "v": v, "set": p.set.keys().collect::<Vec<_>>(), "parts": parts })
        }).collect();
        // What was picked may be gone: then its panel, or the first.
        let home = layout.at(&self.picked).map(|(i, _)| i).ok().or_else(|| layout.panels.iter().position(|p| p.id == self.picked)).unwrap_or(0);
        let still = layout.at(&self.picked).is_ok() || layout.panels.iter().any(|p| p.id == self.picked);
        let picked = if still { self.picked.clone() } else { layout.panels.first().map(|p| p.id.clone()).unwrap_or_default() };
        rt.list("chips", "key", all.get(home).map_or(&json!([]), |p| &p["parts"]));
        let place = |s: &Screen| { let (w, h) = s.size(); json!({ "name": s.name, "x": s.x, "y": s.y, "w": w, "h": h }) };
        rt.set("panels", json!({ "problem": "", "profile": rules::active(layout), "profiles": std::iter::once(rules::FIRST).chain(layout.profiles.iter().map(|p| p.name.as_str())).collect::<Vec<_>>(), "main": main, "own": layout.main, "seen": seen, "all": all, "home": home, "picked": picked, "screens": screens.iter().map(place).collect::<Vec<_>>() }));
    }

    pub fn arrange(&mut self, op: &Op) -> Result<String, String> {
        // Someone else may have moved things since: then once more, on top of it.
        self.arrange_once(op).or_else(|e| {
            if !e.contains("changed elsewhere") { return Err(e) }
            self.store.read_again();
            self.arrange_once(op)
        })
    }

    fn arrange_once(&mut self, op: &Op) -> Result<String, String> {
        let c = self.catalog.as_ref().map_err(Clone::clone)?;
        let mut all: Layout = self.store.panels().clone();
        let at = rules::active(&all);
        all.swap(&at)?;
        let mut next = self.picked.clone();
        let name = match op {
            Op::Set { id, key, value } => all.change(c, id, key, value)?,
            Op::Reset { id, key } => {
                all.reset(id, key.as_deref())?;
                format!("{}: as it was made", all.called(c, id))
            }
            Op::Add { name } => {
                next = all.add(name);
                format!("New panel {name}")
            }
            Op::Copy { id } => {
                next = all.copy(id)?;
                format!("{} copied", all.called(c, id))
            }
            Op::Remove { id } => {
                let name = all.called(c, id);
                next = all.at(id).map(|(i, _)| all.panels[i].id.clone()).unwrap_or_default();
                all.remove(c, id)?;
                format!("{name} removed")
            }
            Op::Insert { panel, kind, place } => {
                next = all.insert(c, panel, kind, *place)?;
                format!("{} added", all.called(c, &next))
            }
            Op::Move { id, panel, place } => {
                all.shift(id, panel, *place)?;
                format!("{} moved", all.called(c, id))
            }
            Op::Main { screen } => {
                all.main.clone_from(screen);
                "Main screen".into()
            }
        };
        all.swap(&at)?;
        self.store.set_panels(&name, &all)?;
        self.picked.clone_from(&next);
        Ok(name)
    }

    /// The old bar and dock as panels, for a desktop that has none yet.
    pub fn adopt(&mut self) -> Result<(), String> {
        self.store.flush();
        Store::adopt_panels(&den_core::config_dir(), || { let (all, seen) = screens(); all.into_iter().filter(|_| seen).map(|s| s.name).collect() })?;
        self.store.read_again();
        Ok(())
    }

    /// Options of the panels there are, by title, key or section.
    pub fn search_panels(&self, q: &str) -> Vec<Value> {
        let Ok(c) = &self.catalog else { return vec![] };
        let mut out = vec![];
        for p in &self.store.panels().in_use().panels {
            if p.name.to_lowercase().starts_with(q) {
                out.push(json!({ "name": p.name, "place": "Panel", "value": "", "go": "Panels", "row": "", "pick": p.id }));
            }
            let v = of_panel(c, p);
            for o in c.panel.iter().filter(|o| o.title.to_lowercase().contains(q)) {
                let value = match (&o.kind, &v[&o.key]) {
                    (Kind::Switch, v) => if *v == json!(true) { "on".into() } else { "off".into() },
                    (Kind::Number { step, unit, .. }, v) => v.as_f64().map(|n| number(n, *step, unit)).unwrap_or_default(),
                    (Kind::Choice { of }, v) => of.iter().find(|(x, _)| x == v).map(|(_, n)| n.clone()).unwrap_or_default(),
                    _ => String::new(),
                };
                out.push(json!({ "name": o.title, "place": format!("Panels › {}", p.name), "value": value, "go": "Panels", "row": o.key, "pick": p.id }));
            }
            for part in p.parts.iter().filter(|x| c.sort(&x.kind).is_ok_and(|s| s.title.to_lowercase().starts_with(q))) {
                let title = c.sort(&part.kind).map(|s| s.title.clone()).unwrap_or_default();
                out.push(json!({ "name": title, "place": format!("Panels › {}", p.name), "value": "", "go": "Panels", "row": "", "pick": part.id }));
            }
        }
        out.truncate(4);
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn screen(name: &str, x: i64, width: u32) -> Screen {
        Screen { name: name.into(), x, width, ..Screen::default() }
    }

    #[test]
    fn the_main_screen_is_the_one_the_shell_takes() {
        let all = [screen("C", 3840, 1920), screen("A", 0, 1920), screen("B", 1920, 1920)];
        assert_eq!(main_of("", &all), "B");
        assert_eq!(main_of("A", &all), "A");
        assert_eq!(main_of("gone", &[screen("S", 0, 1280), screen("L", 1280, 2560)]), "L");
    }
}
