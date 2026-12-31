//! Power: how hard the computer works, how bright its screen is, and how long
//! the battery lasts.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::system::{self, Battery, Power, until};
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

const EVERY: Duration = Duration::from_secs(4);

#[derive(Default)]
struct Seen {
    now: Option<Power>,
    /// How often something was turned here: what was read before that is old.
    turned: u64,
}

#[derive(Default)]
struct Strength {
    window: OnceLock<Handle>,
    seen: Mutex<Seen>,
}

/// In the words the page says it in: a number, and what it means.
fn battery(b: &Battery) -> Value {
    let charging = b.state == "Charging";
    let state = match b.state.as_str() { "Discharging" => "in use", "Charging" => "charging", "Full" => "full", _ => "plugged in" };
    let mut facts = vec![];
    if let Some(h) = b.hours.filter(|h| *h < 48.0) {
        facts.push((format!("{}:{:02}", h as u32, (h.fract() * 60.0) as u32), if charging { "until full" } else { "left" }));
    }
    if b.watts > 0.1 {
        facts.push((format!("{:.1} W", b.watts), if charging { "go in right now" } else { "right now" }));
    }
    if let Some(h) = b.health {
        facts.push((format!("{h:.0}%"), "of what it held when new"));
    }
    if b.cycles > 0 {
        facts.push((b.cycles.to_string(), "times charged"));
    }
    json!({ "charge": b.charge, "state": state, "low": b.charge < 20.0 && b.state == "Discharging", "facts": facts })
}

fn say(p: Option<&Power>) -> Value {
    let Some(p) = p else { return json!({ "known": false, "profile": "", "profiles": [], "light": null, "battery": null }) };
    let name = |n: &str| match n { "power-saver" => "Save", "balanced" => "Balanced", _ => "Fast" };
    json!({ "known": true, "profile": p.profile, "profiles": p.profiles.iter().map(|n| json!([n, name(n)])).collect::<Vec<_>>(), "light": p.light, "battery": p.battery.as_ref().map(battery) })
}

impl Strength {
    fn lock(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn show(&self, seen: &Seen) {
        if let Some(rt) = self.window.get() {
            rt.set("power", say(seen.now.as_ref()));
        }
    }

    fn watch(&self, task: &Task) {
        loop {
            let before = self.lock().turned;
            let read = until(&|| task.is_cancelled(), system::power);
            if task.is_cancelled() {
                return;
            }
            let mut seen = self.lock();
            let pause = if seen.turned == before {
                seen.now = Some(read);
                self.show(&seen);
                EVERY
            } else {
                Duration::from_millis(400)
            };
            drop(seen);
            if task.wait_cancelled(pause) {
                return;
            }
        }
    }

    /// It shows at once, and is as it was if that did not work.
    fn turn(&self, new: impl FnOnce(&mut Power), act: impl FnOnce() -> Result<(), String>) -> Result<(), String> {
        let before = {
            let mut seen = self.lock();
            seen.turned += 1;
            let before = seen.now.clone();
            if let Some(p) = &mut seen.now {
                new(p);
            }
            self.show(&seen);
            before
        };
        let done = act();
        let mut seen = self.lock();
        seen.turned += 1;
        if done.is_err() {
            seen.now = before;
            self.show(&seen);
        }
        done
    }
}

impl Page for Strength {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.show(&self.lock());
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Strength::default());
    all.push(("Power", page.clone()));
    let (watch, profile, light) = (page.clone(), page.clone(), page);
    let app = s.slow(app, "power.watch", move |_, task, _: Value| {
        watch.watch(task);
        Ok(())
    });
    let app = s.slow(app, "power.profile", move |_, _, name: String| profile.turn(|p| p.profile.clone_from(&name), || system::set_profile(&name)));
    s.slow(app, "power.light", move |_, _, v: f64| light.turn(|p| p.light = Some(v), || system::set_light(v)))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn says_only_what_is_known() {
        let b = Battery { charge: 15.0, state: "Discharging".into(), health: None, cycles: 0, watts: 0.0, hours: Some(1.5) };
        assert_eq!(battery(&b), json!({ "charge": 15.0, "state": "in use", "low": true, "facts": [["1:30", "left"]] }));
        let b = Battery { charge: 80.0, state: "Not charging".into(), health: Some(85.4), cycles: 69, watts: 9.0, hours: Some(99.0) };
        assert_eq!(battery(&b), json!({ "charge": 80.0, "state": "plugged in", "low": false, "facts": [["9.0 W", "right now"], ["85%", "of what it held when new"], ["69", "times charged"]] }));
        assert_eq!(say(None)["known"], json!(false));
    }
}
