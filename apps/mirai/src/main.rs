//! The new Den: the settings of the Mirai desktop in a window of its own. The
//! Den there was stays beside it until this one can do everything.

mod den;
mod home;
mod light;
mod nav;
mod panels;

use den::Den;
use rt::{Handle, Result};
use serde_json::Value;
use std::process::{ExitCode, Stdio};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError, mpsc};
use std::thread;
use std::time::{Duration, Instant};

/// Not settled yet. These two, `[[bin]]` in Cargo.toml and the desktop file.
const NAME: &str = "Mirai Den";
const ID: &str = "org.mirai.Den";

/// The settings, for the commands and for the thread that saves them.
#[derive(Clone)]
struct Shared {
    den: Arc<Mutex<Den>>,
    touched: mpsc::Sender<()>,
}

impl Shared {
    fn lock(&self) -> MutexGuard<'_, Den> {
        self.den.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Do something to the settings, and show what became of it.
    fn act<R>(&self, rt: &Handle, act: impl FnOnce(&mut Den) -> std::result::Result<R, String>) -> Result<R> {
        let mut den = self.lock();
        let done = act(&mut den);
        den.show(rt);
        if !den.store.is_saved() {
            let _ = self.touched.send(());
        }
        Ok(done?)
    }
}

/// Saves when things have calmed down, and what the shell reads already while
/// something is being dragged.
fn save(shared: &Shared, touched: &mpsc::Receiver<()>) {
    while touched.recv().is_ok() {
        let mut written = Instant::now();
        while touched.recv_timeout(Duration::from_millis(160)).is_ok() {
            let mut den = shared.lock();
            if den.store.is_light() && written.elapsed() > Duration::from_millis(110) {
                den.store.flush();
                written = Instant::now();
            }
        }
        shared.lock().store.flush();
    }
}

fn main() -> ExitCode {
    light::begin();
    let (touched, hear) = mpsc::channel();
    let s = Shared { den: Arc::new(Mutex::new(Den::open())), touched };
    let saver = s.clone();
    thread::spawn(move || save(&saver, &hear));
    // One clone for each command.
    let with = |f: fn(&Shared, &Handle, Value) -> Result<Value>| {
        let s = s.clone();
        move |rt: &Handle, args: Value| f(&s, rt, args)
    };
    let (began, last, opened, heard) = (s.clone(), s.clone(), s.clone(), s.clone());
    let home = Arc::new(home::Home::default());
    let (rings, facts, watched) = (home.clone(), home.clone(), home);
    let mut here = false;

    rt::App::new(ID, NAME)
        .icon("art/mirai.svg")
        .state("title", NAME)
        .state("nav", nav::list())
        .begin(move |rt| {
            rings.begin(rt);
            began.lock().begin(rt);
            let (shared, rt) = (began.clone(), rt.clone());
            den_core::kitty::tell(move || shared.lock().show(&rt));
        })
        .opened(move |rt, words| {
            let first = !std::mem::replace(&mut here, true);
            let words = words.join(" ");
            if !first {
                // Hyprland lets no window take the focus by itself. Without Hyprland Rt has asked already.
                let _ = den_core::hypr::eval(&format!("hl.dispatch(hl.dsp.focus({{ window = 'class:^({})$' }}))", ID.replace('.', "[.]")));
            }
            match nav::find(&words) {
                _ if words.is_empty() => {}
                None => rt.emit("say", format!("there is no page \u{201C}{words}\u{201D}")),
                // There already: the page that is shown leaves before another comes.
                Some(page) if !first => rt.emit("to", page.name),
                Some(page) => match opened.act(rt, |d| d.go(page.name)) {
                    Ok(()) => rt.emit("went", ()),
                    Err(e) => rt.emit("say", e.0),
                },
            }
        })
        // Another program, or the other Den, changed something.
        .changed(move |rt, _| {
            let mut den = heard.lock();
            if den.store.is_stale() {
                den.store.read_again();
            }
            den.show(rt);
        })
        .finish(move |_| {
            last.lock().store.flush();
            den_core::kitty::settle();
        })
        .on("go", with(|s, rt, page| {
            s.act(rt, |d| d.go(page.as_str().unwrap_or_default()))?;
            Ok(Value::Null)
        }))
        .on("set", with(|s, rt, a| {
            s.act(rt, |d| d.store.set(a[0].as_str().unwrap_or_default(), a[1].clone()))?;
            Ok(Value::Null)
        }))
        .on("reset", with(|s, rt, id| {
            s.act(rt, |d| d.store.reset(id.as_str().unwrap_or_default()))?;
            Ok(Value::Null)
        }))
        .on("step", with(|s, rt, back| {
            let back = back == true;
            let name = s.act(rt, |d| if back { d.store.undo() } else { d.store.redo() })?;
            Ok(format!("{} {name}", if back { "Undone:" } else { "Redone:" }).into())
        }))
        .on("back", with(|s, rt, a| {
            let name = s.act(rt, |d| d.store.take_back(a[0].as_str().unwrap_or_default(), a[1].as_u64().unwrap_or_default()))?;
            Ok(format!("Taken back: {name}").into())
        }))
        .on("past", with(|s, _, _| Ok(s.lock().past())))
        .on("search", with(|s, _, words| Ok(s.lock().search(words.as_str().unwrap_or_default()))))
        .on("filter", with(|s, rt, words| {
            s.act(rt, |d| {
                d.filter = words.as_str().unwrap_or_default().to_owned();
                Ok(())
            })?;
            Ok(Value::Null)
        }))
        .on("wear", with(|s, rt, name| Ok(s.act(rt, |d| d.wear(name.as_str().unwrap_or_default()))?.into())))
        // Home, for as long as it is open.
        .background("live", move |task, _: Value| {
            watched.watch(task);
            Ok(())
        })
        .background("facts", move |_, _: Value| {
            facts.facts();
            Ok(())
        })
        .on("visit", |_, at: String| {
            if !at.starts_with("https://") {
                return Err("only addresses in the web".into());
            }
            let mut child = light::child("xdg-open").arg(at).spawn()?;
            thread::spawn(move || child.wait());
            Ok(())
        })
        .on("kitty", |_, _: Value| {
            let mut child = light::child("kitty").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("Kitty does not start: {e}"))?;
            thread::spawn(move || child.wait());
            Ok(())
        })
        .on("panel", with(|s, rt, op| {
            let op: panels::Op = serde_json::from_value(op)?;
            Ok(s.act(rt, |d| d.arrange(&op))?.into())
        }))
        .on("pick", with(|s, rt, id| {
            s.act(rt, |d| {
                d.picked = id.as_str().unwrap_or_default().to_owned();
                Ok(())
            })?;
            Ok(Value::Null)
        }))
        .on("adopt", with(|s, rt, _| {
            s.act(rt, Den::adopt)?;
            Ok(Value::Null)
        }))
        // The old Den, at a page this one does not have yet.
        .on("old", with(|s, _, page| {
            s.lock().store.flush();
            den::old(&["legacy", page.as_str().unwrap_or_default()], false)?;
            Ok(Value::Null)
        }))
        // The shell goes to it, and keeps which one it is.
        .on("profile", with(|s, _, name| {
            s.lock().store.flush();
            den::old(&["panel", "profile", name.as_str().unwrap_or_default()], true)?;
            Ok(Value::Null)
        }))
        .on("edit", with(|s, _, _| {
            s.lock().store.flush();
            den::old(&["panel", "edit"], true)?;
            Ok(Value::Null)
        }))
        .run(rt::qml!())
}
