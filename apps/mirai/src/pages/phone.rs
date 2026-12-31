//! Phone: the ones that KDE Connect sees, and what they can be asked for.

use super::{Page, Pages};
use crate::Shared;
use crate::den::Den;
use den_core::extras::{self, Phone, Ring};
use den_core::system::until;
use rt::{App, Handle, Task};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

const EVERY: Duration = Duration::from_secs(6);

#[derive(Default)]
struct Seen {
    here: bool,
    all: Option<Result<Vec<Phone>, String>>,
    /// Which phone, and what it is asked for.
    busy: Option<(String, String)>,
    /// Asked to pair: the phone has to say yes as well.
    asked: Vec<String>,
}

#[derive(Default)]
struct Phones {
    window: OnceLock<Handle>,
    seen: Mutex<Seen>,
}

fn words(p: &Phone, asked: bool) -> &'static str {
    match (p.near, p.paired) {
        (false, _) => "not in reach",
        (_, true) => "connected",
        _ if asked => "say yes on the phone",
        _ => "found; both have to agree",
    }
}

fn row(s: &Seen, p: &Phone) -> Value {
    let doing = s.busy.as_ref().filter(|b| b.0 == p.id).map_or("", |b| &b.1);
    json!({ "key": p.id, "title": p.name, "near": p.near, "paired": p.paired, "words": words(p, s.asked.contains(&p.id)), "charge": p.charge.unwrap_or(-1), "charging": p.charging, "doing": doing })
}

impl Phones {
    fn lock(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn change(&self, act: impl FnOnce(&mut Seen)) {
        let mut seen = self.lock();
        act(&mut seen);
        let Some(rt) = self.window.get() else { return };
        let all = seen.all.as_ref().and_then(|r| r.as_ref().ok()).map(Vec::as_slice).unwrap_or_default();
        rt.list("phones", "key", all.iter().map(|p| row(&seen, p)).collect::<Vec<_>>());
        rt.set("phone", json!({ "here": seen.here, "known": seen.all.is_some(), "problem": seen.all.as_ref().and_then(|r| r.as_ref().err()), "busy": seen.busy.is_some(), "count": all.len() }));
    }

    fn read(&self, task: &Task) {
        let read = until(&|| task.is_cancelled(), extras::phones);
        if !task.is_cancelled() {
            self.change(|s| {
                // Those that agreed, or are gone, are not waited for any more.
                let open = |id: &String| read.as_ref().is_ok_and(|all| all.iter().any(|p| p.id == *id && p.near && !p.paired));
                s.asked.retain(open);
                s.all = Some(read);
            });
        }
    }

    fn work(&self, task: &Task, id: &str, what: &str, act: impl FnOnce() -> Result<(), String>) -> Result<(), String> {
        {
            let mut seen = self.lock();
            if seen.busy.is_some() {
                return Ok(());
            }
            seen.busy = Some((id.into(), what.into()));
        }
        self.change(|_| {});
        let done = until(&|| task.is_cancelled(), act);
        self.change(|s| {
            s.busy = None;
            if what == "pair" && done.is_ok() {
                s.asked.push(id.into());
            }
        });
        self.read(task);
        done
    }
}

impl Page for Phones {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.change(|s| s.here = extras::has("kdeconnect-cli"));
    }
}

pub fn add(app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Phones::default());
    all.push(("Phone", page.clone()));
    let (watch, ask, file) = (page.clone(), page.clone(), page);
    let app = s.slow(app, "phone.watch", move |_, task, _: Value| {
        while watch.lock().here {
            watch.read(task);
            if task.wait_cancelled(EVERY) {
                break;
            }
        }
        Ok(())
    });
    // Answers what to say about it.
    let app = s.slow(app, "phone.ask", move |_, task, (id, what): (String, String)| {
        let (act, words) = match what.as_str() {
            "pair" => (Ring::Pair, "Say yes on the phone."),
            "forget" => (Ring::Unpair, "Forgotten."),
            "ring" => (Ring::Ring, "It rings."),
            "clipboard" => (Ring::Clipboard, "Sent."),
            _ => return Err("a phone cannot do that".into()),
        };
        ask.work(task, &id, &what, || extras::phone(&id, act)).map(|()| words)
    });
    s.slow(app, "phone.file", move |_, task, (id, path): (String, PathBuf)| file.work(task, &id, "file", || extras::phone_file(&id, &path)).map(|()| "Sent."))
}
