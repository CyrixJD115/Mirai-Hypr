//! Updates: what is new, by where it comes from. They come in a terminal, where
//! it is seen what happens.

use super::{Page, Pages};
use crate::den::Den;
use crate::{Shared, light};
use den_core::system::{self, SOURCES, Update, until, updates_of, wants_restart};
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

/// What was asked this long ago still counts when the page is opened again.
const FRESH: Duration = Duration::from_secs(600);

#[derive(Default)]
struct Seen {
    /// In the order of `SOURCES`; nothing while it is asked.
    all: [Option<Result<Vec<Update>, String>>; SOURCES.len()],
    asking: bool,
    asked: Option<Instant>,
    /// When, for people.
    at: u64,
    /// The terminal is open.
    working: bool,
}

#[derive(Default)]
struct Updates {
    window: OnceLock<Handle>,
    seen: Mutex<Seen>,
}

fn say(seen: &Seen) -> Value {
    let found = || seen.all.iter().flatten().flatten().flatten();
    let sources: Vec<Value> = SOURCES.iter().zip(&seen.all).map(|((name, program, package), found)| {
        let (state, words) = match found {
            None => ("asking", String::new()),
            // Whoever has no yay and no Flatpak needs none.
            Some(Err(e)) if e.contains("not installed") && *name != "Arch" => ("none", String::new()),
            Some(Err(e)) if e.contains("not installed") => ("failed", format!("{program} is not installed. In a terminal: sudo pacman -Syu {package}")),
            Some(Err(e)) => ("failed", format!("{name} does not answer: {}", e.trim_start_matches("==> ").trim_start_matches("ERROR: "))),
            Some(Ok(_)) => ("done", String::new()),
        };
        let rows: Vec<Value> = found.iter().flatten().flatten().map(|u| json!({ "name": u.name, "from": u.from, "to": u.to, "restart": wants_restart(std::slice::from_ref(u)) })).collect();
        json!({ "name": name, "state": state, "words": words, "rows": rows })
    }).collect();
    json!({ "sources": sources, "total": found().count(), "restart": found().any(|u| wants_restart(std::slice::from_ref(u))), "asking": seen.asking, "known": seen.asked.is_some(), "at": seen.at, "working": seen.working })
}

impl Updates {
    fn lock(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn change(&self, act: impl FnOnce(&mut Seen)) {
        let mut seen = self.lock();
        act(&mut seen);
        if let Some(rt) = self.window.get() {
            rt.set("updates", say(&seen));
        }
    }

    /// All of them at once; each shows as soon as it has answered.
    fn look(&self, task: &Task) {
        self.change(|s| (s.all, s.asking) = (Default::default(), true));
        std::thread::scope(|scope| {
            for (i, source) in SOURCES.iter().enumerate() {
                scope.spawn(move || {
                    let found = until(&|| task.is_cancelled(), || updates_of(source.0));
                    if !task.is_cancelled() {
                        self.change(|s| s.all[i] = Some(found));
                    }
                });
            }
        });
        self.change(|s| {
            s.asking = false;
            // Those that were stopped know nothing: they are asked again next time.
            s.asked = (!task.is_cancelled()).then(Instant::now);
            s.at = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
        });
    }
}

impl Page for Updates {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.change(|_| {});
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Updates::default());
    all.push(("Updates", page.clone()));
    let run = page.clone();
    // `anew`, or only when it is too long ago.
    let app = s.slow(app, "updates.look", move |_, task, anew: bool| {
        let (asking, fresh) = { let s = page.lock(); (s.asking, s.asked.is_some_and(|t| t.elapsed() < FRESH)) };
        if !asking && (anew || !fresh) {
            page.look(task);
        }
        Ok(())
    });
    // Answers when the terminal is closed again.
    s.slow(app, "updates.run", move |s, task, _: Value| {
        let terminal = {
            let mut den = s.lock();
            // The copy that is made shall have what was just changed.
            den.store.flush();
            den.store.get("desktop:terminal").as_str().unwrap_or("kitty").to_owned()
        };
        if std::mem::replace(&mut run.lock().working, true) {
            return Err("the terminal is open already".into());
        }
        run.change(|_| {});
        let ended = system::update(light::child(&terminal)).map(|mut child| {
            while matches!(child.try_wait(), Ok(None)) {
                if task.wait_cancelled(Duration::from_millis(400)) {
                    // The window closes; the terminal goes on.
                    return false;
                }
            }
            true
        });
        // What was known is not so any more, whichever page is open now.
        run.change(|s| (s.working, s.asked) = (false, None));
        ended
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn who_does_not_answer_is_not_up_to_date() {
        let u = |name: &str| Update { name: name.into(), source: "Arch", ..Update::default() };
        let mut seen = Seen { all: [Some(Err("==> ERROR: Cannot fetch updates".into())), Some(Err("yay is not installed".into())), None], ..Seen::default() };
        let v = say(&seen);
        assert_eq!((&v["sources"][0]["words"], &v["sources"][1]["state"], &v["sources"][2]["state"]), (&json!("Arch does not answer: Cannot fetch updates"), &json!("none"), &json!("asking")));
        seen.all[0] = Some(Ok(vec![u("vim"), u("linux")]));
        let v = say(&seen);
        assert_eq!((&v["total"], &v["restart"], &v["sources"][0]["rows"][1]["restart"], &v["sources"][0]["rows"][0]["restart"]), (&json!(2), &json!(true), &json!(true), &json!(false)));
        seen.all[0] = Some(Err("checkupdates is not installed".into()));
        assert!(say(&seen)["sources"][0]["words"].as_str().is_some_and(|w| w.ends_with("pacman -Syu pacman-contrib")));
    }
}
