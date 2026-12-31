//! Lights: what in this computer can glow, and a way to make it.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::extras;
use den_core::system::until;
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

#[derive(Default)]
struct Seen {
    here: bool,
    /// Their names, once somebody has looked: that wakes all of the hardware.
    found: Option<Vec<String>>,
    /// `look` or `glow`.
    busy: &'static str,
    stop: Arc<AtomicBool>,
}

#[derive(Default)]
struct Lights {
    window: OnceLock<Handle>,
    seen: Mutex<Seen>,
}

impl Lights {
    fn lock(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn change(&self, act: impl FnOnce(&mut Seen)) {
        let mut seen = self.lock();
        act(&mut seen);
        if let Some(rt) = self.window.get() {
            rt.set("lights", json!({ "here": seen.here, "known": seen.found.is_some(), "found": seen.found.as_deref().unwrap_or_default(), "busy": seen.busy }));
        }
    }

    /// Nothing when it was stopped, or when something else is done just now.
    fn work<R>(&self, task: &Task, busy: &'static str, act: impl FnOnce() -> Result<R, String>) -> Result<Option<R>, String> {
        let stop = Arc::new(AtomicBool::new(false));
        {
            let mut seen = self.lock();
            if !seen.busy.is_empty() {
                return Ok(None);
            }
            seen.busy = busy;
            seen.stop.clone_from(&stop);
        }
        self.change(|_| {});
        let over = || stop.load(Ordering::Relaxed) || task.is_cancelled();
        let done = until(&over, act);
        self.change(|s| s.busy = "");
        if over() { Ok(None) } else { done.map(Some) }
    }
}

impl Page for Lights {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.change(|s| s.here = extras::has("openrgb"));
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Lights::default());
    all.push(("Lights", page.clone()));
    let (look, glow, stop) = (page.clone(), page.clone(), page);
    let app = s.slow(app, "lights.look", move |_, task, _: Value| {
        if let Some(found) = look.work(task, "look", extras::lights)? {
            look.change(|s| s.found = Some(found));
        }
        Ok(())
    });
    let app = s.slow(app, "lights.glow", move |_, task, _: Value| glow.work(task, "glow", || extras::light(&den_core::theme::palette().accent)).map(|_| ()));
    s.slow(app, "lights.stop", move |_, _, _: Value| {
        stop.lock().stop.store(true, Ordering::Relaxed);
        Ok(())
    })
}
