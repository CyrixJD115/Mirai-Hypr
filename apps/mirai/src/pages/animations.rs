//! Animations: the effects of windows as films of the plugin's own shader,
//! whole styles, and every animation with its curve.

use super::{Page, Pages};
use crate::den::{self, Den};
use crate::Shared;
use den_core::curve::{self, CURVES, CLOSES, DAMPING, Edit, FILM, HIGH, LOW, STIFFNESS, STYLES, Set, TIME};
use den_core::film::{self, EFFECTS, Timing};
use den_core::plugins::{self, Plugin};
use den_core::settings::Kind;
use den_core::settings::desk::{ANIMS, Curve};
use den_core::tuner::{self, Tuner};
use rt::{App, Handle};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

/// Of an effect's film, a style's and a curve: enough that nobody sees them.
const STEPS: [usize; 3] = [240, 160, 90];

#[derive(Default)]
struct At {
    chosen: Option<&'static str>,
    vortex: Option<Plugin>,
    /// The plugin is being built, for as long as that takes.
    busy: bool,
}

#[derive(Default)]
struct Animations {
    at: Mutex<At>,
    window: OnceLock<Handle>,
}

impl Animations {
    fn at(&self) -> MutexGuard<'_, At> {
        self.at.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn chosen(&self) -> &'static str {
        self.at().chosen.unwrap_or("windowsIn")
    }

    /// An edit of the one that is chosen, or of all.
    fn edit(&self, den: &mut Den, e: &Edit) -> Result<(), String> {
        let (name, all) = curve::edited(curve::current(&den.store), self.chosen(), e).ok_or("there is no such animation")?;
        den.store.set_animations(&name, &all)
    }

    /// Something that takes long about the plugin; meanwhile the page says so.
    fn build(&self, s: &Shared, work: impl FnOnce() -> Result<(), String>, then: impl FnOnce(&mut Den) -> Result<(), String>) -> Result<(), String> {
        let Some(rt) = self.window.get() else { return Ok(()) };
        if std::mem::replace(&mut self.at().busy, true) {
            return Err("Vortex is being built already.".into());
        }
        s.lock().show(rt);
        let done = work();
        // Asks Hyprland, so before the settings are held.
        let now = plugins::find("vortex").ok();
        let mut at = self.at();
        (at.busy, at.vortex) = (false, now);
        drop(at);
        s.act(rt, |d| {
            d.store.learn_plugins();
            done.and_then(|()| then(d))
        })
        .map_err(|e| e.0)
    }

    fn plugin(&self, on: bool) -> Value {
        let at = self.at();
        let (says, build) = plugins::effects(at.vortex.as_ref(), on, at.busy);
        json!({ "on": on, "says": says, "build": build && on, "busy": at.busy })
    }
}

/// As people write it: 0.42, not what is nearest to that.
fn short(v: f32) -> f64 {
    (f64::from(v) * 1e3).round() / 1e3
}

fn all(of: &[f32]) -> Vec<f64> {
    of.iter().copied().map(short).collect()
}

fn told(c: Curve) -> Value {
    match c {
        Curve::Bezier(b) => json!({ "bezier": all(&b) }),
        Curve::Spring(s) => json!({ "spring": all(&s) }),
    }
}

fn how(style: &str) -> Value {
    let (kind, from) = match curve::popin(style) {
        Some(p) => ("popin", p),
        None => (style.split_whitespace().next().unwrap_or_default(), 1.0),
    };
    json!([kind, short(from)])
}

/// The film of a whole set, ready to be played.
fn sample(set: &Set) -> Value {
    let style = |leaf: &str| set.get(leaf).map_or("", |a| a.style.as_str());
    let (shown, space) = curve::reel(set, STEPS[1]);
    json!({ "opens": how(style("windowsIn")), "shuts": how(style("windowsOut")), "slide": style("workspaces"), "shown": all(&shown), "space": all(&space) })
}

fn styles() -> Value {
    json!({ "whole": short(FILM), "turn": short(CLOSES), "all": STYLES.iter().map(|(name, about, set)| json!({ "name": name, "about": about, "film": sample(set) })).collect::<Value>() })
}

/// What the films of the window effects need to know, as the plugin is set.
fn films(den: &Den) -> Value {
    let s = &den.store;
    let get = |key: &str| s.get(&format!("hypr:plugin:vortex:{key}"));
    let number = |key: &str, or: f64| get(key).as_f64().unwrap_or(or);
    let timing = Timing { open_ms: number("open_ms", 640.0) as f32, close_ms: number("close_ms", 420.0) as f32 };
    let (t, live) = (Tuner::read(s), tuner::levels());
    let level = if t.on { live.levels.get("Windows").copied().unwrap_or(100.0) } else { 100.0 };
    let mut reels: Vec<Vec<f64>> = vec![];
    // Many move alike: each way is told once.
    let kinds: Vec<usize> = (0..film::COUNT)
        .map(|i| {
            let reel = all(&film::reel(i, timing, STEPS[0]));
            reels.iter().position(|r| *r == reel).unwrap_or_else(|| {
                reels.push(reel);
                reels.len() - 1
            })
        })
        .collect();
    let names = s.setting("hypr:plugin:vortex:open_style").map(|s| &s.kind);
    let name = |i: i32| match names {
        Some(Kind::Choice { of }) => of.iter().find(|(v, _)| *v == i).map_or("", |(_, n)| n.as_str()),
        _ => "",
    };
    let accent = "hypr:plugin:vortex:accent";
    json!({
        "all": EFFECTS.iter().map(|(i, about)| json!({ "id": i, "name": name(*i), "about": about })).collect::<Value>(),
        "whole": timing.whole(), "shut": timing.closes(), "still": timing.still(), "phases": timing.phases(),
        "reels": reels, "kinds": kinds, "surprise": film::SURPRISE, "turns": (0..64).map(film::surprise).collect::<Vec<_>>(),
        "opens": number("open_style", 7.0), "closes": number("close_style", 7.0), "ms": [timing.open_ms, timing.close_ms],
        "twist": number("twist", 7.0), "glow": number("glow", 1.0), "accent": if s.is_set(accent) { s.get(accent) } else { Value::Null },
        "detail": !live.windows_plain && number("budget_us", 1500.0) > 0.0,
        "fps": t.fps(tuner::full(s, "hypr:plugin:vortex:fps", live.hz()), level),
        "zoom": [short(film::ZOOM), short(film::ZOOM_LARGE)], "room": short(film::ROOM),
    })
}

impl Page for Animations {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        rt.set("styles", styles());
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let s = &den.store;
        let (now, chosen) = (curve::current(s), self.chosen());
        let on = s.plugins().get("vortex") == Some(&true);
        if on {
            rt.set("films", films(den));
        }
        rt.set("vortex", self.plugin(on));
        let worn = STYLES.iter().position(|(.., set)| !s.animations().is_empty() && set == now);
        let list: Value = ANIMS.iter().map(|(leaf, name, _)| json!({ "leaf": leaf, "name": name, "says": now.get(*leaf).filter(|a| a.on).map_or("off".into(), |a| format!("{:.0} ms", a.time * 100.0)) })).collect();
        rt.set("animations", json!({ "worn": worn, "list": list, "chosen": chosen, "curves": CURVES.map(|(name, c)| json!([told(c), name])), "time": TIME, "stiffness": STIFFNESS, "damping": DAMPING, "low": short(LOW), "high": short(HIGH) }));
        let (_, name, hows) = ANIMS.iter().find(|a| a.0 == chosen).unwrap_or(&ANIMS[0]);
        let a = now.get(chosen);
        rt.set("animation", json!({
            "leaf": chosen, "name": name, "hows": hows, "on": a.is_some_and(|a| a.on), "time": a.map_or(0.0, |a| short(a.time)), "style": a.map_or("", |a| a.style.as_str()),
            "how": how(a.map_or("", |a| a.style.as_str())),
            "curve": a.map(|a| told(a.curve)),
            "way": all(&curve::way(&a.map_or(CURVES[2].1, |a| a.curve), STEPS[2])),
        }));
    }

    /// How often the effects draw goes with the load.
    fn follow(&self, _: &Den) -> Vec<PathBuf> {
        vec![tuner::file()]
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Animations::default());
    all.push(("Animations", page.clone()));
    let p = || page.clone();
    let app = {
        let p = p();
        s.on(app, "animations.choose", move |_, leaf: String| {
            p.at().chosen = Some(ANIMS.iter().find(|a| a.0 == leaf).ok_or("there is no such animation")?.0);
            Ok(())
        })
    };
    let app = {
        let p = p();
        s.on(app, "animations.edit", move |den, e: Edit| p.edit(den, &e))
    };
    let app = {
        let p = p();
        // One of the two handles, in what the curve itself counts in.
        s.on(app, "animations.handle", move |den, (i, x, y): (usize, f32, f32)| {
            let Some(Curve::Bezier(c)) = curve::current(&den.store).get(p.chosen()).map(|a| a.curve) else { return Ok(()) };
            p.edit(den, &Edit::Curve(Curve::Bezier(curve::handle(c, i, x, y))))
        })
    };
    let app = s.on(app, "animations.effect", |den, (style, opens, closes): (i32, bool, bool)| {
        let set: Vec<_> = [("open", opens), ("close", closes)].into_iter().filter(|(_, on)| *on).map(|(d, _)| (format!("hypr:plugin:vortex:{d}_style"), json!(style))).collect();
        den.store.set_several("Window effect", &set).map(|()| true)
    });
    let app = {
        let p = p();
        s.slow(app, "animations.look", move |s, _, _: Value| {
            let now = plugins::find("vortex").ok();
            p.at().vortex = now;
            if let Some(rt) = p.window.get() {
                s.lock().show(rt);
            }
            Ok(())
        })
    };
    let app = {
        let p = p();
        s.slow(app, "animations.switch", move |s, _, on: bool| p.build(s, || plugins::ready("vortex", on), |d| d.store.set_plugin("vortex", on)))
    };
    let app = {
        let p = p();
        s.slow(app, "animations.rebuild", move |s, _, _: Value| {
            p.build(s, || plugins::build("vortex").map(|()| plugins::renew("vortex")), |_| Ok(())).map(|()| true)
        })
    };
    // A real window, which comes and goes by itself.
    s.slow(app, "animations.preview", |s, _, _: Value| {
        s.lock().store.flush();
        den::call(&["preview"], true)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// What was compiled is what the plugin has now. If this fails the films
    /// show something else than windows do.
    #[test]
    fn the_films_are_drawn_with_the_plugins_shader() {
        assert_eq!(include_str!(concat!(env!("OUT_DIR"), "/effect.frag")), film::for_qt());
        // Every value of the block is a property of the item that draws it.
        let qml = include_str!("../../qml/Film.qml");
        let block = film::for_qt().split_once("float qt_Opacity;").unwrap().1.split_once("};").unwrap().0.to_owned();
        let names: Vec<&str> = block.lines().filter_map(|l| l.trim().split_once(';')?.0.split_once(' ').map(|w| w.1)).collect();
        assert_eq!(names.len(), 13, "{names:?}");
        for name in names {
            assert!(qml.contains(&format!(" {name}:")), "{name}");
        }
    }

    #[test]
    fn a_style_is_told_so_that_it_can_be_drawn() {
        assert_eq!((how("popin 87%"), how("slidefade 20%"), how("")), (json!(["popin", 0.87]), json!(["slidefade", 1.0]), json!(["", 1.0])));
        let all = styles();
        assert_eq!((all["all"].as_array().map(Vec::len), all["all"][0]["film"]["shown"].as_array().map(Vec::len)), (Some(9), Some(161)));
    }
}
