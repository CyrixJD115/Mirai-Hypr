//! Looks: whole desktops to keep and to come back to.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::looks::{self, Saved};
use den_core::{packs, theme};
use rt::{App, Handle};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

#[derive(Default)]
struct Looks(OnceLock<Handle>);

fn row(s: &Saved) -> Value {
    let pack = packs::resolve(&theme::folders(), &s.theme);
    let title = match &pack {
        Some(p) if p.auto => "Colours from its wallpaper",
        Some(p) => &p.title,
        None => packs::short_name(&s.theme),
    };
    let many = |n: usize, one: &str| if n == 1 { format!("1 {one}") } else { format!("{n} {one}s") };
    let cover = if s.wallpaper.is_empty() { pack.as_ref().map(|p| p.wallpaper.as_str()).unwrap_or_default() } else { &s.wallpaper };
    let bits = ["accent", "blue", "magenta", "red"].map(|k| pack.as_ref().and_then(|p| p.colors.get(k)));
    json!({ "key": s.name, "theme": title, "gone": pack.is_none(), "about": format!("{} · {}", many(s.settings, "setting"), many(s.widgets, "widget")), "cover": cover, "bits": bits, "at": s.at })
}

impl Page for Looks {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.0.set(rt.clone());
    }

    fn show(&self, _: &Den, rt: &Handle) {
        let all = looks::list();
        rt.list("looks", "key", all.iter().map(row).collect::<Vec<_>>());
        rt.set("looks", all.iter().map(|s| &s.name).collect::<Vec<_>>());
    }

    fn follow(&self, _: &Den) -> Vec<PathBuf> {
        vec![looks::folder()]
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let me = Arc::new(Looks::default());
    all.push(("Looks", me.clone()));
    app = s.on(app, "looks.save", |den, name: String| {
        den.store.flush();
        looks::save(&den.store, &name).map(|()| name.trim().to_owned())
    });
    app = s.on(app, "looks.wear", |den, name: String| looks::wear(&mut den.store, &name).map(|()| true));
    s.slow(app, "looks.remove", move |s, _, name: String| {
        looks::remove(&name)?;
        me.0.get().inspect(|rt| s.lock().show(rt));
        Ok(true)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn says_what_is_in_it() {
        let _s = Shared::for_tests();
        let saved = |theme: &str, wallpaper: &str| Saved { name: "x".into(), theme: theme.into(), wallpaper: wallpaper.into(), settings: 1, widgets: 2, at: 0 };
        let v = row(&saved("furarchy-ember", ""));
        assert_eq!((&v["theme"], &v["about"], &v["gone"]), (&json!("Ember"), &json!("1 setting · 2 widgets"), &json!(false)));
        assert!(v["cover"].as_str().unwrap().contains("furarchy-ember"));
        let v = row(&saved("furarchy-lost", "/a.png"));
        assert_eq!((&v["theme"], &v["cover"], &v["gone"]), (&json!("lost"), &json!("/a.png"), &json!(true)));
    }
}
