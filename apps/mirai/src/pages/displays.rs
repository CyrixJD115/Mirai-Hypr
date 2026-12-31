//! Displays: a plan of the screens, what each can do, and a try that goes back
//! by itself. Nothing is a setting before somebody has seen it.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::settings::Store;
use den_core::system::{Plugged, Screen, plugged, settle};
use den_core::{packs, screens, theme};
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

#[derive(Default)]
struct Plan {
    there: Vec<Plugged>,
    /// As they shall be, in the same order.
    all: Vec<Screen>,
    picked: String,
    known: bool,
    /// What was said about the try: kept, or back.
    answer: &'static str,
    /// What hangs on each, for the plan to look like the desk.
    walls: HashMap<String, String>,
}

#[derive(Default)]
struct Displays {
    window: OnceLock<Handle>,
    plan: Mutex<Plan>,
}

impl Plan {
    fn at(&self, name: &str) -> Result<usize, String> {
        self.all.iter().position(|s| s.name == name).ok_or_else(|| format!("{name} is not plugged in any more"))
    }

    fn changed(&self) -> bool {
        self.there.iter().map(|p| &p.now).ne(self.all.iter())
    }

    fn read(&mut self) {
        self.there = plugged();
        self.all = self.there.iter().map(|p| p.now.clone()).collect();
        self.known = true;
        if self.at(&self.picked).is_err() {
            self.picked = self.all.first().map(|s| s.name.clone()).unwrap_or_default();
        }
    }

    /// What the page draws.
    fn say(&self) -> Value {
        let tried = screens::tried();
        // While a try runs these are the ones that are seen.
        let all = tried.as_ref().map_or(&self.all, |t| &t.0);
        let one = |s: &Screen| {
            let (w, h) = s.size();
            let title = self.there.iter().find(|p| p.now.name == s.name).map_or("", |p| &p.title);
            let words = if s.mirror.is_empty() { format!("{} × {}", s.width, s.height) } else { format!("same as {}", s.mirror) };
            json!({ "name": s.name, "title": title, "x": s.x, "y": s.y, "w": w, "h": h, "on": s.on, "mirror": s.mirror, "words": words, "rate": format!("{:.0} Hz", s.rate), "wall": self.walls.get(&s.name).or(self.walls.get("")) })
        };
        let picked = all.iter().position(|s| s.name == self.picked).unwrap_or(0);
        let modes = self.there.iter().find(|p| p.now.name == self.picked).map(|p| p.modes.as_slice()).unwrap_or_default();
        let rows: Vec<Value> = screens::choices(all, picked, modes).into_iter().map(|(s, v)| {
            let mut row = serde_json::to_value(&s).unwrap_or_default();
            row["key"] = s.id.trim_start_matches("screen:").into();
            json!({ "s": row, "v": v })
        }).collect();
        let until = tried.as_ref().map(|(_, left)| SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| (d + *left).as_millis() as u64));
        json!({ "known": self.known, "all": all.iter().map(one).collect::<Vec<_>>(), "picked": self.picked, "rows": rows, "changed": self.changed(), "until": until, "time": screens::TIME.as_millis() as u64 })
    }
}

/// The picture on every screen; the one without a name is on all others.
fn walls(s: &Store) -> HashMap<String, String> {
    let look = s.look();
    let own = if look.wallpaper.is_empty() { packs::resolve(&theme::folders(), &look.theme).map(|p| p.wallpaper).unwrap_or_default() } else { look.wallpaper };
    let still = |p: &String| [".png", ".jpg", ".jpeg", ".webp"].iter().any(|e| p.to_lowercase().ends_with(e));
    look.screens.into_iter().chain([(String::new(), own)]).filter(|(_, p)| still(p)).collect()
}

impl Displays {
    fn lock(&self) -> MutexGuard<'_, Plan> {
        self.plan.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn show(&self, plan: &Plan) {
        if let Some(rt) = self.window.get() {
            rt.set("displays", plan.say());
        }
    }

    /// Something done to the plan. Only the plan changes.
    fn plan(&self, act: impl FnOnce(&mut Plan) -> Result<(), String>) -> rt::Result<()> {
        let mut plan = self.lock();
        if screens::tried().is_some() {
            return Err("say first whether you can see the new screens".into());
        }
        let done = act(&mut plan);
        self.show(&plan);
        Ok(done?)
    }

    fn look(&self) {
        let mut now = Plan::default();
        now.read();
        let mut plan = self.lock();
        (plan.there, plan.all, plan.known) = (now.there, now.all, true);
        if plan.at(&plan.picked).is_err() {
            plan.picked = now.picked;
        }
        self.show(&plan);
    }

    /// Until the try is over, whoever ends it.
    fn wait(&self, task: &Task) -> Option<&'static str> {
        let mut over = Duration::ZERO;
        loop {
            let Some((_, left)) = screens::tried() else { break };
            // Another program puts them back. Should it be gone, there still is this one.
            if left.is_zero() && over > Duration::from_secs(1) {
                let _ = screens::go_back();
            }
            let pause = Duration::from_millis(200);
            over = if left.is_zero() { over + pause } else { Duration::ZERO };
            if task.wait_cancelled(pause) {
                return None;
            }
        }
        let answer = {
            let mut plan = self.lock();
            if plan.answer != "kept" {
                plan.all = plan.there.iter().map(|p| p.now.clone()).collect();
            }
            self.show(&plan);
            std::mem::take(&mut plan.answer)
        };
        // Hyprland needs a moment to change them.
        if task.wait_cancelled(Duration::from_millis(600)) {
            return None;
        }
        self.look();
        Some(if answer.is_empty() { "late" } else { answer })
    }
}

/// Where all of them would stand if this one was let go there, seen from one
/// that does not move: the plan stands still while something is dragged.
fn landing(all: &[Screen], i: usize, x: i64, y: i64) -> Vec<Value> {
    let mut new = all.to_vec();
    (new[i].x, new[i].y) = (x, y);
    settle(&mut new, i);
    let fixed = all.iter().enumerate().position(|(j, s)| j != i && s.on && s.mirror.is_empty());
    let (dx, dy) = fixed.map_or((0, 0), |f| (all[f].x - new[f].x, all[f].y - new[f].y));
    new.iter().map(|s| json!({ "x": s.x + dx, "y": s.y + dy })).collect()
}

impl Page for Displays {
    fn open(&self, den: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        let mut plan = self.lock();
        plan.walls = walls(&den.store);
        self.show(&plan);
    }

    fn show(&self, den: &Den, _: &Handle) {
        let mut plan = self.lock();
        plan.walls = walls(&den.store);
        self.show(&plan);
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Displays::default());
    all.push(("Displays", page.clone()));
    let on = || page.clone();
    let (look, pick, set, put, side, back) = (on(), on(), on(), on(), on(), on());
    let (land, attempt, wait, keep) = (on(), on(), on(), on());
    let app = app
        .on("displays.pick", move |_, name: String| look_at(&pick, &name))
        .on("displays.set", move |_, (key, v): (String, Value)| set.plan(|p| {
            let i = p.at(&p.picked)?;
            let modes = p.there[i].modes.clone();
            screens::change(&mut p.all, i, &modes, &key, &v)
        }))
        .on("displays.move", move |_, (name, x, y): (String, i64, i64)| put.plan(|p| {
            let i = p.at(&name)?;
            (p.all[i].x, p.all[i].y) = (x, y);
            settle(&mut p.all, i);
            Ok(())
        }))
        .on("displays.aside", move |_, (name, dx, dy): (String, i64, i64)| side.plan(|p| {
            let i = p.at(&name)?;
            screens::aside(&mut p.all, i, dx, dy);
            Ok(())
        }))
        .on("displays.land", move |_, (name, x, y): (String, i64, i64)| {
            let plan = land.lock();
            Ok(landing(&plan.all, plan.at(&name)?, x, y))
        });
    let app = s.slow(app, "displays.look", move |_, _, _: Value| {
        look.look();
        Ok(())
    });
    let app = s.slow(app, "displays.try", move |_, _, _: Value| {
        let mut plan = attempt.lock();
        let old: Vec<Screen> = plan.there.iter().map(|p| p.now.clone()).collect();
        let done = screens::attempt(&old, &plan.all);
        if done.is_err() {
            plan.read();
        }
        attempt.show(&plan);
        done
    });
    let app = s.slow(app, "displays.wait", move |_, task, _: Value| Ok(wait.wait(task)));
    let app = s.slow(app, "displays.back", move |_, _, _: Value| {
        back.lock().answer = "back";
        screens::go_back().map(|_| ())
    });
    s.on(app, "displays.keep", move |den, _: Value| {
        screens::keep(&mut den.store)?;
        let mut plan = keep.lock();
        plan.answer = "kept";
        let new = plan.all.clone();
        plan.there.iter_mut().zip(new).for_each(|(p, s)| p.now = s);
        Ok(())
    })
}

fn look_at(page: &Displays, name: &str) -> rt::Result<()> {
    let mut plan = page.lock();
    if plan.at(name).is_ok() {
        name.clone_into(&mut plan.picked);
    }
    page.show(&plan);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_plan_stands_still_while_one_is_dragged() {
        let s = |name: &str, x| Screen { name: name.into(), x, ..Screen::default() };
        let all = [s("A", 0), s("B", 1920), s("C", 3840)];
        // The first one to the end: the others stay where they are drawn.
        assert_eq!(landing(&all, 0, 5900, 30), [json!({ "x": 5760, "y": 0 }), json!({ "x": 1920, "y": 0 }), json!({ "x": 3840, "y": 0 })]);
        // The middle one goes up, and the last one moves up to the first.
        assert_eq!(landing(&all, 1, 10, -1000), [json!({ "x": 0, "y": 0 }), json!({ "x": 0, "y": -1080 }), json!({ "x": 1920, "y": 0 })]);
        assert_eq!(landing(&all[..1], 0, 500, 500), [json!({ "x": 0, "y": 0 })]);
    }
}
