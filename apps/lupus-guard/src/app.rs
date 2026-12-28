//! The window: what it knows, what can happen, and how it moves.

use crate::clipboard;
use crate::session::{Row, Session, State};
use crate::view;
use den_core::theme;
use fur_ui::motion::{Spring, ease_in_out, ease_out, progress, stagger};
use fur_ui::scene::Scene;
use fur_ui::{FONT, Skin};
use iced::widget::operation;
use iced::{Event, Point, Size, Subscription, Task, event, keyboard, time, window};
use lupus_core::{Settings, vault};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use zeroize::{Zeroize, Zeroizing};

const WIPE: Duration = Duration::from_millis(1000);
type Secret = Zeroizing<String>;

/// The text fields. Pages and dialogs share them; none keeps its content.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Input {
    First,
    Second,
    Third,
    Search,
}

impl Input {
    pub fn id(self) -> &'static str {
        match self {
            Self::First => "first",
            Self::Second => "second",
            Self::Third => "third",
            Self::Search => "search",
        }
    }
}

#[derive(Clone, PartialEq, Debug)]
pub enum Dialog {
    Add,
    Rename(usize),
    Remove(usize),
    Link(String),
    Personal,
    Master,
    Export,
    /// Import from the first LupusGuard: a folder, or a backup file.
    Old(bool),
    Restore,
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Change {
    AutoLock,
    Minutes(i32),
    Clipboard(i32),
    Wipe,
    Tries(i32),
}

#[derive(Clone, Debug)]
pub enum Message {
    Tick(Instant),
    Second,
    Opened(window::Id, Size),
    Resized(Size),
    Focus(bool),
    Key(keyboard::Key, keyboard::Modifiers),
    Drag,
    Close,
    /// Text and Enter carry the number of the form they were meant for: on a
    /// stalled computer they may arrive when another one is open.
    Type(u32, Input, String),
    Next(u32, Input),
    Submit(u32),
    Forgot,
    Generate,
    Copy(usize),
    Menu(Option<usize>),
    Move(usize, usize),
    Ask(Dialog),
    /// Show the setup link, which holds the secret.
    Reveal(usize),
    Dismiss,
    Settings(bool),
    Change(Change),
    Lock,
    Backup,
    ImportText,
    /// Something slow finished: what to say, or `None` if the user cancelled.
    Done(Result<Option<String>, String>),
    Copied(usize, Result<u32, String>),
    Hide,
}

pub struct Toast {
    pub words: String,
    pub bad: bool,
    since: Instant,
}

/// The last code copied, and when to take it back.
type Copied = Arc<Mutex<Option<(Secret, Instant)>>>;

pub struct App {
    session: Arc<Mutex<Session>>,
    copied: Copied,
    pub state: State,
    pub path: String,
    pub rows: Vec<Row>,
    pub options: Option<(Settings, u32)>,

    /// Counts up whenever the fields are emptied.
    pub form: u32,
    pub first: Secret,
    pub second: Secret,
    pub third: Secret,
    pub search: String,
    pub generated: Secret,
    /// The master key, between the two steps of setting up.
    master: Option<Secret>,
    pub forgot: bool,
    pub busy: bool,
    pub settings: bool,
    pub menu: Option<usize>,
    pub dialog: Option<(Dialog, Instant)>,
    pub flash: Option<(usize, Instant)>,

    window: Option<window::Id>,
    pub size: Size,
    focused: bool,
    fps: f64,
    born: Instant,
    pub now: Instant,
    since: Instant,
    from: Skin,
    to: Skin,
    wiped: Instant,
    stamp: (String, Option<SystemTime>),
    logo: String,
    orbit: [Spring; 3],
    charge: Spring,
    energy: Spring,
    /// Red for a moment after a wrong password.
    anger: Spring,
    pub toast: Option<Toast>,
    pub toast_a: Spring,
}

fn listen(event: Event, _: event::Status, id: window::Id) -> Option<Message> {
    match event {
        Event::Window(window::Event::Opened { size, .. }) => Some(Message::Opened(id, size)),
        Event::Window(window::Event::Resized(size)) => Some(Message::Resized(size)),
        Event::Window(window::Event::Focused) => Some(Message::Focus(true)),
        Event::Window(window::Event::Unfocused) => Some(Message::Focus(false)),
        Event::Keyboard(keyboard::Event::KeyPressed { key, modifiers, .. }) => Some(Message::Key(key, modifiers)),
        _ => None,
    }
}

fn beside<T: Send + 'static>(work: impl FnOnce() -> T + Send + 'static, done: impl Fn(T) -> Message + Send + 'static) -> Task<Message> {
    Task::future(tokio::task::spawn_blocking(work)).then(move |r| r.map_or_else(|_| Task::none(), |v| Task::done(done(v))))
}

/// Lock when idle, and take copied codes back. Runs on its own, so a busy or
/// hidden window can't put it off.
fn keep_watch(session: Arc<Mutex<Session>>, copied: Copied) {
    std::thread::spawn(move || {
        loop {
            std::thread::sleep(Duration::from_secs(1));
            let mut s = session.lock().unwrap();
            if s.auto_lock_due(Instant::now()) {
                s.lock();
            }
            drop(s);
            let due = copied.lock().unwrap().take_if(|(_, due)| *due <= Instant::now());
            if let Some((code, _)) = due {
                clipboard::clear_if_still(&code);
            }
        }
    });
}

pub fn run() -> iced::Result {
    fur_ui::prefer_low_power();
    let session = Arc::new(Mutex::new(Session::for_this_machine()));
    let copied = Copied::default();
    keep_watch(session.clone(), copied.clone());
    let ours = copied.clone();
    let done = iced::application(move || (App::new(session.clone(), ours.clone()), Task::none()), App::update, view::view)
        .title("Lupus Guard")
        .default_font(FONT)
        .antialiasing(true)
        .style(|a: &App, _| iced::theme::Style { background_color: a.skin().ink, text_color: a.skin().fg })
        .theme(|_: &App| iced::Theme::Dark)
        .window(window::Settings {
            size: Size::new(460.0, 690.0),
            min_size: Some(Size::new(400.0, 560.0)),
            decorations: false,
            platform_specific: window::settings::PlatformSpecific { application_id: "lupus-guard".into(), ..Default::default() },
            ..Default::default()
        })
        .subscription(App::subscription)
        .run();
    // Nothing of ours stays in the clipboard.
    if let Some((code, _)) = copied.lock().unwrap().take() {
        clipboard::clear_if_still(&code);
    }
    done
}

impl App {
    fn new(session: Arc<Mutex<Session>>, copied: Copied) -> Self {
        let now = Instant::now();
        fur_ui::holo::choose(theme::hologram()); { let (h, l) = theme::frames(); fur_ui::holo::frame(h, l) }
        let skin = Skin::from(&theme::palette());
        let s = session.lock().unwrap();
        let (state, path) = (s.state(), s.path().display().to_string());
        drop(s);
        Self {
            session, copied, state, path,
            rows: vec![], options: None,
            form: 0, first: Secret::default(), second: Secret::default(), third: Secret::default(), search: String::new(),
            generated: Secret::default(), master: None,
            forgot: false, busy: false, settings: false, menu: None, dialog: None, flash: None,
            window: None, size: Size::new(460.0, 690.0), focused: true,
            fps: den_core::tuner::levels().app_fps.unwrap_or(60.0),
            born: now, now, since: now,
            from: skin, to: skin, wiped: now - WIPE, stamp: theme::stamp(),
            logo: theme::logo(),
            orbit: [Spring::calm(230.0), Spring::calm(250.0), Spring::calm(30.0)],
            charge: Spring::lively(0.0), energy: Spring::calm(0.0), anger: Spring::calm(0.0),
            toast: None, toast_a: Spring::lively(0.0),
        }
    }

    /// The colours at this moment, also halfway through a change.
    pub fn skin(&self) -> Skin {
        self.from.mix(&self.to, ease_out(progress(self.wiped, self.now, WIPE.mul_f32(0.8))))
    }

    pub fn arriving(&self, i: usize) -> (f32, Skin) {
        let a = if self.fps > 0.0 { stagger(self.since, self.now, i) } else { 1.0 };
        (a, self.skin().faded(a))
    }

    /// Needs the master key: forgotten password, or another computer.
    pub fn recovering(&self) -> bool {
        self.state == State::Moved || (self.state == State::Locked && self.forgot)
    }

    /// Step two of setting up, once the master key is chosen.
    pub fn second_step(&self) -> bool {
        self.master.is_some()
    }

    /// The fox stands large in the middle while there is a password to type.
    fn at_the_gate(&self) -> bool {
        matches!(self.state, State::Locked | State::Moved)
    }

    /// Seconds since 1970, with fractions, for rings that move smoothly.
    pub fn clock(&self) -> f64 {
        SystemTime::now().duration_since(UNIX_EPOCH).map_or(0.0, |d| d.as_secs_f64())
    }

    /// The entries that match the search, with their places in the vault.
    pub fn found(&self) -> Vec<(usize, &Row)> {
        let wanted = self.search.trim().to_lowercase();
        let hit = |r: &Row| r.name.to_lowercase().contains(&wanted) || r.issuer.to_lowercase().contains(&wanted);
        self.rows.iter().enumerate().filter(|(_, r)| hit(r)).collect()
    }

    fn say(&mut self, words: impl Into<String>, bad: bool) {
        self.toast = Some(Toast { words: words.into(), bad, since: self.now });
        self.toast_a.target = 1.0;
    }

    fn forget_typed(&mut self) {
        self.form += 1;
        self.first.zeroize();
        self.second.zeroize();
        self.third.zeroize();
    }

    /// Ask the session how things stand. Moves to another page if needed.
    fn refresh(&mut self) -> Task<Message> {
        let s = self.session.lock().unwrap();
        let state = s.state();
        self.rows = s.rows(lupus_core::now());
        self.options = s.settings();
        drop(s);
        if state == self.state {
            return Task::none();
        }
        self.state = state;
        self.since = self.now;
        self.forget_typed();
        self.search.clear();
        (self.master, self.menu, self.dialog, self.settings, self.forgot) = (None, None, None, false, false);
        self.focus()
    }

    fn focus(&self) -> Task<Message> {
        operation::focus(if self.state == State::Open && self.dialog.is_none() { Input::Search.id() } else { Input::First.id() })
    }

    /// Do something with the session beside the window; errors are shown.
    fn work(&mut self, act: impl FnOnce(&mut Session) -> Result<Option<String>, String> + Send + 'static) -> Task<Message> {
        self.busy = true;
        let session = self.session.clone();
        beside(move || act(&mut session.lock().unwrap()), Message::Done)
    }

    /// The same after the user picked a file. The session is only held after
    /// that, so choosing may take as long as it likes.
    fn with_file(
        &mut self,
        pick: impl FnOnce() -> Option<PathBuf> + Send + 'static,
        act: impl FnOnce(&mut Session, PathBuf) -> Result<Option<String>, String> + Send + 'static,
    ) -> Task<Message> {
        self.busy = true;
        let session = self.session.clone();
        let all = move || {
            let Some(path) = pick() else { return Ok(None) };
            let mut s = session.lock().unwrap();
            s.touch();
            act(&mut s, path)
        };
        beside(all, Message::Done)
    }

    fn resting(&self) -> bool {
        let springs = self.orbit.iter().chain([&self.charge, &self.energy, &self.anger, &self.toast_a]);
        let since = |t: Instant| self.now.saturating_duration_since(t);
        springs.into_iter().all(Spring::resting)
            && since(self.since) > Duration::from_millis(1200)
            && since(self.wiped) > WIPE
            && self.dialog.as_ref().is_none_or(|d| since(d.1) > Duration::from_millis(400))
    }

    fn subscription(&self) -> Subscription<Message> {
        let moving = if self.focused && self.fps > 0.0 {
            let rate = if self.resting() { self.fps.min(30.0) } else { self.fps };
            time::every(Duration::from_secs_f64(1.0 / rate.clamp(1.0, 240.0))).map(Message::Tick)
        } else {
            Subscription::none()
        };
        Subscription::batch([event::listen_with(listen), moving, time::every(Duration::from_secs(1)).map(|_| Message::Second)])
    }

    fn tick(&mut self, now: Instant) {
        let dt = now.saturating_duration_since(self.now).as_secs_f32();
        self.now = now;
        let (w, h) = (self.size.width, self.size.height);
        let to = if self.at_the_gate() {
            let core = if self.recovering() { 62.0 } else { (h * 0.135).clamp(70.0, 130.0) };
            [w / 2.0, if self.recovering() { h * 0.22 } else { h * 0.36 }, core]
        } else {
            [36.0, 35.0, 13.0]
        };
        self.orbit.iter_mut().zip(to).for_each(|(s, t)| s.target = t);
        // One segment lights for every character, as on the login screen.
        self.charge.target = if self.busy { 1.0 } else if self.at_the_gate() { self.first.chars().count().min(32) as f32 / 32.0 } else { 0.0 };
        self.energy.target = self.busy as u8 as f32;
        if self.anger.value > 0.98 {
            self.anger.target = 0.0;
        }
        if self.toast.as_ref().is_some_and(|t| now.saturating_duration_since(t.since) > Duration::from_secs(4)) {
            self.toast_a.target = 0.0;
        }
        self.orbit.iter_mut().chain([&mut self.charge, &mut self.energy, &mut self.anger, &mut self.toast_a])
            .for_each(|s| if self.fps > 0.0 { s.step(dt) } else { s.finish() });
        if self.toast_a.target == 0.0 && self.toast_a.resting() {
            self.toast = None;
        }
    }

    pub fn scene(&self) -> Scene {
        let t = progress(self.wiped, self.now, WIPE);
        let far = self.size.width.hypot(self.size.height) + 80.0;
        let angry = |k: Skin| Skin { accent: fur_ui::mix(k.accent, k.danger, self.anger.value.clamp(0.0, 1.0)), ..k };
        Scene {
            logo: self.logo.clone(),
            time: if self.fps > 0.0 { self.now.saturating_duration_since(self.born).as_secs_f32() } else { 0.0 },
            old: angry(self.from),
            new: angry(self.to),
            wipe: (Point::new(self.size.width / 2.0, 0.0), if t < 1.0 { ease_in_out(t) * far } else { 1e6 }),
            edge: if t < 1.0 { 0.75 * (1.0 - t).sqrt() } else { 0.0 },
            orbit: Point::new(self.orbit[0].value, self.orbit[1].value),
            core: self.orbit[2].value,
            strength: 1.0,
            charge: self.charge.value,
            energy: self.energy.value.clamp(0.0, 1.0),
        }
    }

    pub fn update(&mut self, message: Message) -> Task<Message> {
        // Anything but the clock is the user being here.
        if !matches!(message, Message::Tick(_) | Message::Second | Message::Focus(_) | Message::Done(_)) && self.state == State::Open && !self.busy {
            self.session.lock().unwrap().touch();
        }
        match message {
            Message::Tick(now) => self.tick(now),
            Message::Second => {
                self.fps = den_core::tuner::levels().app_fps.unwrap_or(60.0);
                if self.fps == 0.0 || !self.focused { self.tick(Instant::now()); }
                let stamp = theme::stamp();
                if stamp != self.stamp {
                    self.stamp = stamp;
                    self.logo = theme::logo();
                    self.now = Instant::now();
                    fur_ui::holo::choose(theme::hologram()); { let (h, l) = theme::frames(); fur_ui::holo::frame(h, l) }
                    (self.from, self.to, self.wiped) = (self.skin(), Skin::from(&theme::palette()), self.now);
                }
                // While something is being derived the session is taken.
                if !self.busy {
                    return self.refresh();
                }
            }
            Message::Opened(id, size) => {
                (self.window, self.size) = (Some(id), size);
                (self.now, self.since, self.born) = (Instant::now(), Instant::now(), Instant::now());
                return Task::batch([self.refresh(), self.focus()]);
            }
            Message::Resized(size) => {
                self.size = size;
                self.tick(Instant::now());
            }
            Message::Focus(on) => (self.focused, self.now) = (on, Instant::now()),
            Message::Key(key, mods) => return self.key(key, mods),
            Message::Drag => return self.window.map_or_else(Task::none, window::drag),
            Message::Close => return iced::exit(),
            Message::Type(form, _, mut text) if form != self.form => text.zeroize(),
            Message::Type(_, to, mut text) => match to {
                Input::Search => (self.search, self.menu) = (text, None),
                _ if self.busy => text.zeroize(),
                Input::First => self.first = text.into(),
                Input::Second => self.second = text.into(),
                Input::Third => self.third = text.into(),
            },
            Message::Next(form, to) if form == self.form => return operation::focus(to.id()),
            Message::Next(..) => {}
            Message::Submit(form) if self.busy || form != self.form => {}
            Message::Submit(_) => return self.submit(),
            Message::Forgot => {
                self.forgot = !self.forgot;
                self.since = self.now;
                self.forget_typed();
                return self.focus();
            }
            Message::Generate => match vault::generate_master_key() {
                Ok(key) if self.dialog.is_some() => self.second = key.into(),
                Ok(key) => {
                    self.generated = key.into();
                    self.forget_typed();
                    return self.focus();
                }
                Err(e) => self.say(e.to_string(), true),
            },
            Message::Copy(i) => {
                self.menu = None;
                let (session, copied) = (self.session.clone(), self.copied.clone());
                let copy = move || {
                    let s = session.lock().unwrap();
                    let code = Secret::new(s.code(i, lupus_core::now()).ok_or("no such entry")?);
                    let seconds = s.settings().map_or(30, |(s, _)| s.clipboard_seconds);
                    drop(s);
                    clipboard::copy_secret(&code)?;
                    *copied.lock().unwrap() = (seconds > 0).then(|| (code, Instant::now() + Duration::from_secs(seconds.into())));
                    Ok(seconds)
                };
                return beside(copy, move |r| Message::Copied(i, r));
            }
            Message::Copied(i, Ok(seconds)) => {
                self.flash = Some((i, self.now));
                self.say(if seconds > 0 { format!("Copied. Cleared again in {seconds} seconds.") } else { "Copied.".into() }, false);
            }
            Message::Copied(_, Err(e)) => self.say(e, true),
            Message::Menu(i) => self.menu = if self.menu == i { None } else { i },
            Message::Move(from, to) => {
                self.menu = None;
                return self.work(move |s| s.move_entry(from, to).map(|()| None));
            }
            Message::Ask(d) => {
                self.menu = None;
                self.forget_typed();
                if let Dialog::Rename(i) = d {
                    self.first = self.rows[i].name.clone().into();
                }
                // Switching between folder and file must not start over.
                let since = self.dialog.take().map_or(self.now, |(_, s)| s);
                self.dialog = Some((d, since));
                return self.focus();
            }
            Message::Reveal(i) => {
                let link = self.session.lock().unwrap().uri(i).unwrap_or_default();
                return self.update(Message::Ask(Dialog::Link(link)));
            }
            Message::Dismiss => {
                self.dialog = None;
                self.forget_typed();
                return if self.settings { Task::none() } else { self.focus() };
            }
            Message::Settings(on) => {
                (self.settings, self.menu, self.since) = (on, None, self.now);
                return if on { Task::none() } else { self.focus() };
            }
            Message::Change(c) => {
                let Some((mut s, mut wipe)) = self.options.clone() else { return Task::none() };
                let step = |v: u32, by: i32, lo: u32, hi: u32| v.saturating_add_signed(by).clamp(lo, hi);
                match c {
                    Change::AutoLock => s.auto_lock = !s.auto_lock,
                    Change::Minutes(by) => s.lock_minutes = step(s.lock_minutes, by, 1, 240),
                    Change::Clipboard(by) => s.clipboard_seconds = step(s.clipboard_seconds, by, 0, 600),
                    // Enough tries that a typo can't destroy everything.
                    Change::Wipe => wipe = if wipe > 0 { 0 } else { 10 },
                    Change::Tries(by) => wipe = step(wipe, by, 3, 100),
                }
                self.options = Some((s.clone(), wipe));
                return self.work(move |v| v.set_settings(s, wipe).map(|()| None));
            }
            Message::Lock => {
                self.session.lock().unwrap().lock();
                return self.refresh();
            }
            Message::Backup => {
                let pick = || rfd::FileDialog::new().set_title("Save a backup").set_file_name("lupus-guard.fmfa").save_file();
                return self.with_file(pick, |s, p| s.backup(Some(&p)).map(|p| Some(format!("Saved to {}.", p.display()))));
            }
            Message::ImportText => {
                let pick = || rfd::FileDialog::new().set_title("Import accounts").add_filter("Text", &["txt"]).pick_file();
                return self.with_file(pick, |s, p| {
                    let text = Secret::new(std::fs::read_to_string(&p).map_err(|e| format!("{}: {e}", p.display()))?);
                    s.import_text(&text).map(Some)
                });
            }
            Message::Done(result) => {
                self.busy = false;
                self.now = Instant::now();
                match result {
                    Ok(words) => {
                        self.dialog = None;
                        self.forget_typed();
                        if let Some(w) = words {
                            self.say(w, false);
                        }
                    }
                    Err(e) => {
                        if self.at_the_gate() {
                            self.anger.target = 1.0;
                        }
                        self.form += 1;
                        self.first.zeroize();
                        self.say(e, true);
                    }
                }
                let moved = self.refresh();
                return Task::batch([moved, if self.settings && self.dialog.is_none() { Task::none() } else { self.focus() }]);
            }
            Message::Hide => self.toast_a.target = 0.0,
        }
        Task::none()
    }

    fn twice(&mut self) -> bool {
        let same = !self.first.is_empty() && self.first == self.second;
        if !same {
            self.say("Type the same password twice.", true);
        }
        same
    }

    fn submit(&mut self) -> Task<Message> {
        let (a, b, c) = (self.first.clone(), self.second.clone(), self.third.clone());
        if let Some((d, _)) = self.dialog.clone() {
            return match d {
                Dialog::Add => self.work(move |s| s.add(&a, &b).map(|()| None)),
                Dialog::Rename(i) => self.work(move |s| s.rename(i, &a).map(|()| None)),
                Dialog::Remove(i) => self.work(move |s| s.remove(i).map(|()| Some("Deleted.".into()))),
                Dialog::Link(_) => self.update(Message::Dismiss),
                Dialog::Personal if !self.twice() => Task::none(),
                Dialog::Personal => self.work(move |s| s.change_personal(&a).map(|()| Some("Personal password changed.".into()))),
                Dialog::Master if b.trim().is_empty() => {
                    self.say("Type or generate a new master key.", true);
                    Task::none()
                }
                Dialog::Master => self.work(move |s| s.change_master(&a, &b).map(|()| Some("Master key changed. Write the new one down.".into()))),
                Dialog::Export => {
                    // Check the key before asking where to put it.
                    let text = match self.session.lock().unwrap().export_plain(&a) {
                        Ok(t) => Secret::new(t),
                        Err(e) => return Task::done(Message::Done(Err(e))),
                    };
                    let pick = || rfd::FileDialog::new().set_title("Export without encryption").set_file_name("lupus-guard.txt").save_file();
                    self.with_file(pick, move |_, p| {
                        vault::write_private(&p, text.as_bytes()).map_err(|e| format!("{}: {e}", p.display()))?;
                        Ok(Some("Exported without encryption. Delete the file when you're done.".into()))
                    })
                }
                Dialog::Old(folder) => {
                    let pick = move || {
                        let d = rfd::FileDialog::new().set_title("Where is the old LupusGuard?");
                        if folder { d.pick_folder() } else { d.add_filter("LupusGuard backup", &["cyx"]).pick_file() }
                    };
                    self.with_file(pick, move |s, p| s.import_lupusguard(&p, &a, &b).map(Some))
                }
                Dialog::Restore => {
                    let pick = || rfd::FileDialog::new().set_title("Restore a backup").add_filter("Backup", &["fmfa"]).pick_file();
                    self.with_file(pick, |s, p| s.restore(&p).map(|()| Some("Restored. Unlock with that backup's password.".into())))
                }
            };
        }
        match self.state {
            State::Setup if self.master.is_none() => {
                let plain = |s: &str| s.replace([' ', '-'], "").to_uppercase();
                let good = if self.generated.is_empty() { !a.trim().is_empty() && a == b } else { plain(&a) == plain(&self.generated) };
                if !good {
                    let words = if self.generated.is_empty() { "Type your own master key twice, or generate one." } else { "That's not the generated key. Type it as written down." };
                    self.say(words, true);
                    return Task::none();
                }
                self.master = Some(if self.generated.is_empty() { a } else { self.generated.clone() });
                self.generated.zeroize();
                self.forget_typed();
                self.since = self.now;
                self.focus()
            }
            State::Setup => {
                if !self.twice() {
                    return Task::none();
                }
                let master = self.master.clone().unwrap_or_default();
                self.work(move |s| s.create(&master, &a).map(|()| None))
            }
            State::Locked | State::Moved if self.recovering() => {
                if b.is_empty() || b != c {
                    self.say("Type the same new personal password twice.", true);
                    return Task::none();
                }
                self.work(move |s| s.recover(&a, &b).map(|()| None))
            }
            State::Locked if !a.is_empty() => self.work(move |s| s.unlock(&a).map(|()| None)),
            State::Open if !self.settings => match self.found().first().map(|(i, _)| *i) {
                Some(i) => self.update(Message::Copy(i)),
                None => Task::none(),
            },
            _ => Task::none(),
        }
    }

    fn key(&mut self, key: keyboard::Key, mods: keyboard::Modifiers) -> Task<Message> {
        use keyboard::{Key, key::Named};
        let open = self.state == State::Open && !self.busy;
        match key.as_ref() {
            Key::Named(Named::Tab) => return if mods.shift() { operation::focus_previous() } else { operation::focus_next() },
            Key::Named(Named::Escape) if self.busy => {}
            Key::Named(Named::Escape) if self.dialog.is_some() => return self.update(Message::Dismiss),
            Key::Named(Named::Escape) if self.menu.is_some() => {
                self.menu = None;
                return self.focus();
            }
            Key::Named(Named::Escape) if self.settings => return self.update(Message::Settings(false)),
            Key::Named(Named::Escape) => {
                self.search.clear();
                return self.focus(); // Iced leaves the field on Escape
            }
            Key::Character("l") if mods.command() && open => return self.update(Message::Lock),
            Key::Character("n") if mods.command() && open && self.dialog.is_none() => return self.update(Message::Ask(Dialog::Add)),
            Key::Character(",") if mods.command() && open => return self.update(Message::Settings(!self.settings)),
            _ => {}
        }
        Task::none()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use lupus_core::{Device, KdfParams};

    fn app(test: &str) -> App {
        let dir = std::env::temp_dir().join(format!("lupus-app-{}-{test}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let mut s = Session::new(dir.join("vault.fmfa"), Ok(Device::from_id("d")), KdfParams::insecure_fast());
        s.create("master", "personal").unwrap();
        let mut a = App::new(Arc::new(Mutex::new(s)), Copied::default());
        let _ = a.refresh();
        a
    }

    #[test]
    fn late_typing_never_reaches_another_form() {
        let mut a = app("late");
        let _ = a.update(Message::Ask(Dialog::Add));
        let old = a.form;
        let _ = a.update(Message::Type(old, Input::Second, "JBSWY3DPEHPK3PXP".into()));
        let _ = a.update(Message::Ask(Dialog::Add));
        let _ = a.update(Message::Type(old, Input::Second, "JBSWY3DPEHPK3PXPGEZD".into()));
        let _ = a.update(Message::Submit(old));
        assert!(a.second.is_empty() && !a.busy);
        let _ = a.update(Message::Type(a.form, Input::Second, "GEZD".into()));
        assert_eq!(a.second.as_str(), "GEZD");
    }

    #[test]
    fn locking_forgets_everything() {
        let mut a = app("lock");
        let _ = a.update(Message::Ask(Dialog::Master));
        let _ = a.update(Message::Type(a.form, Input::First, "master".into()));
        let _ = a.update(Message::Lock);
        assert_eq!(a.state, State::Locked);
        assert!(a.first.is_empty() && a.rows.is_empty() && a.dialog.is_none() && a.options.is_none());
    }
}
