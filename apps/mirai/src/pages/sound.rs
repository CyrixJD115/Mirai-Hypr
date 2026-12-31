//! Sound: what plays, what listens, and which programs are to be heard.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::system::{self, Sound, Where, until};
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

const EVERY: Duration = Duration::from_millis(1500);
const LISTS: [(&str, Where); 3] = [("soundOut", Where::Out), ("soundIn", Where::In), ("soundApps", Where::App)];

#[derive(Default)]
struct Seen {
    all: Vec<Sound>,
    known: bool,
    problem: String,
    /// How often something was turned here. What was read before that is old,
    /// and would pull the slider back.
    turned: u64,
}

#[derive(Default)]
struct Sounds {
    window: OnceLock<Handle>,
    seen: Mutex<Seen>,
}

fn key(s: &Sound) -> String {
    format!("{:?} {}", s.kind, s.id)
}

fn row(s: &Sound) -> Value {
    json!({ "key": key(s), "title": s.title, "about": s.about, "volume": s.volume, "mute": s.mute, "main": s.main })
}

impl Sounds {
    fn lock(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn show(&self, seen: &Seen) {
        let Some(rt) = self.window.get() else { return };
        for (list, kind) in LISTS {
            rt.list(list, "key", seen.all.iter().filter(|s| s.kind == kind).map(row).collect::<Vec<_>>());
        }
        rt.set("sound", json!({ "known": seen.known, "problem": seen.problem, "plays": seen.all.iter().any(|s| s.plays && !s.mute) }));
    }

    fn take(&self, seen: &mut Seen, read: Result<Vec<Sound>, String>) {
        (seen.all, seen.problem) = match read {
            Ok(all) => (all, String::new()),
            Err(e) => (vec![], e),
        };
        seen.known = true;
        self.show(seen);
    }

    fn watch(&self, task: &Task) {
        let mut pause = EVERY;
        loop {
            let before = self.lock().turned;
            let read = until(&|| task.is_cancelled(), system::sounds);
            if task.is_cancelled() {
                return;
            }
            let mut seen = self.lock();
            pause = if seen.turned == before { self.take(&mut seen, read); EVERY } else { pause.min(Duration::from_millis(300)) };
            drop(seen);
            if task.wait_cancelled(pause) {
                return;
            }
        }
    }

    /// How loud the one in use is, for the meter. Asked for only while something plays.
    fn listen(&self, task: &Task) -> Result<(), String> {
        while !task.is_cancelled() {
            let main = |s: &Self| s.lock().all.iter().find(|s| s.main && s.kind == Where::Out).map(|s| s.id.clone());
            let Some(output) = main(self) else { return Ok(()) };
            let mut last = -1.0;
            let mut n = 0u32;
            system::listen(&output, &mut |level| {
                if (level - last).abs() > 0.01 {
                    last = level;
                    task.progress(level);
                }
                n += 1;
                // Another one may be in use by now.
                !task.is_cancelled() && (n % 25 != 0 || main(self).as_ref() == Some(&output))
            })?;
            // Should it end by itself, it is not started again and again.
            if task.wait_cancelled(Duration::from_millis(500)) {
                break;
            }
        }
        Ok(())
    }

    /// Turns one of them, and shows it before the next reading does.
    fn turn(&self, which: &str, act: impl FnOnce(&mut Sound) -> Result<(), String>) -> Result<(), String> {
        let mut one = {
            let mut seen = self.lock();
            seen.turned += 1;
            seen.all.iter().find(|s| key(s) == which).cloned().ok_or("it is not there any more")?
        };
        act(&mut one)?;
        let mut seen = self.lock();
        seen.turned += 1;
        if let Some(s) = seen.all.iter_mut().find(|s| key(s) == which) {
            s.clone_from(&one);
        }
        self.show(&seen);
        Ok(())
    }
}

impl Page for Sounds {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.show(&self.lock());
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Sounds::default());
    all.push(("Sound", page.clone()));
    let (watch, listen, volume, mute, main) = (page.clone(), page.clone(), page.clone(), page.clone(), page);
    let app = s.slow(app, "sound.watch", move |_, task, _: Value| {
        watch.watch(task);
        Ok(())
    });
    let app = s.slow(app, "sound.listen", move |_, task, _: Value| listen.listen(task));
    let app = s.slow(app, "sound.volume", move |_, _, (which, v): (String, f64)| volume.turn(&which, |s| {
        s.volume = v.clamp(0.0, 150.0);
        system::set_volume(s, s.volume)
    }));
    let app = s.slow(app, "sound.mute", move |_, _, which: String| mute.turn(&which, |s| {
        s.mute = !s.mute;
        system::set_mute(s, s.mute)
    }));
    s.slow(app, "sound.main", move |_, _, which: String| {
        main.turn(&which, |s| system::set_main(s))?;
        let read = system::sounds();
        let mut seen = main.lock();
        main.take(&mut seen, read);
        Ok(())
    })
}
