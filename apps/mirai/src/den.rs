//! What the window shows, made from the settings. The window keeps nothing of
//! its own that is worth saving.

use crate::light;
use crate::nav::{self, Entry, How};
use crate::pages::{Page, Pages};
use crate::scale;
use den_core::settings::catalog::places;
use den_core::settings::panels::Catalog;
use den_core::settings::{Kind, PAGES, Setting, Store};
use den_core::studio::Studio;
use den_core::{kitty, look, packs, style, theme};
use rt::Handle;
use serde_json::{Map, Value, json};
use std::path::PathBuf;
use std::process::Stdio;
use std::sync::Arc;

pub struct Den {
    pub store: Store,
    page: &'static Entry,
    /// Words on the page with all of Hyprland's options.
    pub filter: String,
    /// The panel, or the part of one, that is being looked at.
    pub picked: String,
    pub catalog: Result<Catalog, String>,
    /// A theme that is being made. The window wears it instead of the desktop's.
    pub studio: Option<Studio>,
    /// Asked when its page is opened.
    kitty: Option<String>,
    /// Those that are more than rows of settings, from the moment the window begins.
    pub pages: Pages,
}

/// What one row needs to know about a setting that does not change.
fn row(s: &Setting) -> Value {
    let mut v = serde_json::to_value(s).unwrap_or_default();
    v["key"] = s.id.clone().into();
    v
}

impl Den {
    pub fn open() -> Self {
        let mut store = Store::open();
        store.aside = true;
        Self { store, page: nav::find("Home").expect("in the list"), filter: String::new(), picked: String::new(), catalog: Catalog::read(), studio: None, kitty: None, pages: vec![] }
    }

    pub fn begin(&mut self, rt: &Handle) {
        // The shell's own reading of the catalog has more in it than Den needs:
        // sections, symbols, words to search by.
        let file = den_core::shell_dir().join("panel/catalog.json");
        let raw: Value = std::fs::read(&file).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default();
        rt.set("catalog", raw);
        rt.set("about", den_core::about::page());
        self.show(rt);
    }

    /// The page that is open, if it is one of its own.
    fn own(&self) -> Option<Arc<dyn Page>> {
        self.pages.iter().find(|(name, _)| *name == self.page.name).map(|(_, p)| p.clone())
    }

    /// Does only the old Den have all of this page?
    fn only_old(&self, name: &str) -> bool {
        self.pages.iter().any(|(n, p)| *n == name && !p.ready())
    }

    pub fn go(&mut self, rt: &Handle, name: &str) -> Result<(), String> {
        let to = nav::find(name).ok_or_else(|| format!("there is no page \u{201C}{name}\u{201D}"))?;
        if to.name != self.page.name && let Some(page) = self.own() {
            page.left(self, rt);
        }
        self.page = to;
        if let Some(page) = self.own() {
            page.open(self, rt);
        }
        if self.page.name == "Terminal" {
            self.kitty = kitty::version();
            // Installed since it was switched on, or taken out by hand.
            if self.store.get("desktop:kittyHolo") == true && !kitty::conf_file().exists() {
                kitty::dress(true);
            }
        }
        Ok(())
    }

    fn ids(&self) -> Vec<&Setting> {
        let Some(page) = nav::shows(self.page.how) else { return vec![] };
        if page != "everything" {
            return self.store.all.iter().filter(|s| s.page == page).collect();
        }
        let words = self.filter.trim();
        if words.is_empty() {
            // Long, so it begins with what was changed.
            let mine = |s: &&Setting| self.store.is_set(&s.id);
            let changed = self.store.all.iter().filter(|s| s.id.starts_with("hypr:")).filter(mine);
            return changed.chain(self.store.all.iter().filter(|s| s.page == "everything" && !mine(s))).take(40).collect();
        }
        self.store.search(words).into_iter().filter(|s| s.id.starts_with("hypr:")).take(60).collect()
    }

    /// What has to be on before a setting means something, and is there to be seen.
    fn needs(&self, s: &Setting) -> &'static str {
        let on = |plugin| self.store.plugins().get(plugin) == Some(&true);
        match s.section {
            "Vortex" if !on("vortex") => "Vortex",
            "Key sounds" if !on("keysounds") => "the key sounds",
            _ => "",
        }
    }

    /// Everything the window is bound to. What did not change is not sent.
    pub fn show(&self, rt: &Handle) {
        rt.set("look", self.tried(look::of(&self.store)));
        let rows = self.ids();
        let mut sections: Vec<(&str, Vec<Value>)> = vec![];
        for s in &rows {
            if !self.needs(s).is_empty() {
                continue;
            }
            let name = if self.page.how == How::Everything { "" } else { s.section };
            match sections.iter_mut().find(|(n, _)| *n == name) {
                Some((_, all)) => all.push(row(s)),
                None => sections.push((name, vec![row(s)])),
            }
        }
        // Before the page itself: its rows look for their values at once.
        rt.set("values", rows.iter().map(|s| (s.id.clone(), json!({ "v": self.value(s), "set": self.store.is_set(&s.id) }))).collect::<Map<_, _>>());
        self.show_panels(rt);
        match self.page.name {
            "Terminal" => rt.set("terminal", self.terminal()),
            "Hologram" => rt.set("scale", scale::state(&self.store)),
            _ => {}
        }
        let sections: Vec<Value> = sections.into_iter().map(|(name, rows)| json!({ "name": name, "deep": rows.iter().filter(|r| r["deep"] == true).count(), "rows": rows })).collect();
        let (mut file, own) = ("", self.own());
        let (large, kind) = match self.page.how {
            How::Rows(_, large) => (large, "rows"),
            How::Own(_, rows, large) if self.only_old(self.page.name) => (large, if rows.is_empty() { "old" } else { "part" }),
            How::Own(name, _, large) => {
                file = name;
                (large, "own")
            }
            How::Panels => ("At the edges of your screens", "panels"),
            How::Everything => ("All of Hyprland", "everything"),
            How::Home => ("", "home"),
            How::About => ("From Furarchy to the future", "about"),
        };
        // What it shows is there before it is.
        if let Some(page) = &own {
            page.show(self, rt);
        }
        let total = self.store.all.iter().filter(|s| s.id.starts_with("hypr:")).count();
        rt.set("page", json!({ "name": self.page.name, "large": large, "kind": kind, "file": file, "glyph": self.page.glyph, "sections": sections, "total": total }));
        let (back, again) = self.studio.as_ref().map_or_else(|| (self.store.can_undo(), self.store.can_redo()), |s| (s.can_undo(), s.can_redo()));
        rt.set("undo", back.unwrap_or_default());
        rt.set("redo", again.unwrap_or_default());
        self.follow(rt);
    }

    /// How it stands with the hologram in kitty, and what the sample shows.
    fn terminal(&self) -> Value {
        let mut v = kitty::state(self.kitty.as_deref());
        v["shares"] = self.store.kitty_shares().into();
        let worn = self.store.look().theme;
        v["themes"] = packs::list().iter().filter(|p| !p.auto).take(8).map(|p| json!({ "title": p.title, "accent": theme::Palette::from_colors(&p.colors).accent, "worn": p.name == worn })).collect();
        v
    }

    fn value(&self, s: &Setting) -> Value {
        let v = self.store.get(&s.id);
        if s.kind == Kind::Places { places(&v).into() } else { v }
    }

    /// The files other programs change what we show in.
    fn follow(&self, rt: &Handle) {
        let config = den_core::config_dir().join("furarchy");
        let mut all: Vec<PathBuf> = ["hyprland.json", "hypr-shell.json", "shell/config.json", "panels.json", "widgets.json", "agents.json", "reactions.json"].iter().map(|f| config.join(f)).collect();
        all.extend(["den-history.json", "panel-profile"].map(|f| den_core::state_dir().join(f)));
        all.push(kitty::conf_file());
        all.extend(theme::folders().iter().map(|d| d.join(self.store.look().theme).join("colors.toml")));
        all.extend(self.own().map(|p| p.follow(self)).unwrap_or_default());
        rt.follow(all);
    }

    /// While a theme is being made the window wears that instead.
    fn tried(&self, mut look: Value) -> Value {
        if let Some(s) = &self.studio {
            let d = s.draft();
            look["colors"] = json!(theme::Palette::from_colors(&d.colors));
            look["bits"] = packs::BITS.iter().filter_map(|b| d.colors.get(*b)).map(String::as_str).collect();
            (look["logo"], look["draft"]) = (json!(d.logo), json!(d.colors));
            // Under a hand that moves they come one after another, without a wave.
            look["dragged"] = s.dragged.into();
        }
        look
    }

    /// Undo or redo; of the theme that is being made, while there is one.
    pub fn step(&mut self, back: bool) -> Result<String, String> {
        match &mut self.studio {
            Some(s) => s.undo(back),
            None if back => self.store.undo(),
            None => self.store.redo(),
        }
    }

    /// Says what it is called.
    pub fn wear(&mut self, name: &str) -> Result<String, String> {
        let pack = packs::resolve(&theme::folders(), name).ok_or_else(|| format!("there is no theme '{name}'"))?;
        self.store.choose_theme(&pack, None).map(|()| pack.title)
    }

    /// Newest first.
    pub fn past(&self) -> Value {
        self.store.past().iter().rev().take(60).map(|c| {
            let (was, now) = if c.id == "style" { Self::places(&c.before, &c.after) } else { (self.words(&c.id, &c.before), self.words(&c.id, &c.after)) };
            json!({ "key": c.id, "name": c.name, "at": c.at, "was": was, "now": now })
        }).collect()
    }

    /// From where to where on the scale from modern to futuristic, if it moved at all.
    fn places(before: &Value, after: &Value) -> (String, String) {
        let at = |v: &Value| v.as_object().map(|v| format!("{:.0}", style::position(v))).unwrap_or_default();
        let both = (at(before), at(after));
        if both.0 == both.1 { Default::default() } else { both }
    }

    /// A value as people say it; nothing for what is too large to say.
    fn words(&self, id: &str, v: &Value) -> String {
        let Some(s) = self.store.setting(id) else { return String::new() };
        match (&s.kind, v) {
            (_, Value::Null) => "as usual".into(),
            (Kind::Switch, v) => if *v == json!(true) { "on".into() } else { "off".into() },
            (Kind::Number { step, unit, .. }, v) => v.as_f64().map(|n| number(n, *step, unit)).unwrap_or_default(),
            (Kind::Choice { of }, v) => of.iter().find(|(o, _)| o == v).map(|(_, n)| n.clone()).unwrap_or_default(),
            (_, Value::String(t)) => t.chars().take(24).collect(),
            _ => String::new(),
        }
    }

    pub fn search(&self, words: &str) -> Value {
        let q = words.trim().to_lowercase();
        let page = |e: &Entry| json!({ "name": e.name, "place": if self.only_old(e.name) { "Page in the old Den" } else { "Page" }, "value": "", "go": e.name, "row": "" });
        let pages: Vec<Value> = nav::all().filter(|e| q.is_empty() || e.name.to_lowercase().starts_with(&q)).take(if q.is_empty() { 9 } else { 3 }).map(page).collect();
        if q.is_empty() {
            return pages.into();
        }
        let themes = packs::list().into_iter().filter(|p| !p.auto && (p.title.to_lowercase().starts_with(&q) || "theme".starts_with(&q))).take(3);
        let themes = themes.map(|p| json!({ "name": format!("Wear {}", p.title), "place": "Theme", "value": "", "wear": p.name }));
        // What a panel and its parts can do is not in the settings' catalogue.
        let own = self.search_panels(&q);
        // Neither is what the other pages have. What is called like that comes first, the rest at the end.
        let more: Vec<Value> = self.pages.iter().flat_map(|(name, p)| p.find(self, &q).into_iter().take(2).map(|mut hit| {
            hit["go"] = (*name).into();
            hit
        })).take(3).collect();
        let (first, last): (Vec<Value>, Vec<Value>) = more.into_iter().partition(|h| h["name"].as_str().is_some_and(|n| n.to_lowercase().starts_with(&q)));
        let room = 9 - last.len();
        let settings = self.store.search(&q).into_iter().map(|s| {
            // A plugin's options have no page here.
            let e = nav::all().find(|e| nav::shows(e.how) == Some(s.page));
            let title = PAGES.iter().find(|(p, _)| *p == s.page).map_or("Everything", |(_, n)| n);
            let place = if s.section.is_empty() { title.to_owned() } else { format!("{title} › {}", s.section) };
            let name = e.map_or("Plugins", |e| e.name);
            json!({ "name": s.title, "place": place, "value": Some(self.store.get(&s.id)).filter(|v| !v.is_null()).map(|v| self.words(&s.id, &v)).unwrap_or_default(), "go": name, "row": s.id, "needs": self.needs(s) })
        });
        pages.into_iter().chain(themes).chain(own).chain(first).chain(settings).take(room).chain(last).collect()
    }
}

pub fn number(v: f64, step: f64, unit: &str) -> String {
    let n = if step.fract() == 0.0 { format!("{v:.0}") } else if (step * 10.0).fract() == 0.0 { format!("{v:.1}") } else { format!("{v:.2}") };
    if unit.is_empty() { n } else if unit == "%" || unit == "x" { format!("{n}{unit}") } else { format!("{n} {unit}") }
}

/// Where `den` is: beside this program, or somewhere in PATH.
pub fn program() -> PathBuf {
    let beside = std::env::current_exe().ok().map(|p| p.with_file_name("den")).filter(|p| p.is_file());
    let path = std::env::var_os("PATH").unwrap_or_default();
    beside.or_else(|| std::env::split_paths(&path).map(|d| d.join("den")).find(|p| p.is_file())).unwrap_or_else(|| "den".into())
}

/// `den`, which has the commands and the window from before.
pub fn old(args: &[&str], wait: bool) -> Result<(), String> {
    let mut c = light::child(program());
    c.args(args).stdin(Stdio::null()).stdout(Stdio::null());
    let gone = |e: std::io::Error| format!("Mirai Den Legacy does not start: {e}");
    if wait {
        let out = c.stderr(Stdio::piped()).output().map_err(gone)?;
        let said = String::from_utf8_lossy(&out.stderr);
        return if out.status.success() { Ok(()) } else { Err(said.trim().trim_start_matches("den: ").to_owned()) };
    }
    let mut child = c.spawn().map_err(gone)?;
    std::thread::spawn(move || child.wait());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn numbers_as_in_the_old_den() {
        assert_eq!(number(1.25, 0.25, "x"), "1.25x");
        assert_eq!(number(1.5, 0.1, ""), "1.5");
        assert_eq!(number(120.0, 1.0, "fps"), "120 fps");
    }
}
