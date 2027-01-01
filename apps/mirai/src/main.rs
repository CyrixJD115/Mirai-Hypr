//! The new Den: the settings of the Mirai desktop in a window of its own. The
//! Den there was stays beside it until this one can do everything.

mod den;
mod home;
mod nav;
mod pages;
mod panels;
mod scale;

use den::Den;
use den_core::light;
use rt::{App, Handle, Result, Task};
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use serde_json::Value;
use std::path::PathBuf;
use std::process::{ExitCode, Stdio};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError, mpsc};
use std::thread;
use std::time::{Duration, Instant};

/// Not settled yet. These two, `[[bin]]` in Cargo.toml and the desktop file.
const NAME: &str = "Mirai Den";
const ID: &str = "org.mirai.Den";

/// The settings, for the commands and for the thread that saves them.
#[derive(Clone)]
pub struct Shared {
    den: Arc<Mutex<Den>>,
    touched: mpsc::Sender<()>,
}

impl Shared {
    fn new(den: Den) -> (Self, mpsc::Receiver<()>) {
        let (touched, hear) = mpsc::channel();
        (Self { den: Arc::new(Mutex::new(den)), touched }, hear)
    }

    /// With settings of its own, in a folder that is empty.
    #[cfg(test)]
    pub fn for_tests() -> Self {
        let dir = std::env::temp_dir().join(format!("mirai-den-{}", std::process::id()));
        for k in ["HOME", "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME"] {
            // SAFETY: always to the same folder, before anything reads it.
            unsafe { std::env::set_var(k, &dir) };
        }
        Self::new(Den::open()).0
    }

    pub fn lock(&self) -> MutexGuard<'_, Den> {
        self.den.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Do something to the settings, and show what became of it.
    pub fn act<R>(&self, rt: &Handle, act: impl FnOnce(&mut Den) -> std::result::Result<R, String>) -> Result<R> {
        let mut den = self.lock();
        let done = act(&mut den);
        den.show(rt);
        if !den.store.is_saved() {
            let _ = self.touched.send(());
        }
        Ok(done?)
    }

    /// A command that does something to the settings, in order with all others.
    /// What it answers the window gets; what it refuses the window says.
    pub fn on<A: DeserializeOwned, R: Serialize>(&self, app: App, name: &str, mut act: impl FnMut(&mut Den, A) -> std::result::Result<R, String> + Send + 'static) -> App {
        let s = self.clone();
        app.on(name, move |rt, args: A| s.act(rt, |den| act(den, args)))
    }

    /// Something slow, beside everything else. It gets the settings only if it asks:
    /// `s.lock()` for a moment, never while it waits for a program or the network.
    pub fn slow<A: DeserializeOwned, R: Serialize>(&self, app: App, name: &str, act: impl Fn(&Shared, &Task, A) -> std::result::Result<R, String> + Send + Sync + 'static) -> App {
        let s = self.clone();
        app.background(name, move |task, args: A| Ok(act(&s, task, args)?))
    }
}

/// What the window asks for with `win.choose`.
#[derive(Default, Deserialize)]
#[serde(default)]
struct Choose {
    title: String,
    folder: String,
    /// `[["Pictures", ["png", "jpg"]]]`
    filters: Vec<(String, Vec<String>)>,
    many: bool,
    dir: bool,
    save: bool,
    /// A name to begin with, when it is to be saved.
    name: String,
}

impl Choose {
    /// Nothing when nothing was chosen.
    fn ask(self) -> Vec<PathBuf> {
        let mut d = rfd::FileDialog::new().set_title(&self.title);
        if !self.folder.is_empty() {
            d = d.set_directory(&self.folder);
        }
        if !self.name.is_empty() {
            d = d.set_file_name(&self.name);
        }
        for (name, ends) in &self.filters {
            d = d.add_filter(name, ends);
        }
        match (self.dir, self.save, self.many) {
            (true, ..) => d.pick_folder().into_iter().collect(),
            (_, true, _) => d.save_file().into_iter().collect(),
            (_, _, true) => d.pick_files().unwrap_or_default(),
            _ => d.pick_file().into_iter().collect(),
        }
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
                den.store.flush_light();
                written = Instant::now();
            }
        }
        // Said where the change was made; on a terminal nobody looks.
        let done = shared.lock().store.flush_checked();
        if let (Err(e), Some(rt)) = (done, WINDOW.get()) {
            rt.emit("say", format!("This could not be saved: {e}"));
        }
    }
}

/// For who has something to say without being asked.
static WINDOW: OnceLock<Handle> = OnceLock::new();

fn main() -> ExitCode {
    // Started by itself, to put back screens that nobody can see.
    if den_core::screens::watch_over() {
        return ExitCode::SUCCESS;
    }
    light::begin();
    let (s, hear) = Shared::new(Den::open());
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

    let (app, all) = pages::add(App::new(ID, NAME), &s);
    let app = scale::add(app, &s);
    app.icon("art/mirai.svg")
        .state("title", NAME)
        .state("nav", nav::list())
        // Pages that watch something take a worker for as long as they are open.
        .background_limits(8, 64)
        .begin(move |rt| {
            let _ = WINDOW.set(rt.clone());
            rings.begin(rt);
            let mut den = began.lock();
            den.pages = all;
            den.begin(rt);
            drop(den);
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
                Some(page) => match opened.act(rt, |d| d.go(rt, page.name)) {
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
            let mut den = last.lock();
            den.store.flush();
            for (_, page) in std::mem::take(&mut den.pages) {
                page.finish();
            }
            drop(den);
            den_core::kitty::settle();
        })
        .on("go", with(|s, rt, page| {
            s.act(rt, |d| d.go(rt, page.as_str().unwrap_or_default()))?;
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
            let name = s.act(rt, |d| d.step(back))?;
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
        // The desktop's own dialog, for a file or a folder.
        .background("choose", |_, q: Choose| Ok(q.ask()))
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
        // The shell goes to it, and keeps which one it is.
        .on("profile", with(|s, _, name| {
            s.lock().store.flush();
            den::call(&["panel", "profile", name.as_str().unwrap_or_default()], true)?;
            Ok(Value::Null)
        }))
        .on("edit", with(|s, _, _| {
            s.lock().store.flush();
            den::call(&["panel", "edit"], true)?;
            Ok(Value::Null)
        }))
        .run(rt::qml!())
}
