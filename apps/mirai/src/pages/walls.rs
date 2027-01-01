//! Wallpapers: the user's folder and places to find more. What was found stays
//! while other pages are open.

use super::{Page, Pages};
use crate::den::Den;
use crate::{Shared, light};
use den_core::studio::Studio;
use den_core::walls::{self, CANCELLED, Found, SOURCES, Source};
use rt::{App, Handle, Task};
use serde::Deserialize;
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::SystemTime;

type Stamp = (PathBuf, Option<SystemTime>);

#[derive(Default)]
struct State {
    screens: Vec<String>,
    source: Source,
    words: String,
    /// The screen that is dressed; empty is all.
    on: String,
    found: Vec<Found>,
    more: bool,
    /// The folder as it was when it was read.
    read: Option<Stamp>,
    /// On its way, with what is here of it and how much there will be.
    taking: Option<(String, u64, Option<u64>)>,
    /// What the rows said last: they are not sent again for nothing.
    said: Option<(String, usize)>,
}

#[derive(Default)]
struct Walls {
    window: OnceLock<Handle>,
    state: Mutex<State>,
    stop: AtomicBool,
}

#[derive(Deserialize)]
struct Ask {
    source: Source,
    words: String,
    page: u32,
}

fn hint(s: Source) -> &'static str {
    match s {
        Source::Mine => "find in your folder…",
        Source::Furry => "tags, such as fox forest night",
        _ => "fox, space, neon city…",
    }
}

fn stamp(folder: &Path) -> Stamp {
    (folder.into(), folder.metadata().and_then(|m| m.modified()).ok())
}

/// `~/Pictures` instead of the whole way there.
fn short(folder: &Path) -> String {
    let home = std::env::var_os("HOME").map(PathBuf::from).filter(|h| !h.as_os_str().is_empty());
    home.and_then(|h| folder.strip_prefix(h).ok().map(|p| format!("~/{}", p.display()))).unwrap_or_else(|| folder.display().to_string())
}

/// What the chosen screen wears.
fn worn(den: &Den, on: &str) -> String {
    let look = den.store.look();
    look.screens.get(on).cloned().unwrap_or(look.wallpaper)
}

impl Walls {
    fn lock(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn rows(den: &Den, s: &mut State, rt: &Handle) {
        let (now, folder) = (worn(den, &s.on), den.store.wallpaper_folder());
        let said = Some((now.clone(), s.found.len()));
        if s.said == said {
            return;
        }
        s.said = said;
        rt.list("walls", "at", s.found.iter().map(|f| {
            let far = f.at.starts_with("https://");
            json!({ "at": f.at, "small": f.small, "about": f.words, "live": f.live, "far": far, "worn": !now.is_empty() && walls::place(&f.at, &folder) == Path::new(&now) })
        }).collect::<Vec<_>>());
    }

    fn taking(&self, s: &mut State, now: Option<(String, u64, Option<u64>)>) {
        s.taking = now;
        if let Some(rt) = self.window.get() {
            rt.set("taking", s.taking.as_ref().map(|(at, here, all)| json!({ "at": at, "here": here, "all": all })));
        }
    }

    fn search(&self, shared: &Shared, task: &Task, q: &Ask) -> Result<usize, String> {
        let folder = shared.lock().store.wallpaper_folder();
        let read = stamp(&folder);
        let new = walls::search_while(q.source, &q.words, q.page, &folder, &mut || !task.is_cancelled());
        let den = shared.lock();
        let mut s = self.lock();
        // Somebody asked for something else meanwhile.
        if task.is_cancelled() {
            return Ok(0);
        }
        if q.page <= 1 {
            (s.found, s.said) = (vec![], None);
            (s.source, s.words) = (q.source, q.words.clone());
        }
        let result = new.map(|new| {
            s.more = !new.is_empty() && q.source != Source::Mine;
            if q.source == Source::Mine {
                s.read = Some(read);
            }
            for f in new {
                if !s.found.iter().any(|x| x.at == f.at) {
                    s.found.push(f);
                }
            }
            s.found.len()
        });
        if result.is_err() && q.page <= 1 {
            s.more = false;
        }
        drop(s);
        if let Some(rt) = self.window.get() {
            self.show(&den, rt);
        }
        result
    }

    /// Brings it here, puts it on or makes a theme of it. One at a time.
    /// Answers whether that is done, or was stopped on the way.
    fn take(&self, shared: &Shared, at: &str, theme: bool) -> Result<bool, String> {
        {
            let mut s = self.lock();
            if s.taking.is_some() {
                return Err("one is still on its way".into());
            }
            self.stop.store(false, Ordering::Relaxed);
            self.taking(&mut s, Some((at.into(), 0, None)));
        }
        let done = self.bring(shared, at, theme);
        self.taking(&mut self.lock(), None);
        match done {
            Err(e) if e == CANCELLED => Ok(false),
            done => done.map(|()| true),
        }
    }

    fn bring(&self, shared: &Shared, at: &str, theme: bool) -> Result<(), String> {
        let folder = shared.lock().store.wallpaper_folder();
        let mut said = (u64::MAX, None);
        let file = walls::fetch(at, &folder, &mut |here, all| {
            if said != (here, all) {
                said = (here, all);
                self.taking(&mut self.lock(), Some((at.into(), here, all)));
            }
            !self.stop.load(Ordering::Relaxed)
        })?;
        let file = file.display().to_string();
        let on = self.lock().on.clone();
        let colors = !theme && walls::brings_colors(&shared.lock().store, &file, &on);
        let colors = walls::ready(&file, colors)?;
        if theme {
            let mut made = Studio::from_draft(walls::draft(&file)?);
            made.back = "Wallpapers";
            // The page of the themes shows it.
            let mut den = shared.lock();
            if den.studio.is_some() {
                return Err("another theme is being made in Theme Studio. Save or leave it first".into());
            }
            den.studio = Some(made);
            return Ok(());
        }
        let Some(rt) = self.window.get() else { return Ok(()) };
        shared.act(rt, |den| walls::put(&mut den.store, &file, &on, colors.as_ref(), false)).map_err(|e| e.0)
    }
}

impl Page for Walls {
    fn open(&self, _: &mut Den, rt: &Handle) {
        let _ = self.window.set(rt.clone());
        self.lock().said = None;
    }

    fn show(&self, den: &Den, rt: &Handle) {
        let mut s = self.lock();
        Self::rows(den, &mut s, rt);
        let (look, folder) = (den.store.look(), den.store.wallpaper_folder());
        let own = if s.on.is_empty() { !look.wallpaper.is_empty() } else { look.screens.contains_key(&s.on) };
        rt.set("walls", json!({
            "sources": SOURCES.map(|(id, _, name)| json!([id, name, hint(id)])), "source": s.source, "words": s.words, "screens": s.screens, "on": s.on,
            "more": s.more, "count": s.found.len(), "own": own, "folder": short(&folder),
            // Something came or went since the folder was read.
            "stale": s.source == Source::Mine && s.read.as_ref() != Some(&stamp(&folder)),
        }));
    }

    fn follow(&self, den: &Den) -> Vec<PathBuf> {
        vec![den.store.wallpaper_folder()]
    }

    fn finish(&self) {
        self.stop.store(true, Ordering::Relaxed);
    }
}

pub fn add(mut app: App, s: &Shared, all: &mut Pages) -> App {
    let me = Arc::new(Walls::default());
    all.push(("Wallpapers", me.clone()));

    let it = me.clone();
    app = s.slow(app, "walls.search", move |s, task, q: Ask| it.search(s, task, &q));
    let it = me.clone();
    app = s.slow(app, "walls.screens", move |s, _, _: Value| {
        let there = walls::screens();
        let den = s.lock();
        let mut now = it.lock();
        if !there.contains(&now.on) {
            now.on.clear();
        }
        now.screens = there;
        drop(now);
        it.window.get().inspect(|rt| it.show(&den, rt));
        Ok(())
    });
    let it = me.clone();
    app = s.on(app, "walls.on", move |_, screen: String| {
        it.lock().on = screen;
        Ok(())
    });
    let it = me.clone();
    app = s.on(app, "walls.own", move |den, _: Value| walls::wear(&mut den.store, "", &it.lock().on.clone(), false));
    let it = me.clone();
    app = s.slow(app, "walls.take", move |s, _, (at, theme): (String, bool)| it.take(s, &at, theme));
    app = app.on("walls.stop", move |_, _: Value| {
        me.stop.store(true, Ordering::Relaxed);
        Ok(())
    });
    let s = s.clone();
    app.on("walls.folder", move |_, _: Value| {
        let folder = s.lock().store.wallpaper_folder();
        std::fs::create_dir_all(&folder).map_err(|e| format!("{}: {e}", folder.display()))?;
        let mut child = light::child("xdg-open").arg(folder).stdin(Stdio::null()).stdout(Stdio::null()).spawn().map_err(|e| format!("xdg-open: {e}"))?;
        std::thread::spawn(move || child.wait());
        Ok(())
    })
}
