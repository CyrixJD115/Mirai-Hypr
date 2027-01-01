//! What the windows ask for. Commands that change the marks run in order; what
//! draws, reads or writes runs beside them, on a view taken in a moment.

use crate::files::Files;
use crate::film;
use crate::home;
use crate::sheet::Sheet;
use crate::still::{self, Later};
use den_core::settings::Store;
use den_core::{hypr, light, look, theme};
use paw_core::call::{self, Call, Goal, Next};
use paw_core::choice::{self, Then};
use paw_core::paint::{Fonts, Frame, Mark};
use paw_core::record::Sound;
use paw_core::{Choices, How, Place, Shot, What, desk, dress, keep, read, record, take};
use rt::{App, Handle, Result, Task};
use serde::Deserialize;
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::{ExitCode, Stdio};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError, mpsc};
use std::thread;
use std::time::{Duration, Instant};

pub struct Paw {
    pub call: Mutex<Call>,
    store: Mutex<Store>,
    files: Files,
    still: Mutex<Arc<Later>>,
    /// While something is chosen all of the desk, then the picture.
    sheet: Mutex<Option<Sheet>>,
    fonts: OnceLock<Arc<Fonts>>,
    /// The picture that the window has as a file.
    shown: Mutex<usize>,
    /// For what works beside the commands and has something to show at the end.
    rt: OnceLock<Handle>,
    /// The first screen shows it.
    drawn: mpsc::Sender<()>,
    seen: Mutex<mpsc::Receiver<()>>,
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}

/// What was chosen, and what for.
#[derive(Deserialize)]
struct Take {
    act: String,
    place: Place,
    /// A screen, window or panel, if it is exactly that.
    sort: String,
    id: String,
    title: String,
    how: How,
    sound: Sound,
}

fn ink(hex: &str) -> [u8; 3] {
    let n = |i: usize| hex.get(i..i + 2).and_then(|h| u8::from_str_radix(h, 16).ok()).unwrap_or(0);
    [n(1), n(3), n(5)]
}

fn memory_file() -> PathBuf {
    den_core::state_dir().join("pawprint-editor.json")
}

fn installed(program: &str) -> bool {
    std::env::var_os("PATH").is_some_and(|p| std::env::split_paths(&p).any(|d| d.join(program).is_file()))
}

impl Paw {
    pub fn new(call: Call) -> std::result::Result<Self, String> {
        let (drawn, seen) = mpsc::channel();
        Ok(Self { drawn, seen: Mutex::new(seen), call: Mutex::new(call), store: Mutex::new(Store::open()), files: Files::new()?, still: Mutex::default(), sheet: Mutex::default(), fonts: OnceLock::new(), shown: Mutex::new(0), rt: OnceLock::new() })
    }

    fn fonts(&self) -> Arc<Fonts> {
        self.fonts.get_or_init(|| {
            let look = look::of(&lock(&self.store));
            let own = |f: &str| if f == "Space Grotesk" { den_core::shell_dir().join("assets/fonts/SpaceGrotesk-Bold.ttf").display().to_string() } else { f.to_owned() };
            Arc::new(Fonts::new(&own(look["fonts"]["main"].as_str().unwrap_or("JetBrainsMono Nerd Font")), "JetBrainsMono Nerd Font"))
        }).clone()
    }

    /// The theme's colours for a new frame, and the wallpaper there is.
    fn frame(&self) -> Frame {
        let (p, store) = (theme::palette(), lock(&self.store));
        let wall = store.look().wallpaper;
        // One that moves has a picture that stands for it.
        let wall = if den_core::walls::is_live(&wall) { den_core::walls::still(&wall).display().to_string() } else { wall };
        let kept: Option<Frame> = std::fs::read(memory_file()).ok().and_then(|t| serde_json::from_slice::<Value>(&t).ok()).and_then(|v| serde_json::from_value(v["frame"].clone()).ok());
        // How it looks is remembered, but not every picture shall have one.
        Frame { on: false, from: ink(&p.accent), to: ink(&p.bg), wall, ..kept.unwrap_or_default() }
    }

    /// What the window is bound to that does not come from a picture.
    fn dress(&self, rt: &Handle) {
        rt.set("look", look::of(&lock(&self.store)));
        self.follow(rt, false);
    }

    /// The files that others change what we show in; at home also the folders with the pictures.
    fn follow(&self, rt: &Handle, home: bool) {
        let config = den_core::config_dir().join("furarchy");
        let mut all: Vec<PathBuf> = ["hypr-shell.json", "shell/config.json"].iter().map(|f| config.join(f)).collect();
        all.extend(theme::folders().iter().map(|d| d.join(lock(&self.store).look().theme).join("colors.toml")));
        all.extend(if home { home::folders().to_vec() } else { vec![] });
        rt.follow(all);
    }

    fn begin(self: &Arc<Self>, rt: &Handle) {
        let _ = self.rt.set(rt.clone());
        self.dress(rt);
        self.tell(rt, &lock(&self.call));
        rt.batch(|b| {
            b.set("tools", std::fs::read(memory_file()).ok().and_then(|t| serde_json::from_slice::<Value>(&t).ok()).map_or(json!({}), |v| v["tools"].clone()));
            b.set("can", json!({ "words": installed("tesseract"), "codes": true, "film": installed("wf-recorder"), "ffmpeg": installed("ffmpeg"), "trash": installed("gio") }));
            // A test has all windows in one, where it can reach them.
            b.set("inside", std::env::var_os("PAWPRINT_INSIDE").is_some());
        });
    }

    /// What is to be chosen for, and how it is set already.
    fn tell(&self, rt: &Handle, call: &Call) {
        rt.set("call", json!({ "goal": format!("{:?}", call.goal).to_lowercase(), "then": call.then, "how": call.how, "sound": call.sound }));
    }

    fn fail(&self, rt: &Handle, e: &str) {
        eprintln!("pawprint: {e}");
        let _ = light::child("notify-send").args(["-a", "Pawprint", "That did not work", "--", e]).stdin(Stdio::null()).status();
        rt.quit(1);
    }

    /// Goes on with what `paw_core` leaves to a window.
    fn go(self: &Arc<Self>, rt: &Handle, next: Next) {
        match next {
            Next::Done(said) => {
                if !said.is_empty() {
                    println!("{said}");
                }
                rt.quit(0);
            }
            Next::Choose(call) => {
                *lock(&self.call) = call;
                let later = Arc::new(Later::default());
                *lock(&self.still) = later.clone();
                *lock(&self.sheet) = None;
                let (me, rt) = (self.clone(), rt.clone());
                thread::spawn(move || {
                    // Not one frame of Hyprland's own way to open a layer.
                    let _ = hypr::eval("hl.layer_rule({ name = 'pawprint', match = { namespace = '^furarchy-pawprint' }, no_anim = true })");
                    let full = thread::spawn(desk::look);
                    let files = still::look().and_then(|f| {
                        rt.set("still", f.show());
                        still::freeze(&me.files.dir, f)
                    });
                    match files {
                        Ok(mut files) => {
                            time("frozen");
                            rt.batch(|b| {
                                b.set("still", files.show());
                                b.set("mode", "choose");
                            });
                            // First what is seen, then the pixels to work with.
                            let _ = lock(&me.seen).recv_timeout(Duration::from_millis(500));
                            if let Ok(Ok(desk)) = full.join() {
                                files.narrow(desk);
                                rt.set("still", files.show());
                            }
                            later.put(files.load());
                            me.fonts();
                        }
                        Err(e) => me.fail(&rt, &e),
                    }
                });
            }
            Next::Edit(shot) => self.edit(rt, shot),
            Next::Ask(shot) => {
                self.edit(rt, shot);
                rt.set("mode", "ask");
            }
            Next::Open(file) if film::is(&file) => self.panel(rt, &file),
            Next::Open(file) => match call::open(&file) {
                Ok(im) => {
                    let title = file.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default();
                    self.edit(rt, Shot { place: Place { x: 0.0, y: 0.0, w: f64::from(im.width()), h: f64::from(im.height()) }, image: im, scale: 1.0, title });
                    // It is a file already.
                    self.change(rt, |s| { let view = s.view(); s.keep(&view) }).unwrap_or_default();
                }
                Err(e) => self.fail(rt, &e),
            },
            Next::Home => {
                home::show(rt, &lock(&self.store));
                self.follow(rt, true);
                rt.set("mode", "home");
            }
            Next::Filming(_) => {
                // Begun by words alone: the window knows no screens yet.
                if let Ok(files) = still::look() {
                    rt.set("still", files.show());
                }
                rt.set("mode", "filming");
            }
        }
    }

    /// A film that is there: to look at, cut and keep.
    fn panel(&self, rt: &Handle, file: &Path) {
        match film::about(file) {
            Ok(about) => {
                rt.set("reel", about);
                rt.set("mode", "film");
            }
            Err(e) => self.fail(rt, &e),
        }
    }

    fn edit(&self, rt: &Handle, shot: Shot) {
        let sheet = Sheet::new(shot.image, shot.title, self.fonts(), self.frame());
        self.open(rt, sheet);
    }

    fn open(&self, rt: &Handle, sheet: Sheet) {
        *lock(&self.sheet) = Some(sheet);
        if let Err(e) = self.show(rt) {
            rt.emit("say", e);
        }
        rt.set("mode", "edit");
    }

    /// Draws what is new and says how the sheet stands.
    fn show(&self, rt: &Handle) -> std::result::Result<(), String> {
        let mut sheet = lock(&self.sheet);
        let Some(s) = sheet.as_mut() else { return Ok(()) };
        let base = s.base();
        let is = Arc::as_ptr(&base) as usize;
        let mut shown = lock(&self.shown);
        if !s.desk && *shown != is {
            s.based(self.files.write(&base)?);
            *shown = is;
        }
        let (about, rows) = s.show(&self.files)?;
        rt.list("marks", "key", rows);
        rt.set("sheet", about);
        Ok(())
    }

    /// Does something to the sheet. While something is chosen, that is all of the desk.
    fn change<R>(&self, rt: &Handle, act: impl FnOnce(&mut Sheet) -> R) -> std::result::Result<R, String> {
        self.ready()?;
        let done = lock(&self.sheet).as_mut().map(act).ok_or("there is no picture")?;
        self.show(rt)?;
        Ok(done)
    }

    fn ready(&self) -> std::result::Result<(), String> {
        if lock(&self.sheet).is_none() {
            let later = lock(&self.still).clone();
            let still = later.get()?;
            let (base, _) = still.cut(still.desk.all, false)?;
            let mut sheet = Sheet::new(base, "Desk".into(), self.fonts(), self.frame());
            sheet.desk = true;
            lock(&self.sheet).get_or_insert(sheet);
        }
        Ok(())
    }

    fn view(&self) -> std::result::Result<crate::sheet::View, String> {
        self.ready()?;
        Ok(lock(&self.sheet).as_ref().ok_or("there is no picture")?.view())
    }

    /// Something was chosen: a picture, words, or what to film.
    fn take(self: &Arc<Self>, rt: &Handle, t: Take) -> std::result::Result<(), String> {
        let mut call = lock(&self.call).clone();
        (call.how, call.sound) = (t.how, t.sound);
        let then = |copy, save, edit| Then { copy, save, edit, ask: false };
        call.then = match t.act.as_str() {
            "copy" => then(true, false, false),
            "save" => then(false, true, false),
            "edit" => then(false, false, true),
            _ => call.then,
        };
        call.goal = match t.act.as_str() {
            "copy" | "save" | "edit" => Goal::Picture,
            "words" => Goal::Words,
            "codes" => Goal::Codes,
            "film" => Goal::Film,
            _ => call.goal,
        };
        let what = match t.sort.as_str() {
            "screen" => What::Screen { name: Some(t.id.clone()) },
            "window" => What::Window { id: Some(t.id.clone()) },
            "panel" => What::Panel { id: t.id.clone() },
            "desk" => What::Everything,
            _ => {
                choice::remember_area(t.place);
                What::Area { place: t.place }
            }
        };
        // Later, or for longer: as it is then, not as it was.
        let codes = call.goal == Goal::Codes;
        if call.how.delay > 0.0 && matches!(call.goal, Goal::Words | Goal::Codes) {
            let shot = take::take(&what, &call.how)?;
            self.read(rt, shot, codes);
            return Ok(());
        }
        if call.goal == Goal::Film || call.how.delay > 0.0 {
            let next = call.with(what)?;
            self.go(rt, next);
            return Ok(());
        }
        let still = lock(&self.still).clone().get()?;
        let marked = lock(&self.sheet).as_ref().is_some_and(Sheet::marked);
        let picture = call.goal == Goal::Picture;
        // One that others cover is asked for by itself, so that it is whole.
        let alone = (t.sort == "window" && !marked && still.covered(&t.id)).then(|| {
            take::take(&what, &How { border: picture && call.how.border, shadow: picture && call.how.shadow, ..call.how }).ok()
        }).flatten();
        let whole = alone.is_some();
        let (image, scale) = still.cut(t.place, call.how.pointer)?;
        let mut shot = alone.unwrap_or(Shot { image, place: t.place, scale, title: t.title });
        if marked {
            let mut sheet = {
                let whole = lock(&self.sheet);
                let whole = whole.as_ref().ok_or("there is no picture")?;
                let all = still.desk.all;
                let k = f64::from(whole.size().0) / all.w.max(1.0);
                whole.cut(shot.image.clone(), (((t.place.x - all.x) * k) as f32, ((t.place.y - all.y) * k) as f32), (scale / k) as f32, shot.title.clone())
            };
            if call.goal == Goal::Picture && call.then.edit {
                self.open(rt, sheet);
                return Ok(());
            }
            sheet.show(&self.files)?;
            shot.image = sheet.view().flat();
        } else if t.sort == "window" && !whole && picture && (call.how.border || call.how.shadow) {
            shot = dress::on(shot, &t.id, &call.how)?;
        }
        if matches!(call.goal, Goal::Words | Goal::Codes) {
            self.read(rt, shot, codes);
            return Ok(());
        }
        let next = call.chosen(shot)?;
        self.go(rt, next);
        Ok(())
    }

    /// The words and codes in a picture: to the clipboard, and into a small window if somebody wants to see them.
    fn read(self: &Arc<Self>, rt: &Handle, shot: Shot, codes: bool) {
        let (me, rt) = (self.clone(), rt.clone());
        if !Choices::read().show_words {
            // The screens show themselves again already, and this ends once it is copied.
            thread::spawn(move || {
                let found = me.words(&shot.image, codes);
                let (words, why) = (found["first"].as_str().unwrap_or_default(), found["why"].as_str().unwrap_or_default());
                if found["copied"] == true {
                    println!("{words}");
                    paw_core::tell("Copied", words, None);
                } else {
                    paw_core::tell("Nothing copied", if why.is_empty() { "the clipboard cannot be reached" } else { why }, None);
                }
                rt.quit(0);
            });
            return;
        }
        let file = self.files.write(&shot.image).unwrap_or_default();
        rt.set("words", json!({ "busy": true, "file": file, "w": shot.image.width(), "h": shot.image.height() }));
        *lock(&self.sheet) = Some(Sheet::new(shot.image.clone(), shot.title, self.fonts(), self.frame()));
        rt.set("mode", "words");
        thread::spawn(move || {
            let found = me.words(&shot.image, codes);
            rt.set("words", json!({ "busy": false, "file": file, "w": shot.image.width(), "h": shot.image.height(), "found": found }));
        });
    }

    /// `code` is whether somebody asked for what a code says, and not for the words around it.
    fn words(&self, im: &image::RgbaImage, code: bool) -> Value {
        let (text, codes) = thread::scope(|t| {
            let codes = t.spawn(|| read::codes(im));
            (read::words(im), codes.join().unwrap_or_else(|_| Err(String::new())))
        });
        let codes = codes.unwrap_or_default();
        let (text, why) = match text { Ok(t) => (t, String::new()), Err(e) => (String::new(), e) };
        let first = if text.is_empty() || code && !codes.is_empty() { codes.join("\n") } else { text.clone() };
        let copied = !first.is_empty() && keep::copy_words(&first).is_ok();
        json!({ "text": text, "links": read::links(&text), "codes": codes, "why": why, "first": first, "copied": copied })
    }

    /// The picture goes somewhere.
    fn out(&self, how: &Out) -> std::result::Result<Value, String> {
        let view = self.view()?;
        let title = lock(&self.sheet).as_ref().map(|s| s.title.clone()).unwrap_or_default();
        let path = |p: PathBuf| p.display().to_string();
        let done = match how.to.as_str() {
            "copy" => {
                keep::copy(&view.finished())?;
                json!({ "words": "Copied" })
            }
            "save" => {
                let file = path(keep::save(&view.finished(), &title)?);
                json!({ "words": format!("Saved as {file}"), "file": file })
            }
            "as" => {
                keep::save_as(&view.finished(), &how.file)?;
                let file = path(how.file.clone());
                json!({ "words": format!("Saved as {file}"), "file": file })
            }
            // For another window to take, until this one closes.
            "hand" => {
                let file = self.files.dir.join(format!("{}.png", den_core::plain_name(&title).unwrap_or_else(|| "picture".into())));
                keep::save_as(&view.finished(), &file)?;
                return Ok(json!({ "file": path(file) }));
            }
            "words" => return Ok(self.words(&view.flat(), false)),
            other => return Err(format!("a picture cannot go to {other}")),
        };
        if let Some(s) = lock(&self.sheet).as_mut() {
            s.keep(&view);
        }
        if let Some(rt) = self.rt.get() {
            self.show(rt)?;
        }
        Ok(done)
    }

    /// A picture from the clipboard.
    fn paste(&self) -> std::result::Result<image::RgbaImage, String> {
        let out = light::child("wl-paste").args(["--no-newline", "--type", "image/png"]).stdin(Stdio::null()).output().map_err(|e| format!("wl-paste: {e}"))?;
        image::load_from_memory(&out.stdout).map(|i| i.to_rgba8()).map_err(|_| "there is no picture in the clipboard".into())
    }

    fn remember(&self, tools: Value) {
        let frame = lock(&self.sheet).as_ref().map(|s| s.view().frame().clone());
        let _ = den_core::desktop::write(&memory_file(), json!({ "tools": tools, "frame": frame }).to_string().as_bytes());
    }
}

#[derive(Deserialize)]
struct Out {
    to: String,
    #[serde(default)]
    file: PathBuf,
}

static BEGAN: OnceLock<Instant> = OnceLock::new();

/// How long it took to get here, for the tests.
fn time(what: &str) {
    if std::env::var_os("PAWPRINT_TIME").is_some() {
        eprintln!("{what} after {} ms", BEGAN.get().map_or(0, |b| b.elapsed().as_millis()));
    }
}

/// Hyprland is told before there is a window, so that none is tiled first and moves then. It
/// remembers that until it reads its settings again; once is enough.
fn in_the_middle(on: bool) {
    let rule = format!("(function() if PAWPRINT_FLOATS == {on} then return end PAWPRINT_FLOATS = {on} \
        hl.window_rule({{ name = 'pawprint', enabled = {on}, match = {{ class = '^(pawprint)$' }}, float = true, center = true }}) end)()");
    let _ = hypr::eval(&rule); // without Hyprland there is nobody to tell
}

pub fn run(paw: Paw, next: Next, began: Instant) -> ExitCode {
    let _ = BEGAN.set(began);
    time("settings read");
    in_the_middle(Choices::read().float);
    let paw = Arc::new(paw);
    // One for each command.
    let on = |f: fn(&Arc<Paw>, &Handle, Value) -> Result<Value>| {
        let p = paw.clone();
        move |rt: &Handle, args: Value| f(&p, rt, args)
    };
    let beside = |f: fn(&Arc<Paw>, &Task, Value) -> Result<Value>| {
        let p = paw.clone();
        move |task: &Task, args: Value| f(&p, task, args)
    };
    let (first, last, heard) = (paw.clone(), paw.clone(), paw.clone());
    App::new("pawprint", "Pawprint")
        .icon("art/pawprint.png")
        .background_limits(6, 64)
        .state("mode", "")
        .begin(move |rt| {
            first.begin(rt);
            first.go(rt, next);
        })
        .changed(move |rt, _| {
            lock(&heard.store).read_again();
            heard.dress(rt);
            if rt.get::<String>("mode").is_ok_and(|m| m == "home") {
                home::show(rt, &lock(&heard.store));
                heard.follow(rt, true);
                rt.emit("look again", ());
            }
        })
        .finish(move |_| last.files.clear())
        // For the test that measures how long it took until something was seen.
        .on("drawn", on(|p, _, _| {
            time("drawn");
            let _ = p.drawn.send(());
            Ok(Value::Null)
        }))
        .on("take", on(|p, rt, a| Ok(p.take(rt, serde_json::from_value(a)?).map(|()| Value::Null)?)))
        .background("color", beside(|p, _, a| {
            let later = lock(&p.still).clone();
            Ok(later.get()?.color(a[0].as_f64().unwrap_or(0.0), a[1].as_f64().unwrap_or(0.0)).map_or(Value::Null, |c| format!("#{:02X}{:02X}{:02X}", c[0], c[1], c[2]).into()))
        }))
        .background("ready", beside(|p, _, _| Ok(p.ready().map(|()| Value::Null)?)))
        // ---- marks ----
        .background("draft", beside(|p, _, a| Ok(serde_json::to_value(p.view()?.draft(serde_json::from_value(a)?, &p.files)?)?)))
        .on("mark.put", on(|p, rt, a| {
            let m: Mark = serde_json::from_value(a[0].clone())?;
            Ok(p.change(rt, |s| s.put(m, a[1].as_str().unwrap_or_default()))?.into())
        }))
        .on("mark.at", on(|p, _, a| {
            let n = |i: usize| a[i].as_f64().unwrap_or(0.0) as f32;
            Ok(lock(&p.sheet).as_ref().and_then(|s| s.at((n(0), n(1)), n(2))).into())
        }))
        .on("mark.remove", on(|p, rt, id| Ok(p.change(rt, |s| s.remove(id.as_u64().unwrap_or(0))).map(|()| Value::Null)?)))
        .on("mark.double", on(|p, rt, id| Ok(p.change(rt, |s| s.double(id.as_u64().unwrap_or(0)))?.into())))
        .on("mark.order", on(|p, rt, a| Ok(p.change(rt, |s| s.order(a[0].as_u64().unwrap_or(0), a[1].as_i64().unwrap_or(0))).map(|()| Value::Null)?)))
        .on("clear", on(|p, rt, _| Ok(p.change(rt, Sheet::clear).map(|()| Value::Null)?)))
        .on("undo", on(|p, rt, back| Ok(p.change(rt, |s| s.undo(back != false))?.into())))
        // ---- the picture ----
        .on("crop", on(|p, rt, a| {
            let part: Option<[f32; 4]> = serde_json::from_value(a)?;
            Ok(p.change(rt, |s| s.crop(part)).map(|()| Value::Null)?)
        }))
        .on("turn", on(|p, rt, right| Ok(p.change(rt, |s| s.turn(right != false)).map(|()| Value::Null)?)))
        .on("mirror", on(|p, rt, across| Ok(p.change(rt, |s| s.mirror(across != false)).map(|()| Value::Null)?)))
        .on("resize", on(|p, rt, wide| Ok(p.change(rt, |s| s.resize(wide.as_u64().unwrap_or(0) as u32))?.map(|()| Value::Null)?)))
        .on("frame", on(|p, rt, f| {
            let f: Frame = serde_json::from_value(f)?;
            Ok(p.change(rt, |s| s.frame(f)).map(|()| Value::Null)?)
        }))
        .background("ring", beside(|p, _, a| Ok(p.view()?.ring(a[0].as_f64().unwrap_or(1.0) as f32, ink(a[1].as_str().unwrap_or_default()), &p.files)?)))
        .background("out", beside(|p, _, a| Ok(p.out(&serde_json::from_value(a)?)?)))
        .on("paste", on(|p, rt, _| {
            let im = p.paste()?;
            Ok(p.change(rt, |s| s.replace(im)).map(|()| Value::Null)?)
        }))
        .on("bring", on(|p, rt, file| {
            let im = call::open(file.as_str().unwrap_or_default().as_ref())?;
            Ok(p.change(rt, |s| s.replace(im)).map(|()| Value::Null)?)
        }))
        // From its words, or from the question what to do with it, to the editor.
        .on("reopen", on(|p, rt, _| {
            rt.set("mode", "edit");
            p.show(rt)?;
            Ok(Value::Null)
        }))
        .on("fail", on(|p, rt, e| {
            p.fail(rt, e.as_str().unwrap_or_default());
            Ok(Value::Null)
        }))
        .on("remember", on(|p, _, tools| {
            p.remember(tools);
            Ok(Value::Null)
        }))
        // ---- the start window ----
        .background("recent", beside(|p, _, _| {
            home::recent(p.rt.get().ok_or("too early")?);
            Ok(Value::Null)
        }))
        .on("choice", on(|p, rt, a| {
            Choices::set(a[0].as_str().unwrap_or_default(), a[1].clone())?;
            let mut store = lock(&p.store);
            store.read_again();
            home::show(rt, &store);
            Ok(Value::Null)
        }))
        // The window has gone. When nothing of it is seen any more, it begins.
        .on("start", on(|p, rt, a| {
            let go: home::Go = serde_json::from_value(a)?;
            rt.set("mode", "");
            rt.set("only", if matches!(go.what.as_str(), "window" | "panel") { go.what.as_str() } else { "" });
            thread::sleep(home::fading());
            let next = go.call(&lock(&p.call)).go()?;
            if let Next::Choose(call) = &next {
                p.tell(rt, call);
            }
            p.go(rt, next);
            Ok(Value::Null)
        }))
        .on("open", on(|p, rt, file| {
            p.go(rt, Next::Open(file.as_str().unwrap_or_default().into()));
            Ok(Value::Null)
        }))
        // ---- films ----
        .background("film.watch", beside(|p, task, _| Ok(film::watch(task, p.rt.get().ok_or("too early")?).map(|()| Value::Null)?)))
        .background("film.stop", beside(|p, _, _| {
            let file = record::end(true)?;
            p.panel(p.rt.get().ok_or("too early")?, &file);
            Ok(Value::Null)
        }))
        .background("film.pause", |_, on: bool| Ok(record::pause(on)?))
        .background("film.cut", beside(|p, _, a| {
            let file: PathBuf = serde_json::from_value(a[0].clone())?;
            let new = record::cut(&file, a[1].as_f64().unwrap_or(0.0), a[2].as_f64().unwrap_or(0.0))?;
            p.panel(p.rt.get().ok_or("too early")?, &new);
            Ok(new.display().to_string().into())
        }))
        .background("film.turn", |task, (file, kind): (PathBuf, String)| Ok(record::turning(&file, &kind, &mut |done| task.progress(done))?.display().to_string()))
        .background("film.strip", beside(|p, task, a| Ok(film::strip(task, &serde_json::from_value::<PathBuf>(a[0].clone())?, a[1].as_u64().unwrap_or(8) as u32, &p.files).map(|()| Value::Null)?)))
        .on("film.copy", |_, file: PathBuf| Ok(keep::copy_file(&file)?))
        .on("film.play", |_, file: PathBuf| {
            // In the surroundings that we were started in, not in our own lean ones.
            let mut child = light::child("xdg-open").arg(file).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn()?;
            thread::spawn(move || child.wait());
            Ok(())
        })
        .on("trash", |_, file: PathBuf| Ok(keep::trash(&file)?))
        // ---- words, files, the web ----
        .on("words.copy", on(|_, _, t| Ok(keep::copy_words(t.as_str().unwrap_or_default()).map(|()| Value::Null)?)))
        .on("folder", on(|_, _, f| Ok(keep::show(f.as_str().unwrap_or_default().as_ref()).map(|()| Value::Null)?)))
        .on("visit", on(|_, _, at| {
            let at = at.as_str().unwrap_or_default();
            if !["https://", "http://", "mailto:"].iter().any(|s| at.starts_with(s)) {
                return Err("only addresses in the web".into());
            }
            let mut child = light::child("xdg-open").arg(at).stdin(Stdio::null()).spawn()?;
            thread::spawn(move || child.wait());
            Ok(Value::Null)
        }))
        .background("choose", |_, q: Choose| Ok(q.ask()))
        .on("time", |_, what: String| {
            time(&what);
            Ok(())
        })
        .on("quit", on(|_, rt, _| {
            rt.quit(0);
            Ok(Value::Null)
        }))
        .run(rt::qml!())
}

/// The desktop's own dialog, to save or to open a picture.
#[derive(Deserialize)]
struct Choose {
    title: String,
    save: bool,
    #[serde(default)]
    name: String,
}

impl Choose {
    fn ask(self) -> Vec<PathBuf> {
        let d = rfd::FileDialog::new().set_title(&self.title).set_directory(Choices::read().folder);
        let d = if self.save { d.add_filter("PNG", &["png"]).add_filter("JPEG", &["jpg", "jpeg"]).add_filter("WebP", &["webp"]).set_file_name(&self.name) } else { d.add_filter("Pictures", &["png", "jpg", "jpeg", "webp"]) };
        if self.save { d.save_file() } else { d.pick_file() }.into_iter().collect()
    }
}
