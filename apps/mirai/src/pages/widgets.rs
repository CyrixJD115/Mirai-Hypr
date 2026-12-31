//! Widgets on the desktop and in the Game Bar: where they lie, all of their
//! options, the catalogue, and widgets of one's own.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use crate::light;
use crate::panels::{main_of, screens};
use den_core::settings::widgets::edit::{self, GAME};
use den_core::settings::widgets::{self, Type, Widget};
use den_core::system::Screen;
use den_core::{hypr, packs, shell, theme};
use rt::{App, Handle};
use serde_json::{Map, Value, json};
use std::collections::BTreeSet;
use std::path::Path;
use std::process::Stdio;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

#[derive(Default)]
struct Widgets {
    seen: Mutex<Seen>,
    window: OnceLock<Handle>,
}

#[derive(Default)]
struct Seen {
    /// The kinds there are. Kept while the window is open: reading them takes a moment.
    types: Option<Vec<Type>>,
    screens: Vec<Screen>,
    /// What each of them wears, if that is a picture.
    walls: Vec<String>,
    /// Whether these are real, or only one to draw on.
    real: bool,
    /// The Game Bar is looked at, not the desktop.
    game: bool,
    words: String,
    /// Those that are unfolded.
    open: BTreeSet<String>,
    accent: String,
}

/// A widget's settings as the page's rows want them.
fn rows(w: &Widget, types: &[Type], screens: &[String], accent: &str) -> Value {
    let mut out: Vec<Value> = vec![];
    for f in edit::fields(w, types, screens) {
        let mut row = serde_json::to_value(&f.kind).unwrap_or_default();
        row["key"] = f.key.clone().into();
        row["title"] = f.title.into();
        row["help"] = "".into();
        row["v"] = edit::value(w, types, &f.key);
        row["set"] = (f.own && w.set.contains_key(&f.key)).into();
        row["shown"] = f.counts.into();
        let own = w.tone.starts_with('#');
        let colour = (f.key == "tone").then(|| {
            // A colour of one's own is one press away, and begins with the theme's.
            if !own && let Some(of) = row["of"].as_array_mut() {
                of.push(json!([accent, "Your own"]));
            }
            json!({ "key": "own tone", "title": "Your own colour", "help": "", "kind": "color", "v": w.tone, "set": false, "shown": own })
        });
        if out.last().is_none_or(|s| s["name"] != f.section) {
            out.push(json!({ "name": f.section, "rows": [] }));
        }
        let all = out.last_mut().and_then(|s| s["rows"].as_array_mut()).expect("just made");
        all.push(row);
        all.extend(colour);
    }
    out.into()
}

impl Widgets {
    fn seen(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Reads the kinds and the screens anew.
    fn look(&self, s: &Shared) {
        let types = widgets::types();
        let (screens, real) = screens();
        let look = s.lock().store.look();
        let cover = if look.wallpaper.is_empty() { packs::resolve(&theme::folders(), &look.theme).map(|p| p.wallpaper).unwrap_or_default() } else { look.wallpaper };
        let picture = |at: &String| ["png", "jpg", "jpeg", "webp"].iter().any(|e| at.to_lowercase().ends_with(&format!(".{e}")));
        let walls = screens.iter().map(|m| look.screens.get(&m.name).unwrap_or(&cover)).map(|at| if picture(at) { at.clone() } else { String::new() }).collect();
        let den = s.lock();
        {
            let mut seen = self.seen();
            (seen.types, seen.screens, seen.walls, seen.real) = (Some(types), screens, walls, real);
        }
        if let Some(rt) = self.window.get() {
            self.show(&den, rt);
        }
    }
}

/// Changes all of them at once. Someone else may have moved one since: then once more, on top of it.
fn change<R>(den: &mut Den, name: &str, act: impl Fn(&mut Vec<Widget>) -> Result<R, String>) -> Result<R, String> {
    let once = |den: &mut Den| {
        let mut all = den.store.widgets().to_vec();
        let done = act(&mut all)?;
        den.store.set_widgets(name, &all).map(|()| done)
    };
    once(den).or_else(|e| {
        if !e.contains("changed elsewhere") {
            return Err(e);
        }
        den.store.read_again();
        once(den)
    })
}

/// The files of a widget, in the file manager.
fn folder(at: &Path) -> Result<(), String> {
    let mut child = light::child("xdg-open").arg(at).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("{}: {e}", at.display()))?;
    std::thread::spawn(move || child.wait());
    Ok(())
}

impl Page for Widgets {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        let mut s = self.seen();
        s.words.clear();
        s.open.clear();
        s.accent = theme::palette().accent;
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let all = den.store.widgets();
        let mut s = self.seen();
        s.open.retain(|id| all.iter().any(|w| w.id == *id));
        let types = s.types.as_deref().unwrap_or_default();
        let kind = |w: &Widget| types.iter().find(|t| t.name == w.kind);
        let shown = edit::order(all, s.game);
        let cards: Vec<Value> = shown.iter().enumerate().filter(|(_, i)| edit::fits(kind(&all[**i]), &all[**i].id, &s.words)).map(|(n, &i)| {
            let (w, t) = (&all[i], kind(&all[i]));
            let problem = match t {
                Some(t) => t.broken.clone().unwrap_or_default(),
                None if s.types.is_some() => "Its files are missing. Put the folder back and look again.".into(),
                None => String::new(),
            };
            json!({
                "key": w.id, "kind": w.kind, "title": t.map_or(&w.kind, |t| &t.title), "symbol": t.map_or("widgets", |t| t.symbol.as_str()), "place": w.whereabouts(),
                "game": w.in_game_bar(), "pin": w.pin, "away": w.away, "first": n == 0, "last": n + 1 == shown.len(), "problem": problem, "whole": t.is_some_and(|t| t.broken.is_none()),
            })
        }).collect();
        rt.list("widgets", "key", &cards);
        // On the plan each lies where it lies, whatever is looked for. The last is on top.
        let spots: Vec<Value> = all.iter().map(|w| {
            let (wide, high) = edit::room(w, types);
            let t = kind(w);
            json!({
                "key": w.id, "title": t.map_or(&w.kind, |t| &t.title), "symbol": t.map_or("widgets", |t| t.symbol.as_str()), "game": w.in_game_bar(), "screen": w.screen, "px": w.x, "py": w.y,
                "wide": wide * w.scale, "high": high * w.scale, "turn": w.turn, "tone": w.tone, "back": w.back, "locked": w.locked, "away": w.away, "clear": w.opacity,
            })
        }).collect();
        rt.list("spots", "key", &spots);

        let mut groups: Vec<(&str, Vec<Value>)> = vec![];
        for t in types.iter().filter(|t| t.broken.is_none()) {
            let group = if t.category.is_empty() { "Others" } else { &t.category };
            let count = all.iter().filter(|w| w.kind == t.name && w.in_game_bar() == s.game).count();
            let one = json!({ "name": t.name, "title": t.title, "symbol": t.symbol, "help": t.help, "own": t.own, "count": count, "fits": edit::fits(Some(t), "", &s.words) });
            match groups.iter_mut().find(|(n, _)| *n == group) {
                Some((_, all)) => all.push(one),
                None => groups.push((group, vec![one])),
            }
        }
        groups.sort_by_key(|g| g.0);
        let names: Vec<String> = if s.real { s.screens.iter().map(|m| m.name.clone()).collect() } else { vec![] };
        let main = main_of(&den.store.panels().main, &s.screens);
        let on_desktop = all.iter().filter(|w| !w.in_game_bar()).count();
        rt.set("details", all.iter().filter(|w| s.open.contains(&w.id)).map(|w| (w.id.clone(), rows(w, types, &names, &s.accent))).collect::<Map<_, _>>());
        rt.set("things", json!({
            "game": s.game, "seen": s.types.is_some(), "real": s.real, "words": s.words, "desktop": on_desktop, "bar": all.len() - on_desktop, "found": cards.len(), "compact": den.store.get("shell:overlay.compact") == true,
            "open": s.open, "groups": groups.into_iter().map(|(name, all)| json!({ "name": name, "all": all })).collect::<Vec<_>>(),
            "broken": types.iter().filter_map(|t| Some(json!({ "name": t.name, "why": t.broken.as_ref()? }))).collect::<Vec<_>>(),
            "screens": s.screens.iter().zip(&s.walls).map(|(m, wall)| { let (w, h) = m.size(); json!({ "name": m.name, "x": m.x, "y": m.y, "w": w, "h": h, "main": m.name == main, "wall": wall }) }).collect::<Vec<_>>(),
        }));
    }

    fn find(&self, den: &Den, words: &str) -> Vec<Value> {
        let s = self.seen();
        let kind = |w: &Widget| s.types.iter().flatten().find(|t| t.name == w.kind).map_or_else(|| w.kind.clone(), |t| t.title.clone());
        den.store.widgets().iter().map(|w| (w, kind(w))).filter(|(w, title)| w.id.contains(words) || title.to_lowercase().contains(words))
            .map(|(w, title)| json!({ "name": title, "place": format!("Widgets › {}", w.whereabouts()), "value": "", "row": w.id })).collect()
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Widgets::default());
    all.push(("Widgets", page.clone()));

    let p = page.clone();
    app = s.slow(app, "widgets.look", move |s, _, again: bool| {
        if again {
            // The shell looks for new ones as well, if it runs.
            let _ = shell::tell(&["widgets", "refresh"]);
            s.lock().store.read_again();
        }
        p.look(s);
        Ok(())
    });
    let p = page.clone();
    app = s.on(app, "widgets.side", move |_, game: bool| {
        let mut seen = p.seen();
        if std::mem::replace(&mut seen.game, game) != game {
            seen.open.clear();
        }
        Ok(())
    });
    let p = page.clone();
    app = s.on(app, "widgets.filter", move |_, words: String| {
        p.seen().words = words;
        Ok(())
    });
    let p = page.clone();
    app = s.on(app, "widgets.open", move |_, (id, on): (String, bool)| {
        let mut seen = p.seen();
        if on { seen.open.insert(id); } else { seen.open.remove(&id); }
        Ok(())
    });

    // A new one is unfolded, on the side that it is on.
    let p = page.clone();
    let join = move |den: &mut Den, kind: &str, game: bool, copy: Option<&str>| {
        let types = p.seen().types.clone().unwrap_or_default();
        let name = copy.map_or_else(|| format!("Adding {kind}"), |id| format!("Copy of {id}"));
        let id = change(den, &name, |all| {
            let old = copy.map(|id| all.iter().find(|w| w.id == id).cloned().ok_or("This widget is gone.")).transpose()?;
            let new = edit::another(&types, all, old.as_ref().map_or(kind, |w| &w.kind), old.as_ref().map_or(game, |w| w.in_game_bar() != game), old.as_ref())?;
            let id = new.id.clone();
            all.push(new);
            Ok(id)
        })?;
        let mut seen = p.seen();
        seen.game = den.store.widgets().last().is_some_and(Widget::in_game_bar);
        seen.words.clear();
        seen.open.insert(id.clone());
        Ok(id)
    };
    let (p, put) = (page.clone(), join.clone());
    app = s.on(app, "widgets.add", move |den, kind: String| {
        let game = p.seen().game;
        put(den, &kind, game, None)
    });
    // Beside it, or to the other place.
    app = s.on(app, "widgets.copy", move |den, (id, across): (String, bool)| join(den, "", across, Some(&id)));
    app = s.on(app, "widgets.move", |den, (id, up): (String, bool)| {
        change(den, &format!("Order of {id}"), |all| {
            edit::reorder(all, &id, up);
            Ok(())
        })
    });
    app = s.on(app, "widgets.remove", |den, id: String| {
        change(den, &format!("Widget {id} removed"), |all| {
            all.retain(|w| w.id != id);
            Ok(id.clone())
        })
    });
    let p = page.clone();
    app = s.on(app, "widgets.set", move |den, (id, key, v): (String, String, Value)| {
        let types = p.seen().types.clone().unwrap_or_default();
        change(den, &format!("Widget {id} · {key}"), |all| edit::change(all, &types, &id, &key, Some(v.clone()).filter(|v| !v.is_null())))?;
        if key == "screen" {
            p.seen().game = v == GAME;
        }
        Ok(())
    });
    // Both at once, so that a drag is one step to undo.
    app = s.on(app, "widgets.place", |den, (id, x, y): (String, f64, f64)| {
        change(den, &format!("Widget {id} moved"), |all| {
            edit::change(all, &[], &id, "x", Some(x.into()))?;
            edit::change(all, &[], &id, "y", Some(y.into()))
        })
    });

    // Its files; and new ones, from the beginning or from another.
    let p = page.clone();
    app = s.on(app, "widgets.folder", move |_, kind: String| {
        let at = p.seen().types.iter().flatten().find(|t| t.name == kind).map(|t| t.folder.clone());
        folder(&at.ok_or("Its files are missing.")?)
    });
    let p = page.clone();
    app = s.slow(app, "widgets.make", move |s, _, (name, from): (String, String)| {
        let at = if from.is_empty() { widgets::create(&name) } else { widgets::fork(&widgets::types(), &from, &name) }?;
        let _ = shell::tell(&["widgets", "refresh"]);
        p.seen().words = at.file_name().unwrap_or_default().to_string_lossy().into_owned();
        p.look(s);
        folder(&at)?;
        Ok(at)
    });
    // Where they are arranged by hand.
    s.on(app, "widgets.arrange", move |den, _: Value| {
        den.store.flush();
        let to = if page.seen().game { "quickshell:overlayToggle" } else { "furarchy:widgets" };
        hypr::eval(&format!("hl.dispatch(hl.dsp.global('{to}'))"))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_colour_of_ones_own_is_one_press_away() {
        let mut w = Widget { id: "a".into(), kind: "a".into(), ..Widget::default() };
        let look = |w: &Widget| {
            let v = rows(w, &[], &[], "#112233");
            let all = v[1]["rows"].as_array().unwrap().clone();
            (all[0]["of"].as_array().unwrap().last().unwrap().clone(), all[1]["shown"].clone(), v[1]["name"].clone())
        };
        assert_eq!(look(&w), (json!(["#112233", "Your own"]), json!(false), json!("Appearance")));
        w.tone = "#ABCDEF".into();
        assert_eq!(look(&w), (json!(["#ABCDEF", "Your own"]), json!(true), json!("Appearance")));
    }
}
