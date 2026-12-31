//! Performance: how busy the processor is, and the curves that make of it how
//! often each part of the desktop draws.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::tuner::{self, Edit, Follow, Levels, MOST_POINTS, Now, PARTS, PRESETS, Tuner, curve_id, points};
use rt::{App, Handle};
use serde_json::{Value, json};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

struct At {
    /// Whose curve: nothing is the one for everything.
    part: Option<usize>,
    chosen: usize,
    /// Nothing while `den watch` is not at work.
    now: Option<Now>,
    live: Levels,
}

struct Performance {
    at: Mutex<At>,
    window: OnceLock<Handle>,
}

impl Performance {
    fn at(&self) -> MutexGuard<'_, At> {
        self.at.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn look(&self) {
        let (now, live) = (tuner::now(), tuner::levels());
        let mut at = self.at();
        (at.now, at.live) = (now, live);
    }

    fn part(&self, den: &Den, part: Option<usize>) {
        let most = points(&den.store, part).len() - 1;
        let mut at = self.at();
        (at.part, at.chosen) = (part, at.chosen.min(most));
    }

    fn write(&self, den: &mut Den, new: &[tuner::Point], chosen: usize) -> Result<(), String> {
        let part = {
            let mut at = self.at();
            at.chosen = chosen.min(new.len() - 1);
            at.part
        };
        den.store.set(&curve_id(part), tuner::to_json(new))
    }

    fn edit(&self, den: &mut Den, e: Edit) -> Result<(), String> {
        let (part, chosen) = {
            let at = self.at();
            (at.part, at.chosen)
        };
        let old = points(&den.store, part);
        let (new, chosen) = tuner::edited(old.clone(), chosen, e);
        if new == old {
            self.at().chosen = chosen;
            return Ok(());
        }
        self.write(den, &new, chosen)
    }

    /// The numbers that go on: the reading, and what it makes each part draw.
    fn reading(&self, den: &Den) -> Value {
        let (at, t) = (self.at(), Tuner::read(&den.store));
        let input = at.now.map_or(0.0, |n| n.held);
        let level = |i: usize| if at.now.is_some() { t.level(i, input) } else { 100.0 };
        let mut tabs = vec![json!([if t.on { format!("{:.0} %", t.scale(&t.shared, input)) } else { "off".into() }, false])];
        tabs.extend(PARTS.iter().enumerate().map(|(i, (.., rate))| {
            let fps = t.fps(tuner::full(&den.store, rate, at.live.hz()), level(i));
            json!([if fps <= 0.0 { "still".into() } else { format!("{fps:.0} fps") }, level(i) < 100.0])
        }));
        json!({
            "now": at.now.filter(|_| t.on).map(|n| [n.load, n.held]), "unit": if t.watch == "heat" { "\u{b0}C" } else { "%" },
            "says": tuner::says(&t, at.now, at.live.hz()), "tabs": tabs,
        })
    }

    fn curve(&self, den: &Den) -> Value {
        let (at, t) = (self.at(), Tuner::read(&den.store));
        let mode = at.part.map(|i| match &t.parts[i] {
            Follow::Shared => "shared",
            Follow::Own(_) => "own",
            Follow::Never => "never",
        });
        let curve = match mode {
            Some("never") => vec![(0.0, 100.0)],
            Some("own") => points(&den.store, at.part),
            _ => t.shared.clone(),
        };
        let heat = t.watch == "heat";
        json!({
            "on": t.on, "part": at.part.map_or(0, |i| i + 1), "tabs": std::iter::once("Everything").chain(PARTS.iter().map(|p| p.1)).collect::<Vec<_>>(),
            "mode": mode, "locked": mode.is_some_and(|m| m != "own"),
            "way": tuner::line(&curve, t.steps), "chosen": at.chosen.min(curve.len() - 1), "most": MOST_POINTS,
            "preset": PRESETS.iter().position(|(_, c)| *c == curve), "presets": PRESETS.iter().map(|p| p.0).collect::<Vec<_>>(),
            "points": curve, "heat": heat, "vortex": den.store.plugins().get("vortex") == Some(&true),
        })
    }
}

impl Page for Performance {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.look();
    }

    fn show(&self, den: &Den, rt: &Handle) {
        rt.set("performance", self.curve(den));
        rt.set("load", self.reading(den));
    }
}

/// The part that a setting of the tuner is about: `desktop:tunerCurveBars` and
/// `desktop:tunerBars` are the sound bars'.
fn part_of(id: &str) -> Option<usize> {
    PARTS.iter().position(|(key, ..)| id.strip_prefix("desktop:tuner").is_some_and(|k| k == *key || k.strip_prefix("Curve") == Some(key)))
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Performance { at: Mutex::new(At { part: None, chosen: 2, now: None, live: Levels::default() }), window: OnceLock::new() });
    all.push(("Performance", page.clone()));
    let p = page.clone();
    // As on the page: 0 is the curve for everything.
    let app = s.on(app, "performance.part", move |den, i: usize| {
        p.part(den, i.checked_sub(1).filter(|i| *i < PARTS.len()));
        Ok(())
    });
    let p = page.clone();
    let app = s.on(app, "performance.find", move |den, id: String| {
        p.part(den, part_of(&id));
        Ok(())
    });
    let p = page.clone();
    let app = s.on(app, "performance.mode", move |den, how: String| {
        let part = p.at().part;
        part.map_or(Ok(()), |i| tuner::follow(&mut den.store, i, &how))
    });
    let p = page.clone();
    let app = s.on(app, "performance.edit", move |den, e: Edit| p.edit(den, e));
    let p = page.clone();
    let app = s.on(app, "performance.preset", move |den, i: usize| {
        let (chosen, new) = (p.at().chosen, PRESETS.get(i).ok_or("there is no such curve")?.1);
        p.write(den, new, chosen)
    });
    let p = page.clone();
    let app = s.on(app, "performance.copy", move |den, _: Value| {
        let (chosen, shared) = (p.at().chosen, points(&den.store, None));
        p.write(den, &shared, chosen)
    });
    let p = page;
    s.slow(app, "performance.watch", move |s, task, _: Value| {
        let Some(rt) = p.window.get() else { return Ok(()) };
        while !task.is_cancelled() {
            p.look();
            let now = p.reading(&s.lock());
            rt.set("load", now);
            task.wait_cancelled(Duration::from_secs(1));
        }
        Ok(())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_setting_leads_to_its_curve() {
        let at = |key: &str| PARTS.iter().position(|p| p.0 == key);
        assert_eq!((part_of("desktop:tunerCurve"), part_of("desktop:tunerCurveBars"), part_of("desktop:tunerWindows")), (None, at("Bars"), at("Windows")));
        for s in den_core::settings::catalog().iter().filter(|s| s.section == "Curves" && s.id != "desktop:tunerCurve") {
            assert!(part_of(&s.id).is_some(), "{}", s.id);
        }
    }
}
