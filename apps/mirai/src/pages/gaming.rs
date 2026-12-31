//! Gaming: how the computer stands while one plays, and what a game starts with.
//! It reads what turns the fans and never writes to it.

use super::{Page, Pages};
use crate::Shared;
use crate::den::{self, Den};
use den_core::gaming::{self, Status, facts, reference, thermal};
use den_core::live::{Eye, Gpu};
use den_core::machine::Watcher;
use den_core::tuner::{self, Edit, MOST_POINTS};
use rt::{App, Handle};
use serde_json::{Value, json};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

const CURVE: &str = "desktop:gameCurve";

#[derive(Default)]
struct At {
    now: Option<Status>,
    minute: facts::Minute,
    /// Which reading this is, so that the window knows a new one, and how many it is ahead.
    n: u64,
    steps: usize,
    load: f64,
    gpu: Gpu,
    chosen: usize,
    packages: Option<(String, Vec<String>)>,
}

#[derive(Default)]
struct Gaming {
    at: Mutex<At>,
    window: OnceLock<Handle>,
}

/// Name, how full, a few words, and whether it is too much.
fn rings(at: &At, now: &Status) -> Value {
    let heat = now.cpu_c.unwrap_or(0.0);
    let small = |heat: f64, or: &str| if heat > 0.0 { format!("{heat:.0} \u{b0}C") } else { or.to_owned() };
    let mut all = vec![json!(["Processor", at.load.clamp(0.0, 1.0), small(heat, "%"), heat > 92.0])];
    if !at.gpu.name.is_empty() {
        // A built-in one tells only how fast it runs.
        all.push(json!(["Graphics", at.gpu.load.clamp(0.0, 1.0), small(at.gpu.heat, "clock"), at.gpu.heat > 88.0]));
    }
    all.into()
}

impl Gaming {
    fn at(&self) -> MutexGuard<'_, At> {
        self.at.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn reading(&self, den: &Den) -> Value {
        let (at, s) = (self.at(), &den.store);
        let Some(now) = &at.now else { return Value::Null };
        let c = &now.cooling;
        let mut traces = vec![];
        if let Some(t) = now.cpu_c {
            traces.push(json!({ "name": "CPU", "says": format!("{t:.0} \u{b0}C"), "past": at.minute.heat() }));
        }
        if let Some(rpm) = c.fans.iter().map(|f| f.rpm).max() {
            traces.push(json!({ "name": "Fastest fan", "says": format!("{rpm} RPM"), "past": at.minute.fans() }));
        }
        json!({
            "n": at.n, "steps": at.steps, "every": facts::SAMPLE.as_millis() as u64, "room": facts::KEPT + 2,
            "rings": rings(&at, now), "readings": facts::readings(s, now), "screens": facts::screens(s, &now.monitors), "warnings": facts::warnings(s, now),
            "traces": traces, "fans": facts::fans(now), "channels": facts::channels(now), "editor": c.editor, "curves": c.editor || c.pwm_channels > 0,
            "heat": now.cpu_c, "limit": facts::limit(s, Some(now)),
            "tools": facts::tools(now), "missing": now.tools.check(s, reference(s, &now.monitors)).err(),
        })
    }
}

impl Page for Gaming {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let s = &den.store;
        rt.set("game", self.reading(den));
        let (points, at) = (thermal::curve(s), self.at());
        rt.set("gaming", json!({
            "screen": s.get("desktop:gameMonitor").as_str().unwrap_or_default().trim(), "thermal": s.get("desktop:gameThermal") == true, "scope": s.get("desktop:gameScope") == true,
            "way": tuner::line(&points, false), "chosen": at.chosen.min(points.len() - 1), "points": points, "most": MOST_POINTS, "curveSet": s.is_set(CURVE),
            "line": facts::steam_line(&den::program()), "packages": at.packages,
        }));
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Gaming::default());
    all.push(("Gaming", page.clone()));
    let p = page.clone();
    let app = s.slow(app, "gaming.watch", move |s, task, _: Value| {
        let Some(rt) = p.window.get() else { return Ok(()) };
        let (mut eye, mut watcher) = (Eye::open(), Watcher::default());
        // Load is what happened between two looks.
        watcher.cpu();
        while !task.is_cancelled() {
            let (now, load, gpu) = (gaming::status(), watcher.cpu(), eye.gpu());
            {
                let mut at = p.at();
                at.steps = at.minute.push(&now);
                (at.now, at.load, at.gpu) = (Some(now), load, gpu);
                at.n += 1;
            }
            let now = p.reading(&s.lock());
            rt.set("game", now);
            task.wait_cancelled(facts::SAMPLE);
        }
        Ok(())
    });
    let p = page.clone();
    let app = s.on(app, "gaming.edit", move |den, e: Edit| {
        let (old, chosen) = (thermal::curve(&den.store), p.at().chosen);
        let (new, chosen) = tuner::edited(old.clone(), chosen, e);
        p.at().chosen = chosen;
        if new == old { Ok(()) } else { den.store.set(CURVE, tuner::to_json(&new)) }
    });
    let app = s.slow(app, "gaming.cooler", |_, _, _: Value| gaming::cooling::open_editor());
    let app = s.slow(app, "gaming.bar", |_, _, _: Value| den_core::hypr::request("dispatch hl.dsp.global('quickshell:overlayToggle')").map(|_| ()));
    let p = page;
    s.slow(app, "gaming.packages", move |s, _, _: Value| {
        let found = gaming::packages::check()?;
        p.at().packages = Some(facts::packages(&found));
        if let Some(rt) = p.window.get() {
            s.lock().show(rt);
        }
        Ok(())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_ring_for_what_can_be_read() {
        let now = Status { monitors: vec![], power: Default::default(), cooling: Default::default(), cpu_c: Some(95.0), tools: Default::default() };
        let mut at = At { load: 0.4, ..At::default() };
        assert_eq!(rings(&at, &now), json!([["Processor", 0.4, "95 \u{b0}C", true]]));
        at.gpu = Gpu { name: "Intel".into(), load: 1.4, ..Gpu::default() };
        let v = rings(&at, &Status { cpu_c: None, ..now });
        assert_eq!(v, json!([["Processor", 0.4, "%", false], ["Graphics", 1.0, "clock", false]]));
    }
}
