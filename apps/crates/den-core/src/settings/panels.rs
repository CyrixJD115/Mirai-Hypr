//! The panels at the edges of the screens: how many there are, where, and what
//! is in them. The shell draws them. What a panel and each part lets you set is
//! said in `shell/panel/catalog.json`, which both read, so nothing is said twice.

use super::Store;
use super::widgets::Opt;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::HashSet;
use std::fs::{self, File};
use std::path::Path;

pub mod made;
pub mod rules;

/// One thing in a panel.
#[derive(Clone, Default, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Part {
    /// Its own among all parts of all panels.
    pub id: String,
    pub kind: String,
    /// Only what differs from the catalog.
    pub set: Map<String, Value>,
    /// What is otherwise while something holds.
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub rules: Vec<rules::Rule>,
}

#[derive(Clone, Default, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Panel {
    pub id: String,
    pub name: String,
    /// Names of screens; they count while `where` is `chosen`.
    pub screens: Vec<String>,
    /// The drawer it is in, a part of another panel. It opens out of that one,
    /// so its edge and screens are that one's.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub within: String,
    pub set: Map<String, Value>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub rules: Vec<rules::Rule>,
    pub parts: Vec<Part>,
}

#[derive(Clone, Default, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Layout {
    /// The main screen's name. Empty, or one that is not there: the shell takes
    /// the largest, and of several the one in the middle.
    pub main: String,
    pub panels: Vec<Panel>,
    /// The other arrangements there are.
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub profiles: Vec<rules::Profile>,
}

/// The kind of part that has a panel of its own.
pub const DRAWER: &str = "drawer";

/// A kind of part.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Sort {
    pub name: String,
    pub title: String,
    pub help: String,
    #[serde(default)]
    pub category: String,
    /// The last one of these can't be removed.
    #[serde(default)]
    pub guard: bool,
    pub options: Vec<Opt>,
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Catalog {
    pub panel: Vec<Opt>,
    /// What every part has.
    pub part: Vec<Opt>,
    pub parts: Vec<Sort>,
    /// What a part of one's own is made of, and what every piece has.
    #[serde(default)]
    pub pieces: Vec<Sort>,
    #[serde(default)]
    pub piece: Vec<Opt>,
    #[serde(default)]
    pub sources: Vec<made::Source>,
    /// What rules can ask.
    #[serde(default)]
    pub facts: Vec<rules::Fact>,
}

impl Catalog {
    pub fn read() -> Result<Self, String> {
        let path = crate::shell_dir().join("panel/catalog.json");
        let text = fs::read(&path).map_err(|e| format!("{}: {e}", path.display()))?;
        serde_json::from_slice(&text).map_err(|e| format!("{}: {e}", path.display()))
    }

    pub fn sort(&self, kind: &str) -> Result<&Sort, String> {
        self.parts.iter().find(|s| s.name == kind).ok_or_else(|| {
            let all: Vec<&str> = self.parts.iter().map(|s| s.name.as_str()).collect();
            format!("there is no part '{kind}'; there are: {}", all.join(", "))
        })
    }

    /// What is known of `key` for this panel or part.
    pub fn option(&self, all: &Layout, id: &str, key: &str) -> Option<Opt> {
        if let (Some(k), Ok((i, j))) = (key.strip_prefix(made::OWN), all.at(id)) {
            return all.panels[i].parts[j].own().into_iter().find(|o| o.key == k);
        }
        let own = match all.at(id) {
            Ok((i, j)) => self.sort(&all.panels[i].parts[j].kind).ok()?.options.iter().chain(&self.part),
            Err(_) => self.panel.iter().chain(&[]),
        };
        own.into_iter().find(|o| o.key == key).cloned()
    }
}

/// 1.0 as 1: the shell knows no other way to write it, and must not seem to
/// have changed what it only read.
fn plain(v: Value) -> Value {
    match v.as_f64() {
        Some(n) if v.is_f64() && n.fract() == 0.0 && n.abs() < 1e9 => json!(n as i64),
        _ => v,
    }
}

/// Puts a value in, or takes it out again where it is what the catalog says.
/// `null` is the default, too.
fn put(set: &mut Map<String, Value>, options: &[&Opt], key: &str, v: &Value) -> Result<(), String> {
    let o = options.iter().find(|o| o.key == key).ok_or_else(|| {
        let all: Vec<&str> = options.iter().map(|o| o.key.as_str()).collect();
        format!("'{key}' can't be set here; there are: {}", all.join(", "))
    })?;
    let v = if v.is_null() { o.default.clone() } else { o.check(v).map_err(|e| format!("{}: {e}", o.title))? };
    let v = plain(v);
    if v == plain(o.default.clone()) { set.remove(key); } else { set.insert(key.into(), v); }
    Ok(())
}

impl Panel {
    pub fn put(&mut self, c: &Catalog, key: &str, v: &Value) -> Result<(), String> {
        match key {
            "name" => self.name = v.as_str().map(str::trim).filter(|s| !s.is_empty()).ok_or("a panel needs a name")?.into(),
            "screens" => {
                let names: Option<Vec<String>> = match v {
                    Value::Array(all) => all.iter().map(|s| s.as_str().map(str::to_owned)).collect(),
                    Value::String(s) => Some(s.split(',').map(str::trim).filter(|s| !s.is_empty()).map(str::to_owned).collect()),
                    _ => None,
                };
                self.screens = names.ok_or("screens must be names of screens")?;
                self.set.insert("where".into(), json!("chosen"));
            }
            _ => put(&mut self.set, &c.panel.iter().collect::<Vec<_>>(), key, v)?,
        }
        Ok(())
    }
}

impl Part {
    pub fn put(&mut self, c: &Catalog, key: &str, v: &Value) -> Result<(), String> {
        if let Some(done) = self.put_own(c, key, v) {
            return done;
        }
        let own = &c.sort(&self.kind)?.options;
        put(&mut self.set, &own.iter().chain(&c.part).collect::<Vec<_>>(), key, v)
    }
}

impl Layout {
    pub fn from_json(text: &[u8]) -> Result<Self, String> {
        let mut all: Self = serde_json::from_slice(text).map_err(|e| format!("panels.json: {e}"))?;
        for p in &mut all.panels {
            if p.name.trim().is_empty() { p.name = p.id.clone(); }
            let sets = std::iter::once(&mut p.set).chain(p.parts.iter_mut().map(|q| &mut q.set));
            sets.flat_map(Map::values_mut).for_each(|v| *v = plain(v.take()));
        }
        all.validate()?;
        all.free();
        for i in 0..all.profiles.len() {
            let name = all.profiles[i].name.clone();
            all.swap(&name)?;
            all.free();
            all.swap(&name)?;
        }
        Ok(all)
    }

    /// A panel whose drawer is gone, or is in itself, would never be seen again:
    /// it becomes one of its own.
    fn free(&mut self) {
        for i in 0..self.panels.len() {
            let mut at = i;
            let mut steps = 0;
            while !self.panels[at].within.is_empty() {
                let up = self.at(&self.panels[at].within).ok().filter(|&(p, q)| self.panels[p].parts[q].kind == DRAWER);
                steps += 1;
                match up {
                    Some((p, _)) if steps <= self.panels.len() => at = p,
                    _ => { self.panels[if up.is_some() { i } else { at }].within.clear(); break; }
                }
            }
        }
    }

    /// The panel in a drawer.
    pub fn inside(&self, part: &str) -> Option<&Panel> {
        self.panels.iter().find(|p| !p.within.is_empty() && p.within == part)
    }

    /// These parts and all that is in drawers among them.
    fn all_of<'a>(&'a self, parts: &[&'a Part]) -> Vec<&'a Part> {
        let mut all = parts.to_vec();
        let mut i = 0;
        while i < all.len() {
            if let Some(p) = self.inside(&all[i].id) { all.extend(&p.parts); }
            i += 1;
        }
        all
    }

    /// What must hold whoever wrote it. An unknown kind or option is let be:
    /// it may be of a newer shell, and must not cost the user the rest.
    pub fn validate(&self) -> Result<(), String> {
        let mut names = HashSet::new();
        for p in &self.profiles {
            if p.name.trim().is_empty() || p.name == rules::FIRST || !names.insert(&p.name) {
                return Err(format!("panels.json: a profile can't be called '{}', or there are two of it", p.name));
            }
            Self::sound(&p.panels)?;
        }
        Self::sound(&self.panels)
    }

    fn sound(panels: &[Panel]) -> Result<(), String> {
        let mut ids = HashSet::new();
        for p in panels {
            let parts = p.parts.iter().map(|q| (&q.id, &q.kind));
            for (id, kind) in std::iter::once((&p.id, &p.id)).chain(parts) {
                if id.trim().is_empty() || kind.trim().is_empty() {
                    return Err("panels.json: a panel or part has no id or kind".into());
                }
                if !ids.insert(id) {
                    return Err(format!("panels.json: there are two of '{id}'"));
                }
            }
        }
        Ok(())
    }

    fn fresh(&self, name: &str) -> String {
        let taken = |id: &str| self.panels.iter().any(|p| p.id == id || p.parts.iter().any(|q| q.id == id));
        (1..).map(|n| if n == 1 { name.to_owned() } else { format!("{name}-{n}") }).find(|id| !taken(id)).expect("endless")
    }

    pub fn panel(&mut self, id: &str) -> Result<&mut Panel, String> {
        let all: Vec<String> = self.panels.iter().map(|p| p.id.clone()).collect();
        self.panels.iter_mut().find(|p| p.id == id).ok_or_else(|| format!("there is no panel '{id}'; there are: {}", all.join(", ")))
    }

    /// The panel and place of a part.
    pub fn at(&self, id: &str) -> Result<(usize, usize), String> {
        self.panels.iter().enumerate().find_map(|(i, p)| Some((i, p.parts.iter().position(|q| q.id == id)?))).ok_or_else(|| format!("there is no part '{id}'; see: den panel list"))
    }

    pub fn part(&mut self, id: &str) -> Result<&mut Part, String> {
        let (i, j) = self.at(id)?;
        Ok(&mut self.panels[i].parts[j])
    }

    pub fn add(&mut self, name: &str) -> String {
        let id = self.fresh(&crate::plain_name(name).unwrap_or_else(|| "panel".into()));
        let name = if name.trim().is_empty() { &id } else { name.trim() };
        self.panels.push(Panel { id: id.clone(), name: name.into(), ..Panel::default() });
        id
    }

    /// What people call it: a panel's name, or what the part is.
    pub fn called(&self, c: &Catalog, id: &str) -> String {
        if let Some(p) = self.panels.iter().find(|p| p.id == id) {
            return p.name.clone();
        }
        let kind = self.at(id).map_or(id, |(i, j)| &self.panels[i].parts[j].kind);
        c.sort(kind).map_or_else(|_| kind.to_owned(), |s| s.title.clone())
    }

    /// Sets one thing of a panel or a part, and says it as the history does.
    pub fn change(&mut self, c: &Catalog, id: &str, key: &str, v: &Value) -> Result<String, String> {
        let name = self.called(c, id);
        if key == "rules" {
            let all = rules::Rule::list(v, c, self, id)?;
            if self.at(id).is_ok() { self.part(id)?.rules = all; } else { self.panel(id)?.rules = all; }
        } else if self.at(id).is_ok() {
            self.part(id)?.put(c, key, v)?;
        } else {
            self.panel(id).map_err(|e| format!("{e}; nor a part of that name"))?.put(c, key, v)?;
        }
        let what = c.option(self, id, key).map_or_else(|| match key {
            "name" => "Name",
            "screens" => "Screens",
            "rules" => "Rules",
            "pieces" => "Pieces",
            "allowed" => "Commands",
            _ => "Options",
        }.to_owned(), |o| o.title);
        Ok(format!("{name}: {what}"))
    }

    /// One option, or all of them, back to the catalog's.
    pub fn reset(&mut self, id: &str, key: Option<&str>) -> Result<(), String> {
        let set = if self.at(id).is_ok() { &mut self.part(id)?.set } else { &mut self.panel(id)?.set };
        match key {
            Some(key) => { set.remove(key).ok_or_else(|| format!("'{key}' is the default already"))?; }
            None => set.clear(),
        }
        Ok(())
    }

    /// Another like it: a panel with parts of its own, or a part beside the first.
    pub fn copy(&mut self, id: &str) -> Result<String, String> {
        if let Ok((i, j)) = self.at(id) {
            let part = self.panels[i].parts[j].clone();
            return Ok(self.twin(&part, i, j + 1));
        }
        let old = self.panel(id)?.clone();
        if !old.within.is_empty() {
            return self.copy(&old.within);
        }
        let i = self.twin_panel(&old, "");
        Ok(self.panels[i].id.clone())
    }

    /// A part like this one, with what is in it, at a place of a panel.
    fn twin(&mut self, part: &Part, panel: usize, place: usize) -> String {
        let id = self.fresh(&part.kind);
        self.panels[panel].parts.insert(place, Part { id: id.clone(), ..part.clone() });
        if let Some(p) = self.inside(&part.id).cloned() { self.twin_panel(&p, &id); }
        id
    }

    fn twin_panel(&mut self, old: &Panel, within: &str) -> usize {
        self.add(&old.name);
        let i = self.panels.len() - 1;
        let p = &mut self.panels[i];
        (p.set, p.rules, p.screens, p.within) = (old.set.clone(), old.rules.clone(), old.screens.clone(), within.into());
        for (j, part) in old.parts.iter().enumerate() { self.twin(part, i, j); }
        i
    }

    /// `place` counts from 0; without it, it goes to the end.
    pub fn insert(&mut self, c: &Catalog, panel: &str, kind: &str, place: Option<usize>) -> Result<String, String> {
        c.sort(kind)?;
        let id = self.fresh(kind);
        let parts = &mut self.panel(panel)?.parts;
        parts.insert(place.unwrap_or(usize::MAX).min(parts.len()), Part { id: id.clone(), kind: kind.into(), ..Part::default() });
        if kind == DRAWER {
            let up = self.panel(panel)?.set.clone();
            let inner = self.add("Drawer");
            let p = self.panel(&inner)?;
            for key in ["thick", "icon", "text", "magnify", "tone", "opacity", "cut", "glow"] {
                if let Some(v) = up.get(key) { p.set.insert(key.into(), v.clone()); }
            }
            p.within.clone_from(&id);
            p.put(c, "design", &json!("floating"))?;
        }
        Ok(id)
    }

    /// Whether it is the last way to a sidebar.
    fn last(&self, c: &Catalog, gone: &[&Part]) -> Result<(), String> {
        for part in gone {
            let Ok(sort) = c.sort(&part.kind) else { continue };
            let left = self.panels.iter().flat_map(|p| &p.parts).any(|q| q.kind == part.kind && !gone.iter().any(|g| g.id == q.id));
            if sort.guard && !left {
                return Err(format!("this has the last button of the {}; move that to another panel first", sort.title.to_lowercase()));
            }
        }
        Ok(())
    }

    pub fn remove(&mut self, c: &Catalog, id: &str) -> Result<(), String> {
        let whole = self.panels.iter().position(|p| p.id == id);
        // One in a drawer goes with the drawer.
        if let Some(within) = whole.map(|i| self.panels[i].within.clone()).filter(|w| !w.is_empty()) {
            return self.remove(c, &within);
        }
        let gone = match whole {
            Some(i) => self.all_of(&self.panels[i].parts.iter().collect::<Vec<_>>()),
            None => { let (i, j) = self.at(id)?; self.all_of(&[&self.panels[i].parts[j]]) }
        };
        self.last(c, &gone)?;
        let gone: HashSet<String> = gone.into_iter().map(|q| q.id.clone()).collect();
        self.panels.retain(|p| p.id != id && !gone.contains(&p.within));
        self.panels.iter_mut().for_each(|p| p.parts.retain(|q| !gone.contains(&q.id)));
        Ok(())
    }

    pub fn shift(&mut self, id: &str, panel: &str, place: Option<usize>) -> Result<(), String> {
        self.panel(panel)?;
        let (i, j) = self.at(id)?;
        if self.all_of(&[&self.panels[i].parts[j]]).iter().any(|q| self.inside(&q.id).is_some_and(|p| p.id == panel)) {
            return Err("a drawer can't go into itself".into());
        }
        let part = self.panels[i].parts.remove(j);
        let parts = &mut self.panel(panel)?.parts;
        parts.insert(place.unwrap_or(usize::MAX).min(parts.len()), part);
        Ok(())
    }

    /// The bar and the dock as they were set, made into panels: the same parts
    /// in the same order. What stood in both is only in the bar, and where there
    /// are several screens the full bar is on the main one.
    pub fn from_old(c: &Catalog, old: &Value, screens: &[String]) -> Result<Self, String> {
        let mut all = Self::default();
        let (bar, dock) = (&old["bar"], &old["dock"]);
        let or = |v: &Value, d: Value| if v.is_null() { d } else { v.clone() };
        let usual = json!(["codex", "claude", "zcode", "title", "space", "buttons", "|", "resources", "media", "workspaces", "clock", "battery", "|", "weather", "addons", "space2", "tray"]);
        let side = |vertical: bool, far: bool| if vertical { if far { "right" } else { "left" } } else if far { "bottom" } else { "top" };
        let upright = bar["vertical"] == true;
        let edge = side(upright, bar["bottom"] == true);
        let shown = |kind: &str| {
            let key = match kind {
                "codex" => "showCodex", "claude" => "showClaude", "zcode" => "showZCode", "title" => "showTitle", "buttons" => "showButtons", "resources" => "showResources",
                "media" => "showMedia", "workspaces" => "showWorkspaces", "clock" => "showClock", "battery" => "showBattery", "addons" => "showAddons", "tray" => "showTray",
                "weather" => return bar["weather"]["enable"] == true,
                _ => return true,
            };
            bar[key] != false
        };
        let (first, last) = if bar["swapSides"] == true { ("right", "left") } else { ("left", "right") };
        let own = bar["own"].as_object().filter(|o| !o.is_empty());
        let names = |v: &Value| v.as_array().into_iter().flatten().filter_map(|n| n.as_str().map(str::to_owned)).collect::<Vec<_>>();
        let island = old["island"]["enable"] == true && old["island"]["replaceBarMiddle"] == true && !upright;

        // One bar: its name, its screens, and the parts in three groups.
        let mut make = |name: &str, place: &str, on: Vec<String>, order: &[String], every: bool| -> Result<(), String> {
            let id = all.add(name);
            let set = |all: &mut Self, k: &str, v: Value| all.panel(&id)?.put(c, k, &v);
            if place == "chosen" { set(&mut all, "screens", json!(on))?; } else { set(&mut all, "where", json!(place))?; }
            set(&mut all, "edge", json!(edge))?;
            let length = bar["length"].as_f64().unwrap_or(100.0).clamp(40.0, 100.0);
            if length < 100.0 {
                set(&mut all, "fit", json!("custom"))?;
                set(&mut all, "length", json!(length))?;
                set(&mut all, "align", or(&bar["align"], json!("center")))?;
            }
            set(&mut all, "thick", json!(bar["thickness"].as_f64().unwrap_or(40.0).clamp(32.0, 72.0) + if upright { 6.0 } else { 0.0 }))?;
            set(&mut all, "design", json!(if bar["showBackground"] == false { "bare" } else { ["hug", "floating", "plain"][bar["cornerStyle"].as_u64().unwrap_or(0).min(2) as usize] }))?;
            set(&mut all, "margin", json!(5))?;
            set(&mut all, "adapt", json!(bar["cornerStyle"] == 1))?;
            set(&mut all, "opacity", or(&bar["opacity"], json!(100)))?;
            set(&mut all, "frames", json!(bar["borderless"] != true))?;
            set(&mut all, "gap", or(&bar["gap"], json!(14)))?;
            let hides = bar["autoHide"]["enable"] == true;
            set(&mut all, "hide", json!(if hides { if bar["autoHide"]["onlyWindows"] == true { "dodge" } else { "auto" } } else if bar["reserve"] == false { "below" } else { "always" }))?;
            set(&mut all, "wheelStart", json!("brightness"))?;
            set(&mut all, "wheelEnd", json!("volume"))?;

            let mut zones: [Vec<&str>; 3] = Default::default();
            let mut zone = 0;
            for name in order {
                if name == "|" { zone = (zone + 1).min(2); continue }
                let kind = name.trim_end_matches(|ch: char| ch.is_ascii_digit());
                // The room between the zones is a space of its own now.
                let fits = kind != "space" || zone == 1;
                if c.sort(kind).is_ok() && fits && (!every || shown(kind)) { zones[zone].push(kind); }
            }
            zones[0].insert(0, first);
            zones[2].push(last);
            if island { zones[1].retain(|k| !["workspaces", "clock", "battery"].contains(k)); let half = zones[1].len().div_ceil(2); zones[1].insert(half, "island"); }
            for (i, zone) in zones.iter().enumerate() {
                if i > 0 { all.insert(c, &id, "space", None)?; }
                for kind in zone {
                    let part = all.insert(c, &id, kind, None)?;
                    let mut set: Vec<(&str, Value)> = vec![];
                    if i == 1 && !["space", "line", "island"].contains(kind) { set.push(("frame", json!(if *kind == "workspaces" { "alone" } else { "shared" }))); }
                    if *kind == "weather" && i != 1 { set.push(("frame", json!("alone"))); }
                    match *kind {
                        "codex" | "claude" | "zcode" => {
                            set.push(("style", or(&bar[format!("{kind}Meter")], json!("gauge"))));
                            set.push(("every", or(&bar[format!("{kind}Seconds")], json!(8))));
                            set.push(("budget", or(&bar[format!("{kind}Budget")], json!(0))));
                        }
                        "buttons" => for (key, was) in [("snip", "showScreenSnip"), ("picker", "showColorPicker"), ("record", "showScreenRecord"), ("keyboard", "showKeyboardToggle"), ("mic", "showMicToggle"), ("dark", "showDarkModeToggle"), ("power", "showPerformanceProfileToggle")] {
                            if let Some(on) = bar["utilButtons"][was].as_bool() { set.push((key, json!(on))); }
                        },
                        "workspaces" => for (key, was) in [("shown", "shown"), ("icons", "showAppIcons"), ("mono", "monochromeIcons"), ("numbers", "alwaysShowNumbers"), ("delay", "showNumberDelay")] {
                            let v = &bar["workspaces"][was];
                            if !v.is_null() { set.push((key, v.clone())); }
                        },
                        "clock" => { set.push(("date", json!(bar["verbose"] != false))); set.push(("seconds", json!(old["time"]["secondPrecision"] == true))); }
                        "tray" => { set.push(("mono", json!(old["tray"]["monochromeIcons"] == true))); set.push(("open", json!(old["tray"]["invertPinnedItems"] == true))); }
                        _ => {}
                    }
                    // A value that is out of bounds now is not worth losing the panel for.
                    for (k, v) in set { if let Err(e) = all.part(&part)?.put(c, k, &v) { eprintln!("den: {part}: {e}"); } }
                }
            }
            Ok(())
        };
        let order = names(&or(&bar["layout"], usual));
        let mut order = order;
        // A part the list does not know yet is shown all the same, as before.
        for kind in ["workspaces", "clock", "tray"] {
            if !order.iter().any(|n| n == kind) && shown(kind) { order.push(kind.into()); }
        }
        let light: Vec<String> = ["title", "|", "workspaces", "|", "clock"].map(str::to_owned).into();
        let chosen = names(&bar["screenList"]);
        if let Some(own) = own {
            // The user has arranged the screens by hand already.
            for (screen, list) in own { make(&format!("Bar {screen}"), "chosen", vec![screen.clone()], &names(list), false)?; }
            // The rest still need one. Not "all": the others would have two.
            let rest: Vec<String> = screens.iter().filter(|s| !own.contains_key(*s)).cloned().collect();
            if !rest.is_empty() { make("Bar", "chosen", rest, &order, true)?; }
        } else if !chosen.is_empty() {
            make("Bar", "chosen", chosen, &order, true)?;
        } else if screens.len() > 1 {
            make("Bar", "main", vec![], &order, true)?;
            make("Small bar", "others", vec![], &light, false)?;
        } else {
            make("Bar", "all", vec![], &order, true)?;
        }

        if dock["enable"] == true {
            let id = all.add("Dock");
            let design = dock["design"].as_str().unwrap_or("floating");
            let in_bar = shown("resources");
            let set = [
                ("edge", or(&dock["side"], json!("bottom"))), ("where", json!(if dock["screens"] == "main" { "main" } else { "all" })),
                ("fit", json!(if design == "panel" { "fill" } else { "content" })),
                ("design", json!(match design { "panel" => "plain", "minimal" => "bare", "orbit" => "orbit", _ => "floating" })),
                ("adapt", json!(design == "floating")),
                ("hide", json!(match dock["hide"].as_str() { Some("never") => "always", Some("always") => "auto", _ => "dodge" })),
                ("icon", or(&dock["size"], json!(44))), ("thick", json!(dock["size"].as_f64().unwrap_or(44.0) + 18.0)), ("magnify", or(&dock["magnify"], json!(0.45))),
                ("spotlight", or(&dock["spotlight"], json!(true))), ("unfold", or(&dock["unfold"], json!(false))),
                ("gap", json!(0)), ("pad", json!(9)), ("super", json!(false)), ("trace", json!(false)),
            ];
            for (k, v) in set { all.panel(&id)?.put(c, k, &v)?; }
            if dock["launcher"] != false {
                let start = all.insert(c, &id, "start", None)?;
                if dock["startMenu"] == false { all.part(&start)?.put(c, "opens", &json!("launcher"))?; }
            }
            let line = match dock["separators"].as_str().unwrap_or("slice") { "slice" => "slice", "line" => "line", _ => "" };
            if dock["launcher"] != false && !line.is_empty() { let l = all.insert(c, &id, "line", None)?; all.part(&l)?.put(c, "style", &json!(line))?; }
            let apps = all.insert(c, &id, "apps", None)?;
            for (k, v) in [("previews", or(&dock["previews"], json!("hover"))), ("mark", or(&dock["indicator"], json!("bar"))), ("badges", or(&dock["badges"], json!(true))), ("mono", or(&dock["monochromeIcons"], json!(false))), ("divide", json!(!line.is_empty()))] {
                all.part(&apps)?.put(c, k, &v)?;
            }
            let meters: Vec<&str> = [("Cpu", "cpu", true), ("Ram", "memory", true), ("Gpu", "gpu", false), ("Temp", "heat", false), ("Fan", "fan", false), ("Disk", "disk", false), ("Battery", "battery", false)].into_iter()
                .filter(|(was, new, usual)| dock[format!("meter{was}")].as_bool().unwrap_or(*usual) && !(in_bar && ["cpu", "memory"].contains(new)) && design != "orbit").map(|m| m.1).collect();
            if !meters.is_empty() {
                if design == "panel" && dock["spread"] != false { all.insert(c, &id, "space", None)?; }
                else if !line.is_empty() { let l = all.insert(c, &id, "line", None)?; all.part(&l)?.put(c, "style", &json!(line))?; }
            }
            for metric in meters { let m = all.insert(c, &id, "meter", None)?; all.part(&m)?.put(c, "metric", &json!(metric))?; }
        }
        all.validate()?;
        Ok(all)
    }
}

fn lock(config: &Path) -> Result<File, String> {
    let dir = config.join("furarchy");
    let open = || {
        fs::create_dir_all(&dir)?;
        let f = File::options().create(true).append(true).open(dir.join(".panels.lock"))?;
        f.lock()?;
        Ok(f)
    };
    open().map_err(|e: std::io::Error| format!("cannot lock panels.json: {e}"))
}

impl Store {
    pub(super) fn read_panels(path: &Path) -> Result<Layout, String> {
        let bytes = match fs::read(path) {
            Ok(b) => b,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Layout::default()),
            Err(e) => return Err(format!("panels.json: {e}")),
        };
        Layout::from_json(&bytes)
    }

    pub fn list_panels() -> Result<Layout, String> {
        Self::read_panels(&crate::config_dir().join("furarchy/panels.json"))
    }

    /// Takes the lock before reading, so that nobody's change gets lost. It asks
    /// Hyprland nothing: the shell saves every step this way, and waits for it.
    pub fn panel_editor() -> Result<Self, String> {
        let guard = lock(&crate::config_dir())?;
        let mut store = Self::at(crate::config_dir(), crate::state_dir(), false);
        store.panels = Self::read_panels(&store.panels_file())?;
        store.panel_lock = Some(guard);
        Ok(store)
    }

    /// Once: the old bar and dock become panels. Not a step in the history, as
    /// going back would leave a desktop with none. False: there are some already.
    pub fn adopt_panels(config: &Path, screens: impl FnOnce() -> Vec<String>) -> Result<bool, String> {
        let _guard = lock(config)?;
        let (path, old) = (config.join("furarchy/panels.json"), config.join("furarchy/shell/config.json"));
        if path.exists() {
            return Ok(false);
        }
        let say = |p: &Path, e: &dyn std::fmt::Display| format!("{}: {e}", p.display());
        let was = match fs::read(&old) {
            Ok(text) => {
                let v = serde_json::from_slice(&text).map_err(|e| say(&old, &e))?;
                let kept = old.with_file_name("config.before-panels.json");
                crate::desktop::write(&kept, &text).map_err(|e| say(&kept, &e))?;
                v
            }
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => json!({}),
            Err(e) => return Err(say(&old, &e)),
        };
        let new = Layout::from_old(&Catalog::read()?, &was, &screens())?;
        crate::desktop::write(&path, &serde_json::to_vec_pretty(&new).map_err(|e| e.to_string())?).map_err(|e| say(&path, &e))?;
        Ok(true)
    }

    pub(super) fn begin_panel_change(&mut self) -> Result<(), String> {
        if self.panel_lock.is_none() {
            let guard = lock(&self.config)?;
            if self.panels != Self::read_panels(&self.panels_file())? {
                return Err("The panels changed elsewhere. Try again.".into());
            }
            self.panel_lock = Some(guard);
        }
        Ok(())
    }

    /// Only steps over the panels, and only the latest: never what else Den did.
    pub fn panel_history(&mut self, redo: bool) -> Result<String, String> {
        let next = if redo { self.history.undone.last() } else { self.history.done.last() };
        let c = next.filter(|c| c.id == "panels").ok_or("the latest change was not to the panels; see Den's history")?;
        let expected: Layout = serde_json::from_value(if redo { &c.before } else { &c.after }.clone()).map_err(|e| e.to_string())?;
        if expected != self.panels {
            return Err("panels.json was changed outside of Den".into());
        }
        if redo { self.redo() } else { self.undo() }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn kinds(p: &Panel) -> Vec<&str> {
        p.parts.iter().map(|q| q.kind.as_str()).collect()
    }

    #[test]
    fn the_catalog_takes_its_own_defaults() {
        let c = Catalog::read().unwrap();
        let mut names = HashSet::new();
        for s in &c.parts {
            assert!(names.insert(&s.name), "{} twice", s.name);
            let mut keys = HashSet::new();
            for o in s.options.iter().chain(&c.part) {
                assert!(keys.insert(&o.key), "{}: {} twice", s.name, o.key);
                assert_eq!(o.check(&o.default).as_ref(), Ok(&o.default), "{}: {}", s.name, o.key);
            }
        }
        for o in &c.panel { assert_eq!(o.check(&o.default).as_ref(), Ok(&o.default), "{}", o.key); }
        // The shell has a file for each.
        for s in &c.parts {
            let file = format!("panel/parts/{}{}.qml", s.name[..1].to_uppercase(), &s.name[1..]);
            assert!(crate::shell_dir().join(&file).is_file(), "{file}");
        }
    }

    fn on(n: usize) -> Vec<String> { (0..n).map(|i| format!("S{i}")).collect() }

    #[test]
    fn the_old_bar_and_dock_move_in() {
        let c = Catalog::read().unwrap();
        let old = json!({ "bar": { "thickness": 36, "showAddons": false, "weather": { "enable": true }, "workspaces": { "shown": 10, "monochromeIcons": false } },
            "dock": { "enable": true, "hide": "windows", "size": 44, "magnify": 0.45 } });
        let l = Layout::from_old(&c, &old, &on(3)).unwrap();
        assert_eq!(l.panels.iter().map(|p| p.id.as_str()).collect::<Vec<_>>(), ["bar", "small-bar", "dock"]);
        assert_eq!(kinds(&l.panels[0]), ["left", "codex", "claude", "zcode", "title", "buttons", "space", "resources", "media", "workspaces", "clock", "battery", "space", "weather", "tray", "right"]);
        assert_eq!(kinds(&l.panels[1]), ["left", "title", "space", "workspaces", "space", "clock", "right"]);
        // The processor and memory are in the bar, so not in the dock too.
        assert_eq!(kinds(&l.panels[2]), ["start", "line", "apps"]);
        assert_eq!((&l.panels[0].set["where"], &l.panels[0].set["thick"], &l.panels[2].set["hide"]), (&json!("main"), &json!(36), &json!("dodge")));
        let one = Layout::from_old(&c, &json!({ "bar": { "showResources": false, "vertical": true, "bottom": true, "swapSides": true }, "dock": { "enable": true, "design": "panel" } }), &on(1)).unwrap();
        assert_eq!((one.panels.len(), &one.panels[0].set["edge"]), (2, &json!("right")));
        assert_eq!((kinds(&one.panels[0])[0], kinds(&one.panels[1])), ("right", vec!["start", "line", "apps", "space", "meter", "meter"]));
        // Arranged by hand: one bar for each screen, and never two on one.
        let own = Layout::from_old(&c, &json!({ "bar": { "own": { "S0": ["clock"], "S2": ["title"] } } }), &on(3)).unwrap();
        assert_eq!(own.panels.iter().map(|p| p.screens.join("+")).collect::<Vec<_>>(), ["S0", "S2", "S1"]);
        // Nothing set at all is a desktop too.
        assert_eq!(Layout::from_old(&c, &json!({}), &on(1)).unwrap().panels.len(), 1);
    }

    #[test]
    fn arranging() {
        let c = Catalog::read().unwrap();
        let mut l = Layout::default();
        let (a, b) = (l.add("Top"), l.add("Top"));
        assert_eq!((a.as_str(), b.as_str()), ("top", "top-2"));
        let left = l.insert(&c, &a, "left", None).unwrap();
        let one = l.insert(&c, &a, "clock", Some(0)).unwrap();
        let two = l.insert(&c, &a, "clock", None).unwrap();
        l.part(&two).unwrap().put(&c, "zone", &json!("Asia/Tokyo")).unwrap();
        assert!(l.part(&one).unwrap().set.is_empty());
        l.shift(&two, &b, Some(9)).unwrap();
        assert_eq!((kinds(&l.panels[0]), kinds(&l.panels[1])), (vec!["clock", "left"], vec!["clock"]));
        // The way to a sidebar stays, also when its whole panel would go.
        assert!(l.remove(&c, &left).is_err() && l.remove(&c, &a).is_err());
        let copy = l.copy(&a).unwrap();
        assert!(l.remove(&c, &a).is_ok() && l.remove(&c, &copy).is_err());
        assert!(l.panel(&b).unwrap().put(&c, "thick", &json!(4000)).is_err());
        l.panel(&b).unwrap().put(&c, "thick", &json!(60)).unwrap();
        l.panel(&b).unwrap().put(&c, "thick", &json!(40)).unwrap();
        assert!(l.panels[0].set.is_empty(), "the default is not written");
        assert!(l.validate().is_ok());
        let twin = l.panels[1].parts[0].clone();
        l.panels[0].parts.push(twin);
        assert!(l.validate().is_err());
    }

    #[test]
    fn drawers() {
        let c = Catalog::read().unwrap();
        let mut l = Layout::default();
        let bar = l.add("Bar");
        let one = l.insert(&c, &bar, DRAWER, None).unwrap();
        let inner = l.inside(&one).unwrap().id.clone();
        let two = l.insert(&c, &inner, DRAWER, None).unwrap();
        let deep = l.inside(&two).unwrap().id.clone();
        l.insert(&c, &deep, "left", None).unwrap();
        assert!(l.shift(&one, &deep, None).is_err() && l.shift(&two, &inner, None).is_ok());
        // The way to a sidebar counts wherever it is.
        assert!(l.remove(&c, &one).is_err() && l.remove(&c, &inner).is_err());
        let copy = l.copy(&one).unwrap();
        assert_eq!((l.panels.len(), l.panels[0].parts.len()), (5, 2));
        assert_ne!(l.inside(&copy).unwrap().parts[0].id, two);
        l.remove(&c, &one).unwrap();
        assert_eq!((l.panels.len(), l.panels[0].parts.len()), (3, 1));
        assert!(l.remove(&c, &copy).is_err());
        assert_eq!(Layout::from_json(&serde_json::to_vec(&l).unwrap()).unwrap(), l);
        // Lost, or going round in a circle: seen again all the same.
        let lost = r#"{"panels":[{"id":"a","within":"gone"},{"id":"b","within":"y","parts":[{"id":"x","kind":"drawer"}]},{"id":"c","within":"x","parts":[{"id":"y","kind":"drawer"}]}]}"#;
        let l = Layout::from_json(lost.as_bytes()).unwrap();
        assert_eq!(l.panels.iter().map(|p| p.within.as_str()).collect::<Vec<_>>(), ["", "", "x"]);
    }

    #[test]
    fn changes_are_said_as_people_say_them() {
        let c = Catalog::read().unwrap();
        let mut l = Layout::default();
        let bar = l.add("Bar");
        let clock = l.insert(&c, &bar, "clock", None).unwrap();
        assert_eq!(l.change(&c, &bar, "thick", &json!(60)).unwrap(), "Bar: Thickness");
        assert_eq!(l.change(&c, &clock, "zone", &json!("Asia/Tokyo")).unwrap(), "Clock: Time zone");
        assert_eq!(l.change(&c, &bar, "screens", &json!("DP-1, DP-2")).unwrap(), "Bar: Screens");
        assert_eq!((l.panels[0].screens.len(), &l.panels[0].set["where"]), (2, &json!("chosen")));
        let twin = l.copy(&clock).unwrap();
        assert_eq!((twin.as_str(), l.panels[0].parts.len(), &l.panels[0].parts[1].set["zone"]), ("clock-2", 2, &json!("Asia/Tokyo")));
        l.change(&c, &clock, "zone", &Value::Null).unwrap();
        // What JavaScript writes back is the same as what it read.
        l.change(&c, &bar, "magnify", &json!(1.0)).unwrap();
        assert_eq!(l.panels[0].set["magnify"], json!(1));
        assert_eq!(Layout::from_json(serde_json::to_string(&l).unwrap().replace("\"magnify\":1", "\"magnify\":1.0").as_bytes()).unwrap(), l);
        l.reset(&bar, None).unwrap();
        l.reset(&twin, Some("zone")).unwrap();
        assert!(l.panels[0].parts.iter().all(|p| p.set.is_empty()) && l.reset(&twin, Some("zone")).is_err());
        assert!(l.change(&c, "nope", "thick", &json!(60)).is_err() && l.change(&c, &clock, "thick", &json!(60)).is_err());
    }

    #[test]
    fn moves_in_once_and_keeps_what_was() {
        let dir = std::env::temp_dir().join(format!("den-adopt-{}", std::process::id()));
        let (shell, file) = (dir.join("furarchy/shell"), dir.join("furarchy/panels.json"));
        fs::create_dir_all(&shell).unwrap();
        fs::write(shell.join("config.json"), "{ broken").unwrap();
        assert!(Store::adopt_panels(&dir, || on(1)).is_err() && !file.exists());
        fs::write(shell.join("config.json"), r#"{"bar":{"thickness":50}}"#).unwrap();
        assert_eq!(Store::adopt_panels(&dir, || on(1)), Ok(true));
        let first = fs::read(&file).unwrap();
        assert_eq!(Store::read_panels(&file).unwrap().panels[0].set["thick"], 50);
        assert_eq!(fs::read(shell.join("config.before-panels.json")).unwrap(), br#"{"bar":{"thickness":50}}"#);
        assert_eq!(Store::adopt_panels(&dir, || unreachable!()), Ok(false));
        assert_eq!(fs::read(&file).unwrap(), first);
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn steps_back_and_stale_windows() {
        let dir = std::env::temp_dir().join(format!("den-panels-{}", std::process::id()));
        let open = || Store::at(dir.join("config"), dir.join("state"), false);
        let (mut a, mut stale) = (open(), open());
        let mut l = Layout::default();
        l.add("Bar");
        a.set_panels("Add", &l).unwrap();
        a.flush_checked().unwrap();
        l.add("Other");
        assert!(stale.set_panels("Add", &l).is_err());
        stale.read_again();
        assert_eq!(stale.panels().panels.len(), 1);
        assert_eq!(stale.panel_history(false).unwrap(), "Add");
        stale.flush_checked().unwrap();
        a.read_again();
        assert!(a.panels().panels.is_empty());
        fs::remove_dir_all(dir).unwrap();
    }
}
