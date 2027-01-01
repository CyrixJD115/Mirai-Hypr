//! Signing in and locking, the picture while starting and the boot menu. What
//! is chosen here is a draft until it is used: these files are the system's.

use super::{Page, Pages};
use crate::Shared;
use crate::den::{self, Den};
use den_core::greet::{self, COLORS, Login, Menu, OPTIONS, Seen, Wish, kind_of, nice};
use den_core::job::Ear;
use den_core::{packs, theme};
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::path::Path;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

#[derive(Default)]
struct Draft {
    seen: Option<Seen>,
    /// The designs with their pictures, which stay the same while the page is open.
    designs: Value,
    login: Login,
    splash: String,
    menu: Menu,
    /// Which part the system is working on.
    busy: String,
}

#[derive(Default)]
struct Greeter {
    draft: Mutex<Draft>,
    window: OnceLock<Handle>,
}

impl Draft {
    /// How it is now, which is also what is chosen.
    fn take(&mut self, seen: Seen, designs: Value) {
        (self.login, self.splash, self.menu) = (seen.login.clone(), seen.splash.clone(), seen.menu.clone());
        (self.seen, self.designs) = (Some(seen), designs);
    }

    fn back(&mut self, part: &str) {
        let Some(s) = &self.seen else { return };
        match part {
            "login" => self.login = s.login.clone(),
            "splash" => self.splash.clone_from(&s.splash),
            _ => self.menu = s.menu.clone(),
        }
    }

    fn wish(&self, part: &str) -> Result<Wish, String> {
        let mut w = Wish::default();
        match part {
            "login" => w.login = Some(Login { theme: self.login.theme.clone(), options: self.login.known() }),
            "splash" => w.splash = Some(self.splash.clone()),
            "menu" => w.menu = Some(self.menu.clone()),
            _ => return Err(format!("there is no '{part}' here")),
        }
        Ok(w)
    }

    fn json(&self) -> Value {
        let Some(s) = &self.seen else { return Value::Null };
        let options: Vec<Value> = OPTIONS.iter().filter(|_| self.login.is_known()).map(|(key, title, help)| {
            let mut v = serde_json::to_value(kind_of(key)).unwrap_or_default();
            (v["key"], v["title"], v["help"], v["v"]) = ((*key).into(), (*title).into(), (*help).into(), self.login.value(key));
            v
        }).collect();
        let colors: Vec<Value> = COLORS.iter().filter_map(|(k, _)| Some(json!({ "key": k, "color": self.login.options.get(*k)? }))).collect();
        json!({
            "designs": self.designs, "busy": self.busy,
            "login": { "theme": self.login.theme, "now": s.login.theme, "changed": self.login != s.login, "options": options, "colors": colors },
            "splash": { "theme": self.splash, "now": s.splash, "changed": self.splash != s.splash },
            "menu": { "theme": self.menu.theme, "now": s.menu.theme, "changed": self.menu != s.menu, "seconds": self.menu.seconds },
        })
    }
}

fn look() -> (Seen, Value) {
    let root = greet::root();
    let seen = greet::look(&root);
    let tiles = |all: &[String], dir: fn(&Path, &str) -> std::path::PathBuf| all.iter().map(|n| json!({ "id": n, "name": nice(n), "picture": greet::picture(&dir(&root, n)) })).collect::<Value>();
    let mut logins = tiles(&seen.logins, greet::login_dir);
    // One without a picture is drawn in its colours, where Den knows them.
    for d in logins.as_array_mut().into_iter().flatten().filter(|d| d["picture"].is_null()) {
        let l = Login::of(&root, d["id"].as_str().unwrap_or_default());
        d["colors"] = if l.is_known() { json!(l.known()) } else { Value::Null };
    }
    let designs = json!({ "login": logins, "splash": tiles(&seen.splashes, greet::splash_dir), "menu": tiles(&seen.menus, greet::menu_dir) });
    (seen, designs)
}

struct Closing<'a>(&'a Task);
impl Ear for Closing<'_> {
    fn off(&self) -> bool {
        self.0.is_cancelled()
    }
}

impl Greeter {
    fn draft(&self) -> MutexGuard<'_, Draft> {
        self.draft.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn tell(&self) {
        if let Some(rt) = self.window.get() {
            rt.set("login", self.draft().json());
        }
    }

    fn apply(&self, part: &str) -> Result<&'static str, String> {
        let w = {
            let mut d = self.draft();
            if !d.busy.is_empty() {
                return Err("one after the other, please".into());
            }
            let w = d.wish(part)?;
            d.busy = part.into();
            w
        };
        self.tell();
        let done = greet::ask_root(&den::program(), &w);
        // What was chosen stays when it did not work.
        let fresh = done.is_ok().then(look);
        {
            let mut d = self.draft();
            d.busy.clear();
            if let Some((seen, designs)) = fresh {
                let (login, splash, menu) = (d.login.clone(), d.splash.clone(), d.menu.clone());
                d.take(seen, designs);
                // Drafts of the other parts are not lost.
                if part != "login" { d.login = login }
                if part != "splash" { d.splash = splash }
                if part != "menu" { d.menu = menu }
            }
        }
        self.tell();
        done.map(|()| "Done. You will see it at the next start.")
    }
}

impl Page for Greeter {
    fn open(&self, _den: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        let mut d = self.draft();
        if d.busy.is_empty() {
            let (seen, designs) = look();
            d.take(seen, designs);
        }
    }

    fn show(&self, _den: &Den, _rt: &Handle) {
        self.tell();
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Greeter::default());
    let p = page.clone();
    app = s.on(app, "login.design", move |_, (part, name): (String, String)| {
        let mut d = p.draft();
        match part.as_str() {
            // The one that is used comes back as it is.
            "login" => d.login = d.seen.as_ref().filter(|s| s.login.theme == name).map_or_else(|| Login::of(&greet::root(), &name), |s| s.login.clone()),
            "splash" => d.splash = name,
            _ => d.menu.theme = name,
        }
        Ok(())
    });
    let p = page.clone();
    app = s.on(app, "login.option", move |_, (key, v): (String, Value)| {
        let mut d = p.draft();
        if key == "seconds" {
            d.menu.seconds = v.as_f64().unwrap_or(5.0).clamp(1.0, 30.0) as u32;
            return Ok(());
        }
        d.login.set(&key, &v)
    });
    let p = page.clone();
    app = s.on(app, "login.colors", move |den, mine: bool| {
        let pack = packs::resolve(&theme::folders(), &den.store.look().theme).map(|p| packs::complete(&p.colors));
        if mine && pack.is_none() {
            return Err("the theme is gone".into());
        }
        p.draft().login.dress(&greet::root(), pack.as_ref().filter(|_| mine));
        Ok(())
    });
    let p = page.clone();
    app = s.on(app, "login.back", move |_, part: String| {
        p.draft().back(&part);
        Ok(())
    });
    let p = page.clone();
    app = s.slow(app, "login.preview", move |_, task, _: Value| {
        let l = p.draft().login.clone();
        greet::preview(&greet::root(), &l, &Closing(task))
    });
    app = s.slow(app, "login.lock", |s, _, _: Value| {
        s.lock().store.flush();
        den::call(&["lock", "preview"], true)
    });
    let p = page.clone();
    app = s.slow(app, "login.apply", move |_, _, part: String| p.apply(&part));
    all.push(("Login & lock", page));
    app
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_draft_until_it_is_used() {
        let mut d = Draft::default();
        assert_eq!(d.json(), Value::Null, "nothing is known yet");
        let login = Login { theme: "one".into(), options: [("effects", "high"), ("accent", "#112233"), ("font", "X")].map(|(k, v)| (k.to_owned(), v.to_owned())).into() };
        d.take(Seen { login, splash: "fox".into(), menu: Menu { theme: "neon".into(), seconds: 5 }, ..Seen::default() }, Value::Null);
        let v = d.json();
        assert_eq!((&v["login"]["changed"], v["login"]["options"].as_array().map(Vec::len), &v["login"]["colors"]), (&json!(false), Some(6), &json!([{ "key": "accent", "color": "#112233" }])));
        d.login.set("effects", &json!("off")).unwrap();
        d.menu.seconds = 9;
        let v = d.json();
        assert_eq!((&v["login"]["changed"], &v["splash"]["changed"], &v["menu"]["changed"]), (&json!(true), &json!(false), &json!(true)));
        let w = d.wish("login").unwrap();
        assert!(w.splash.is_none() && w.menu.is_none() && !w.login.unwrap().options.contains_key("font"));
        d.back("login");
        assert_eq!((d.json()["login"]["changed"].clone(), d.menu.seconds), (json!(false), 9));
    }
}
