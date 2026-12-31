//! Dictation: Voxtype listens and types. Which model it hears with, and how it
//! is asked to.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::extras::{self, MODELS, Voice};
use den_core::system::until;
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};

const COMMAND: &str = "voxtype record toggle";
const KEYS: &str = "SUPER + ALT + D";

#[derive(Default)]
struct Seen {
    voice: Option<Voice>,
    /// The keys that ask it to listen.
    keys: String,
    /// `on`, `language`, or the model that is being fetched.
    busy: String,
    /// How much of the model is here.
    part: Option<f64>,
    stop: Arc<AtomicBool>,
}

#[derive(Default)]
struct Dictation {
    window: OnceLock<Handle>,
    seen: Mutex<Seen>,
}

fn say(s: &Seen) -> Value {
    let none = Voice::default();
    let v = s.voice.as_ref().unwrap_or(&none);
    let models: Vec<Value> = MODELS.iter().map(|(name, words, size)| {
        let here = v.have.iter().any(|h| h == name);
        json!({ "name": name, "words": words, "size": size, "here": here, "mine": here && v.model == *name })
    }).collect();
    json!({ "known": s.voice.is_some(), "here": v.here, "on": v.on, "ready": v.have.contains(&v.model), "language": v.language, "english": v.model.ends_with(".en"), "models": models, "keys": s.keys, "free": KEYS, "busy": s.busy, "part": s.part })
}

impl Dictation {
    fn lock(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn change(&self, act: impl FnOnce(&mut Seen)) {
        let mut seen = self.lock();
        act(&mut seen);
        if let Some(rt) = self.window.get() {
            rt.set("voice", say(&seen));
        }
    }

    /// One thing at a time; then how it is.
    fn work(&self, task: &Task, busy: &str, act: impl FnOnce() -> Result<(), String>) -> Result<bool, String> {
        let stop = Arc::new(AtomicBool::new(false));
        {
            let mut seen = self.lock();
            if !seen.busy.is_empty() {
                return Ok(false);
            }
            busy.clone_into(&mut seen.busy);
            seen.stop.clone_from(&stop);
        }
        self.change(|s| s.part = None);
        let over = || stop.load(Ordering::Relaxed) || task.is_cancelled();
        let done = until(&over, act);
        let now = extras::voice();
        self.change(|s| (s.voice, s.busy, s.part) = (Some(now), String::new(), None));
        if over() { Ok(false) } else { done.map(|()| true) }
    }
}

impl Page for Dictation {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
    }

    fn show(&self, den: &Den, _: &Handle) {
        let keys = extras::keys_for(&den.store, COMMAND).unwrap_or_default().to_owned();
        self.change(|s| s.keys = keys);
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Dictation::default());
    all.push(("Dictation", page.clone()));
    let (look, on, model, language, stop) = (page.clone(), page.clone(), page.clone(), page.clone(), page);
    let app = s.slow(app, "dictation.look", move |_, task, _: Value| {
        let now = until(&|| task.is_cancelled(), extras::voice);
        if !task.is_cancelled() {
            look.change(|s| s.voice = Some(now));
        }
        Ok(())
    });
    let app = s.slow(app, "dictation.on", move |_, task, yes: bool| on.work(task, "on", || extras::voice_on(yes)));
    // Answers whether it is used now; it may have been stopped.
    let app = s.slow(app, "dictation.model", move |_, task, name: String| {
        let mut last = -1.0;
        model.work(task, &name, || extras::voice_model(&name, &mut |part| {
            // Every line of voxtype would be more often than anybody sees.
            if part - last >= 0.004 || part >= 1.0 {
                last = part;
                model.change(|s| s.part = Some(part));
            }
        }))
    });
    let app = s.slow(app, "dictation.language", move |_, task, l: String| {
        if !["en", "auto"].contains(&l.as_str()) {
            return Err("there is no such language here".into());
        }
        language.work(task, "language", || extras::voice_language(&l))
    });
    let app = s.on(app, "dictation.keys", |den, _: Value| extras::add_keys(&mut den.store, "Dictate", COMMAND, KEYS));
    s.slow(app, "dictation.stop", move |_, _, _: Value| {
        stop.lock().stop.store(true, Ordering::Relaxed);
        Ok(())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_model_that_is_not_here_is_not_in_use() {
        let mut s = Seen { voice: Some(Voice { here: true, model: "base".into(), have: vec!["tiny.en".into()], ..Voice::default() }), ..Seen::default() };
        let v = say(&s);
        assert_eq!((&v["ready"], &v["english"], &v["models"][2]["mine"], &v["models"][0]["here"]), (&json!(false), &json!(false), &json!(false), &json!(true)));
        s.voice = None;
        assert_eq!(say(&s)["known"], json!(false));
    }
}
