//! Plugins for Hyprland and add-ons for the shell: switch, set up, get, make.
//! Building takes minutes: one at a time, heard line by line, and it can be stopped.

use super::{Page, Pages};
use crate::den::{self, Den};
use crate::{Shared, light};
use den_core::addons;
use den_core::job::{Ear, STOPPED, share};
use den_core::plugins::{self, From, OFFERS, Plugin};
use den_core::settings::widgets::Type;
use rt::{App, Handle, Task};
use serde::Serialize;
use serde_json::{Value, json};
use std::collections::VecDeque;
use std::path::Path;
use std::process::Stdio;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

#[derive(Default)]
struct Seen {
    looked: bool,
    plugins: Vec<Plugin>,
    addons: Vec<Type>,
}

impl Seen {
    fn look() -> Self {
        Self { looked: true, plugins: plugins::list(), addons: addons::list() }
    }
}

/// What is being built, tried or fetched, or what became of it.
#[derive(Serialize)]
struct Work {
    /// Of which plugin; `address` is something from the net.
    name: String,
    what: String,
    /// How far, when the program says so itself.
    share: Option<f64>,
    lines: Vec<String>,
    /// When it began, in milliseconds.
    since: u64,
    over: bool,
    /// Why it did not work.
    bad: String,
    #[serde(skip)]
    all: VecDeque<String>,
    #[serde(skip)]
    told: Option<Instant>,
    #[serde(skip)]
    news: bool,
}

/// Lines that are shown, and kept to be copied.
const SHOWN: usize = 7;
const KEPT: usize = 4000;

#[derive(Default)]
struct Plugs {
    seen: Mutex<Seen>,
    work: Mutex<Option<Work>>,
    stop: AtomicBool,
    /// Whether its page is the one that is open.
    here: AtomicBool,
    window: OnceLock<Handle>,
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}

struct Hears<'a>(&'a Plugs, &'a Task);

impl Ear for Hears<'_> {
    fn now(&self, what: &str) {
        if let Some(w) = lock(&self.0.work).as_mut() {
            (w.what, w.share, w.told) = (what.into(), None, None);
            w.news = true;
        }
        self.0.tell();
    }

    fn line(&self, text: &str) {
        if let Some(w) = lock(&self.0.work).as_mut() {
            // A line without a number says nothing about how far it is.
            w.share = share(text).or(w.share);
            // It writes over its own line while it counts.
            let same = |a: &str, b: &str| share(a).is_some() && a.split(':').next() == b.split(':').next() && a.contains(':');
            if w.all.back().is_some_and(|last| same(last, text)) {
                w.all.pop_back();
            }
            w.all.push_back(text.trim_end().chars().take(400).collect());
            if w.all.len() > KEPT {
                w.all.pop_front();
            }
            w.news = true;
        }
        self.0.tell();
    }

    fn off(&self) -> bool {
        self.0.tell();
        self.0.stop.load(Ordering::Relaxed) || self.1.is_cancelled()
    }
}

impl Plugs {
    /// The work, not more often than anyone could read it.
    fn tell(&self) {
        let mut work = lock(&self.work);
        let Some(w) = work.as_mut().filter(|w| w.news && w.told.is_none_or(|t| t.elapsed() > Duration::from_millis(90))) else { return };
        (w.news, w.told) = (false, Some(Instant::now()));
        w.lines = w.all.iter().skip(w.all.len().saturating_sub(SHOWN)).cloned().collect();
        if let Some(rt) = self.window.get() {
            rt.set("pluginWork", &*w);
        }
    }

    /// What there is to say at the end. Why it did not work stands on the page already, if that is open.
    fn end(&self, done: Result<String, String>) -> Result<String, String> {
        match done {
            Err(e) if e == STOPPED => Ok("Stopped. Everything is as it was.".into()),
            Err(e) if self.here.load(Ordering::Relaxed) && lock(&self.work).as_ref().is_some_and(|w| w.bad == e) => Ok(String::new()),
            done => done,
        }
    }

    /// Do something long, one at a time.
    fn work<R>(&self, task: &Task, name: &str, act: impl FnOnce(&dyn Ear) -> Result<R, String>) -> Result<R, String> {
        {
            let mut work = lock(&self.work);
            if let Some(w) = work.as_ref().filter(|w| !w.over) {
                return Err(format!("one at a time: {} is not done yet", if w.name == "address" { "the download" } else { &w.name }));
            }
            let since = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64);
            *work = Some(Work { name: name.into(), what: String::new(), share: None, lines: vec![], since, over: false, bad: String::new(), all: VecDeque::new(), told: None, news: true });
            self.stop.store(false, Ordering::Relaxed);
        }
        self.tell();
        let done = act(&Hears(self, task));
        if let Some(w) = lock(&self.work).as_mut() {
            (w.over, w.news, w.told) = (true, true, None);
            w.bad = done.as_ref().err().filter(|e| *e != STOPPED).cloned().unwrap_or_default();
        }
        self.tell();
        done
    }

    fn look(&self, s: &Shared) {
        let seen = Seen::look();
        *lock(&self.seen) = seen;
        if let Some(rt) = self.window.get() {
            self.show(&s.lock(), rt);
        }
    }

    fn plugin(den: &Den, p: &Plugin) -> Value {
        let on = den.store.plugins().get(&p.name) == Some(&true);
        let begin = format!("hypr:plugin:{}:", p.name);
        let own = if on { plugins::setting_ids(&p.name) } else { vec![] };
        let options: Vec<Value> = den.store.all.iter().filter(|s| on && (s.id.starts_with(&begin) || own.contains(&s.id))).map(|s| {
            let mut v = serde_json::to_value(s).unwrap_or_default();
            (v["key"], v["v"], v["set"]) = (s.id.clone().into(), den.store.get(&s.id), den.store.is_set(&s.id).into());
            v
        }).collect();
        let (says, wrong) = match () {
            () if p.held => ("Left out: Hyprland ended soon after loading it. Switching it on builds and tries it again.", true),
            () if on && !p.fits => ("Built for another Hyprland, so it is asleep. Build it again to wake it.", true),
            () if on && p.stale => ("Its source is newer than what was built. Build it again to have it.", false),
            () => (p.help.as_str(), false),
        };
        json!({
            "name": p.name, "title": p.title, "help": says, "wrong": wrong, "on": on && !p.held, "wanted": on, "fits": p.fits, "options": options,
            "from": match p.from { From::FurArchy => "Mirai", From::You => "Yours", From::Net => "From the net" }, "net": p.from == From::Net,
        })
    }

    fn addon(den: &Den, t: &Type) -> Value {
        let mine = addons::chosen(&den.store).remove(&t.name).unwrap_or_default();
        let options: Vec<Value> = t.options.iter().map(|o| {
            let mut v = serde_json::to_value(o).unwrap_or_default();
            let kept = mine.set.get(&o.key);
            (v["v"], v["set"]) = (kept.unwrap_or(&o.default).clone(), kept.is_some_and(|k| *k != o.default).into());
            v
        }).collect();
        json!({ "name": t.name, "title": t.title, "help": t.broken.as_ref().map_or_else(|| t.help.clone(), |e| format!("addon.json: {e}")), "wrong": t.broken.is_some(), "on": mine.on, "from": if t.own { "Yours" } else { "Mirai" }, "options": options })
    }

    /// Where the source of one is.
    fn folder(&self, sort: &str, name: &str) -> Result<std::path::PathBuf, String> {
        let s = lock(&self.seen);
        let found = if sort == "addon" { s.addons.iter().find(|t| t.name == name).map(|t| t.folder.clone()) } else { s.plugins.iter().find(|p| p.name == name).map(|p| p.source.clone()) };
        found.ok_or_else(|| format!("{name} is gone"))
    }
}

fn open(dir: &Path) -> Result<(), String> {
    let mut child = light::child("xdg-open").arg(dir).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("xdg-open: {e}"))?;
    std::thread::spawn(move || child.wait());
    Ok(())
}

impl Page for Plugs {
    fn open(&self, _den: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.here.store(true, Ordering::Relaxed);
        {
            // Known the first time too, so that nothing comes in late. The page looks again by itself.
            let mut s = lock(&self.seen);
            if !s.looked {
                *s = Seen::look();
            }
        }
        // What went wrong long ago is no news.
        let mut work = lock(&self.work);
        if work.as_ref().is_none_or(|w| w.over) {
            *work = None;
            rt.set("pluginWork", Value::Null);
        }
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let s = lock(&self.seen);
        rt.list("plugins", "name", &s.plugins.iter().map(|p| Self::plugin(den, p)).collect::<Vec<_>>());
        rt.list("addons", "name", &s.addons.iter().map(|t| Self::addon(den, t)).collect::<Vec<_>>());
        let offers = OFFERS.iter().filter(|o| s.looked && !s.plugins.iter().any(|p| p.name == o.name));
        rt.list("offers", "name", &offers.map(|o| json!({ "name": o.name, "title": o.title, "help": o.help, "by": o.url.trim_start_matches("https://github.com/") })).collect::<Vec<_>>());
        rt.set("plugsLooked", s.looked);
    }

    fn left(&self, _den: &mut Den, _rt: &Handle) {
        self.here.store(false, Ordering::Relaxed);
    }

    fn finish(&self) {
        self.stop.store(true, Ordering::Relaxed);
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let page = Arc::new(Plugs::default());
    let p = page.clone();
    app = s.slow(app, "plugins.look", move |s, _, _: Value| {
        p.look(s);
        Ok(())
    });
    let p = page.clone();
    app = s.slow(app, "plugins.switch", move |s, task, (name, on): (String, bool)| {
        let rt = p.window.get().ok_or("open the page first")?;
        let done = p.work(task, &name, |ear| plugins::ready_heard(&name, on, ear)).and_then(|()| {
            s.act(rt, |den| {
                den.store.learn_plugins();
                den.store.set_plugin(&name, on)
            })
            .map_err(|e| e.0)
        });
        p.look(s);
        p.end(done.map(|()| String::new()))
    });
    let p = page.clone();
    app = s.slow(app, "plugins.build", move |s, task, name: String| {
        let done = p.work(task, &name, |ear| plugins::build_heard(&name, ear));
        if done.is_ok() {
            plugins::renew(&name);
            s.lock().store.learn_plugins();
        }
        p.look(s);
        p.end(done.map(|()| format!("{name} is built for this Hyprland.")))
    });
    let p = page.clone();
    app = s.slow(app, "plugins.try", move |_, task, name: String| {
        let done = p.work(task, &name, |ear| plugins::attempt_heard(&name, ear));
        p.end(done.map(|()| format!("{name} works with this Hyprland.")))
    });
    let p = page.clone();
    app = s.slow(app, "plugins.get", move |s, task, at: String| {
        let offer = OFFERS.iter().find(|o| o.name == at);
        let done = p.work(task, offer.map_or("address", |o| o.name), |ear| match offer {
            Some(o) => plugins::install_heard(o.url, o.name, ear).map(|n| ("plugin", n)),
            None => addons::get_heard(&at, "", ear),
        });
        if done.is_ok() {
            s.lock().store.learn_plugins();
            let _ = den::call(&["addon", "reload"], true);
        }
        p.look(s);
        p.end(done.map(|(what, name)| match what {
            "plugin" => format!("{name} is here and works. Switch it on above."),
            "add-on" => format!("The add-on {name} is here. Switch it on above."),
            _ => format!("The {what} {name} is here."),
        }))
    });
    let p = page.clone();
    app = app.on("plugins.stop", move |_, _: Value| {
        p.stop.store(true, Ordering::Relaxed);
        Ok(())
    });
    let p = page.clone();
    app = app.on("plugins.said", move |_, _: Value| Ok(lock(&p.work).as_ref().map(|w| w.all.iter().map(|l| format!("{l}\n")).collect::<String>()).unwrap_or_default()));
    let p = page.clone();
    app = s.slow(app, "plugins.remove", move |s, _, name: String| {
        if s.lock().store.plugins().get(&name) == Some(&true) {
            return Err("switch it off first".into());
        }
        let done = plugins::remove(&name);
        p.look(s);
        done.map(|()| true)
    });
    app = s.on(app, "plugins.addon", |den, (name, on): (String, bool)| addons::switch(&mut den.store, &name, on));
    app = s.on(app, "plugins.option", |den, (name, key, v): (String, String, Value)| addons::set(&mut den.store, &name, &key, &v));
    let p = page.clone();
    app = app.on("plugins.folder", move |_, (sort, name): (String, String)| Ok(open(&p.folder(&sort, &name)?)?));
    let p = page.clone();
    app = s.slow(app, "plugins.make", move |s, _, (sort, name): (String, String)| {
        let dir = if sort == "addon" { addons::create(&name)? } else { plugins::create(&name)? };
        let _ = den::call(&["addon", "reload"], true);
        p.look(s);
        open(&dir)?;
        Ok(format!("It is in {}", dir.display()))
    });
    all.push(("Plugins", page));
    app
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_at_a_time_and_with_its_words() {
        let (p, task) = (Plugs::default(), Task::default());
        let done = p.work(&task, "fox", |ear| {
            ear.now("Building it");
            ["[ 10%] one", "two", "Receiving objects:  40% (4/10)", "Receiving objects:  50% (5/10)"].iter().for_each(|l| ear.line(l));
            assert!(p.work(&task, "owl", |_| Ok(())).is_err_and(|e| e.contains("fox")));
            let w = lock(&p.work);
            let w = w.as_ref().unwrap();
            assert_eq!((w.share, w.all.len(), w.all.back().unwrap().as_str()), (Some(0.5), 3, "Receiving objects:  50% (5/10)"));
            Err::<(), _>("no compiler".to_owned())
        });
        assert_eq!(done, Err("no compiler".into()));
        assert!(lock(&p.work).as_ref().is_some_and(|w| w.over && w.bad == "no compiler"));
        let stopped = p.work(&task, "owl", |ear| {
            p.stop.store(true, Ordering::Relaxed);
            if ear.off() { Err::<(), _>(STOPPED.to_owned()) } else { Ok(()) }
        });
        assert!(p.end(stopped.map(|()| String::new())).is_ok_and(|e| e.starts_with("Stopped")) && lock(&p.work).as_ref().is_some_and(|w| w.bad.is_empty()));
    }
}
