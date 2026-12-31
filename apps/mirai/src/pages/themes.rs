//! Themes, and Theme Studio within the page: the draft is in `Den`, because the
//! whole window wears it.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::packs::{self, Pack};
use den_core::studio::{self, EFFECTS, HARMONIES, MAIN, Studio, TERMINAL, Turn};
use den_core::thumbs::{self, Queue};
use den_core::{desktop, extract, style, theme, theme_file};
use rt::{App, Handle};
use serde::Deserialize;
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::sync::{Arc, OnceLock};

#[derive(Default)]
struct Themes {
    window: OnceLock<Handle>,
}

/// What can be done to the theme that is being made.
#[derive(Deserialize)]
#[serde(tag = "do", rename_all = "lowercase")]
enum Op {
    Title { to: String },
    Color { key: String, to: String, #[serde(default)] dragged: bool },
    Turn { to: Turn },
    Harmony { to: String },
    Repair,
    Logo { to: String },
    Add { all: Vec<String> },
    Cover { at: String },
    Remove { at: String },
    Effect { to: String },
}

fn effect(id: &str) -> &'static str {
    EFFECTS.iter().find(|e| e.0 == id).map_or("Still", |e| e.1)
}

/// A theme as its card draws it, in its own colours.
fn card(p: &Pack, worn: &str) -> Value {
    let about = match p.wallpapers.len() {
        0 => "Palette only".to_owned(),
        1 => format!("{} · 1 wallpaper", effect(&p.effect)),
        n => format!("{} · {n} wallpapers", effect(&p.effect)),
    };
    let bits = ["accent", "blue", "magenta", "red", "orange"].map(|k| p.colors.get(k));
    json!({ "key": p.name, "title": p.title, "about": about, "logo": p.logo, "cover": p.wallpaper, "mine": p.mine, "worn": p.name == worn,
        "colors": theme::Palette::from_colors(&p.colors), "bits": bits })
}

fn edit(s: &mut Studio, op: Op) -> Result<(), String> {
    match op {
        Op::Title { to } => s.title(&to),
        Op::Color { key, to, dragged } => s.color(&key, &to, dragged)?,
        Op::Turn { to } => s.turn_to(to),
        Op::Harmony { to } => s.harmony(&to)?,
        Op::Repair => s.repair(),
        Op::Logo { to } => {
            if !to.is_empty() {
                theme_file::check_image(Path::new(&to), true)?;
            }
            s.logo(&to);
        }
        Op::Add { all } => {
            // What is fine comes in, also when another one is not.
            let (good, bad): (Vec<_>, Vec<_>) = all.into_iter().map(|p| theme_file::check_image(Path::new(&p), false).map(|()| p)).partition(Result::is_ok);
            s.add(good.into_iter().flatten().collect());
            bad.into_iter().collect::<Result<Vec<_>, _>>()?;
        }
        Op::Cover { at } => s.cover(&at),
        Op::Remove { at } => s.remove(&at),
        Op::Effect { to } => s.effect(&to)?,
    }
    Ok(())
}

/// Everything about the draft but its colours, which come with the window's.
fn show_studio(s: &Studio, rt: &Handle) {
    let d = s.draft();
    let named = |all: &[(&str, &str)]| all.iter().map(|(k, n)| json!([k, n])).collect::<Value>();
    rt.list("pictures", "at", d.wallpapers.iter().map(|w| json!({ "at": w, "cover": *w == d.wallpaper })).collect::<Vec<_>>());
    rt.set("studio", json!({
        "name": d.name, "title": d.title, "logo": d.logo, "cover": d.wallpaper, "effect": d.effect, "pictures": d.wallpapers.len(),
        "checks": studio::checks(&d.colors), "turn": s.turn(), "changed": s.changed(), "ready": s.ready(), "back": s.back,
        "main": named(&MAIN), "terminal": named(&TERMINAL), "effects": named(&EFFECTS), "harmonies": HARMONIES.map(|(k, n, _)| [k, n]),
    }));
}

impl Page for Themes {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
    }

    fn show(&self, den: &Den, rt: &Handle) {
        if let Some(s) = &den.studio {
            return show_studio(s, rt);
        }
        let look = den.store.look();
        let all = packs::list();
        let worn = packs::find(&all, &look.theme);
        rt.list("themes", "key", all.iter().filter(|p| !p.auto).map(|p| card(p, worn.map_or("", |w| &w.name))).collect::<Vec<_>>());
        let now = if look.wallpaper.is_empty() { worn.map_or("", |p| &p.wallpaper) } else { &look.wallpaper };
        rt.list("worn", "at", worn.iter().flat_map(|p| &p.wallpapers).map(|w| json!({ "at": w, "on": w == now })).collect::<Vec<_>>());
        rt.set("themes", worn.map(|p| json!({ "key": p.name, "title": p.title, "logo": p.logo, "mine": p.mine, "about": card(p, "")["about"], "pictures": p.wallpapers.len() })));
        rt.set("studio", Value::Null);
    }

    fn left(&self, den: &mut Den, _: &Handle) {
        den.studio = None;
    }

    fn follow(&self, _: &Den) -> Vec<PathBuf> {
        let own = &theme::folders()[0];
        let mut all = vec![own.clone()];
        for d in std::fs::read_dir(own).into_iter().flatten().flatten().take(60) {
            all.extend(["theme.json", "colors.toml"].map(|f| d.path().join(f)));
        }
        all
    }
}

/// Begins a draft that nobody sees yet: the page shows it once it is there.
fn begin(s: &Shared, make: impl FnOnce(&Den) -> Result<Studio, String>) -> rt::Result<bool> {
    let mut den = s.lock();
    let made = make(&den)?;
    den.studio = Some(made);
    Ok(true)
}

fn pack(name: &str) -> Result<Pack, String> {
    packs::resolve(&theme::folders(), name).ok_or_else(|| format!("there is no theme '{name}'"))
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let me = Arc::new(Themes::default());
    all.push(("Themes", me.clone()));

    // Small pictures, for whoever shows one. What is there already is answered,
    // the others are told of when they are made.
    let queue: Arc<OnceLock<Queue>> = Arc::default();
    let begun = queue.clone();
    app = app.on("small", move |rt, (at, width): (String, u32)| {
        if let Some(there) = thumbs::kept(&at, width) {
            return Ok(Some(there));
        }
        let rt = rt.clone();
        begun.get_or_init(|| Queue::new(move |at, width, made| rt.emit("small", json!({ "at": at, "width": width, "file": made.as_ref().ok(), "wrong": made.err() })))).want(&at, width);
        Ok(None)
    });
    app = app.on("small.forget", move |_, at: String| {
        queue.get().inspect(|q| q.forget(&at));
        Ok(())
    });

    app = s.on(app, "themes.picture", |den, at: String| {
        let p = pack(&den.store.look().theme)?;
        den.store.choose_theme(&p, Some(&at))
    });
    let asked = me.clone();
    app = s.slow(app, "themes.delete", move |s, _, name: String| {
        if s.lock().store.look().theme == name {
            return Err("switch to another theme before deleting this one".into());
        }
        packs::delete(&theme::folders(), &name)?;
        if let Some(rt) = asked.window.get() {
            s.lock().show(rt);
        }
        Ok(true)
    });
    app = s.slow(app, "themes.export", |s, _, folder: PathBuf| {
        let p = pack(&s.lock().store.look().theme)?;
        theme_file::export(&p, &folder.join(&p.name))
    });
    app = app.on("themes.prompt", |_, _: Value| Ok(theme_file::PROMPT));

    // ---- the studio ----

    let to = s.clone();
    app = app.on("studio.open", move |_, (name, copy): (String, bool)| begin(&to, |_| pack(&name).map(|p| Studio::new(&p, copy || !p.mine))));
    let to = s.clone();
    app = app.on("studio.fresh", move |_, _: Value| begin(&to, |den| pack(&den.store.look().theme).or_else(|_| pack(theme::DEFAULT)).map(|p| Studio::fresh(&p))));
    let to = s.clone();
    app = app.on("studio.paste", move |_, text: String| begin(&to, |_| {
        if text.trim().is_empty() {
            return Err("copy the theme JSON first".into());
        }
        theme_file::from_text(&text).map(Studio::from_draft)
    }));
    let to = s.clone();
    app = app.on("studio.import", move |_, file: PathBuf| begin(&to, |_| theme_file::from_file(&file).map(Studio::from_draft)));
    app = s.on(app, "studio.show", |_, _: Value| Ok(()));
    app = s.on(app, "studio.close", |den, _: Value| {
        den.studio = None;
        Ok(())
    });
    const NONE: &str = "no theme is being made";
    app = s.on(app, "studio.do", |den, op: Op| edit(den.studio.as_mut().ok_or(NONE)?, op));
    app = s.slow(app, "studio.extract", move |s, _, _: Value| {
        let cover = s.lock().studio.as_ref().ok_or(NONE)?.draft().wallpaper.clone();
        let colors = extract::from_file(Path::new(&cover))?;
        let Some(rt) = me.window.get() else { return Ok(()) };
        s.act(rt, |den| {
            den.studio.as_mut().ok_or(NONE)?.wear("Colours of the cover", &colors);
            Ok(())
        }).map_err(|e| e.0)
    });
    // It stays until the page has left it.
    app = s.on(app, "studio.save", |den, _: Value| {
        let made = den.studio.as_ref().ok_or(NONE)?;
        made.save(&mut den.store)
    });
    // How the desktop looks at a place between modern and futuristic; without one, as the user has it.
    app.on("studio.style", |_, at: Option<f64>| {
        let mut now = desktop::read(&desktop::file()).unwrap_or_default();
        if let Some(at) = at {
            for part in style::table()["parts"].as_object().into_iter().flatten() {
                now.remove(&style::key(part.0));
            }
            now.insert("holoStyle".into(), at.into());
        }
        Ok(style::of(&now))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_card_says_what_is_in_the_pack() {
        let all = packs::list_in(&[Path::new(env!("CARGO_MANIFEST_DIR")).join("../../themes")]);
        let c = card(packs::find(&all, "ember").unwrap(), "furarchy-ember");
        assert_eq!((&c["about"], &c["worn"], &c["mine"]), (&json!("Sparks · 3 wallpapers"), &json!(true), &json!(false)));
        assert!(c["colors"]["ink"].is_string() && c["bits"][4].is_string());
    }

    #[test]
    fn what_the_window_sends_is_understood() {
        let mut s = Studio::from_draft(theme_file::from_text(theme_file::template()).unwrap());
        for op in [json!({ "do": "title", "to": "Den" }), json!({ "do": "color", "key": "red", "to": "#ff0000" }), json!({ "do": "turn", "to": { "hue": 20 } }), json!({ "do": "repair" }), json!({ "do": "effect", "to": "grid" })] {
            edit(&mut s, serde_json::from_value(op).unwrap()).unwrap();
        }
        assert_eq!((s.draft().title.as_str(), s.draft().effect.as_str()), ("Den", "grid"));
        let add = json!({ "do": "add", "all": ["/nowhere.png"] });
        assert!(edit(&mut s, serde_json::from_value(add).unwrap()).unwrap_err().contains("nowhere"));
    }
}
