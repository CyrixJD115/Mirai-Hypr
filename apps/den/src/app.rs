//! The window: what it knows, what can happen, and how it moves.

use fur_ui::holo::Panel;
use crate::{performance, animations, extras, fyzen, helpers, home, keys, rows, rules, studio, themes, things, thumbs, login, looks, plugs, system, walls};
use den_core::desktop::Look;
use den_core::machine::{self, Facts, Live, Watcher};
use den_core::packs::{self, Pack};
use crate::appearance::{EVERY_FRAME, Motion, Preview};
use den_core::settings::Store;
use den_core::theme::{self, Palette, folders};
use fur_ui::motion::{Spring, ease_in_out, ease_out, progress};
use fur_ui::picker::Hsv;
use fur_ui::scene::Scene;
use fur_ui::widgets::{El, Tone, PAGE, caps, gap, icon, input_style, label, modal, press};
use fur_ui::{FONT, Skin, fade};
use iced::widget::image::Handle;
use iced::widget::{button, column, container, mouse_area, operation, row, selector, space, stack, text, text_input};
use iced::{Border, Center, Event, Fill, Padding, Point, Right, Size, Subscription, Task, event, keyboard, time, window};
use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

pub const NAV: f32 = 208.0;
const WIPE: Duration = Duration::from_millis(1100);
const NAV_SCROLL: &str = "den-navigation";
pub const SAMPLE: Duration = Duration::from_secs(2);
pub const HISTORY: usize = 32;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Page {
    Home,
    Themes,
    Studio,
    /// A page made from the catalogue.
    Settings(&'static str),
    Animations,
    Performance,
    Keys,
    Rules,
    Everything,
    Widgets,
    Agents,
    Reactions,
    Walls,
    Looks,
    Login,
    Plugs,
    System(system::Part),
    Extras(extras::Part),
}

type Entry = (Page, &'static str, &'static str);

pub const NAV_ITEMS: [(&str, &[Entry]); 6] = [
    ("", &[(Page::Home, icon::HOME, "Home"), (Page::Themes, icon::PALETTE, "Themes"), (Page::Walls, icon::IMAGE, "Wallpapers"), (Page::Looks, "\u{F0211}", "Looks")]),
    ("Hyprland", &[(Page::Settings("windows"), "\u{F05B2}", "Windows"), (Page::Animations, "\u{F05D8}", "Animations"), (Page::Keys, "\u{F030C}", "Shortcuts"), (Page::Rules, "\u{F0279}", "App rules")]),
    ("Shell", &[(Page::Settings("hologram"), "\u{F0AFA}", "Hologram"), (Page::Performance, "\u{F04C5}", "Performance"), (Page::Extras(extras::Part::Sounds), "\u{F0313}", "Sounds"), (Page::Settings("bar"), "\u{F10AB}", "Panels"), (Page::Settings("island"), "\u{F1050}", "Island"), (Page::Settings("launcher"), "\u{F14DE}", "Launcher"), (Page::Settings("sidebars"), "\u{F10AC}", "Sidebars"), (Page::Settings("widgets"), "\u{F0379}", "Desktop"), (Page::Widgets, "\u{F072C}", "Widgets"), (Page::Settings("alerts"), "\u{F009A}", "Alerts")]),
    ("System", &[(Page::Agents, "\u{F06A9}", "Agents"), (Page::Reactions, "\u{F0241}", "Reactions"), (Page::Plugs, "\u{F0431}", "Plugins"), (Page::Login, "\u{F033E}", "Login & lock"), (Page::Settings("input"), "\u{F037D}", "Input"), (Page::Everything, "\u{F0493}", "Everything")]),
    ("Computer", &[(Page::System(system::Part::Displays), "\u{F0379}", "Displays"), (Page::System(system::Part::Sound), "\u{F057E}", "Sound"), (Page::System(system::Part::Network), "\u{F05A9}", "Network"), (Page::System(system::Part::Power), "\u{F0079}", "Power"), (Page::System(system::Part::Updates), "\u{F06B0}", "Updates"), (Page::System(system::Part::Backups), "\u{F006F}", "Backups")]),
    ("Extras", &[(Page::Settings("general"), "\u{F0493}", "General"), (Page::Settings("terminal"), "\u{F018D}", "Terminal"), (Page::Settings("fyzen"), fyzen::ICON, "Fyzen Explorer"), (Page::Extras(extras::Part::Shots), "\u{F0E51}", "Screenshots"), (Page::Extras(extras::Part::Gaming), "\u{F0297}", "Gaming"), (Page::Extras(extras::Part::Voice), "\u{F036C}", "Dictation"), (Page::Extras(extras::Part::Lights), "\u{F0335}", "Lights"), (Page::Extras(extras::Part::Phone), "\u{F011C}", "Phone")]),
];
const ITEM: f32 = 33.0;
const GROUP: f32 = 29.0;

static FIRST: std::sync::OnceLock<Page> = std::sync::OnceLock::new();

/// Begin on this page, by its name in the list on the left.
pub fn open_at(name: &str) -> Result<(), String> {
    // Both are panels now; menus and habits still say the old names.
    let name = if ["bar", "dock"].iter().any(|n| n.eq_ignore_ascii_case(name)) { "Panels" } else { name };
    let all = || NAV_ITEMS.iter().flat_map(|(_, i)| i.iter());
    let page = all().find(|(_, _, n)| n.eq_ignore_ascii_case(name)).ok_or_else(|| format!("there is no page '{name}'; there are: {}", all().map(|(_, _, n)| *n).collect::<Vec<_>>().join(", ")))?;
    let _ = FIRST.set(page.0);
    Ok(())
}

/// Where the pill rests for a page.
fn place(page: Page) -> f32 {
    let page = if page == Page::Studio { Page::Themes } else { page };
    let mut y = 0.0;
    for (name, items) in NAV_ITEMS {
        y += if name.is_empty() { 0.0 } else { GROUP };
        for (p, ..) in items {
            if *p == page {
                return y;
            }
            y += ITEM;
        }
    }
    0.0
}

#[derive(Clone, Debug)]
pub enum Message {
    Tick(Instant),
    Replay,
    Listen(&'static str),
    /// Look for changes made elsewhere.
    Check,
    Sample,
    Sampled(Live),
    Facts(Facts),
    Thumb(String, Result<(u32, u32, Vec<u8>), String>),
    Opened(window::Id, Size),
    Resized(Size),
    Focus(bool),
    Key(keyboard::Key, keyboard::Modifiers),
    Drag,
    Close,
    Go(Page),
    Select(Page),
    Hover(String, bool),
    Wear(String),
    /// Ask another of ourselves to do this.
    Own(&'static [&'static str]),
    Owned(Result<(), String>),
    FyzenFound(fyzen::Status),
    OpenFyzen(&'static [&'static str]),
    Wallpaper(String),
    PickPicture,
    Picked(Option<String>),
    Undo,
    Redo,
    Set(String, Value),
    Reset(String),
    /// Typed, but not yet in force.
    Draft(String, String),
    Commit(String),
    OpenColor(String),
    PickColor(Hsv),
    Alpha(f64),
    More(&'static str),
    Filter(String),
    Search(bool),
    Query(String),
    Jump(usize),
    /// Bring a setting into view.
    Reach(f32),
    Anim(animations::Message),
    Perform(performance::Message),
    Keys(keys::Message),
    Rules(rules::Message),
    Things(things::Message),
    Helpers(helpers::Message),
    Walls(walls::Message),
    Looks(looks::Message),
    Login(login::Message),
    Plugs(plugs::Message),
    System(system::Message),
    Extras(extras::Message),
    Done(Result<(), String>),
    Doom(Option<String>),
    Delete,
    Studio(studio::Message),
    Hide,
}

pub struct Toast {
    pub words: String,
    pub bad: bool,
    pub undo: bool,
    pub since: Instant,
}

/// A colour being changed.
pub struct ColorEdit {
    pub id: String,
    pub at: Hsv,
    pub alpha: Option<f32>,
}

struct Search {
    words: String,
    at: usize,
    hits: Vec<rows::Hit>,
    since: Instant,
}

pub struct Den {
    pub store: Store,
    /// When something was last changed; saved a moment later.
    touched: Instant,
    written: Instant,
    pub texts: HashMap<String, String>,
    pub color: Option<ColorEdit>,
    pub more: HashSet<&'static str>,
    pub filter: String,
    pub pulse: Option<(String, Instant)>,
    search: Option<Search>,
    pub anim: animations::State,
    pub perf: performance::State,
    pub keys: keys::State,
    pub rules: rules::State,
    pub things: things::State,
    pub helpers: helpers::State,
    pub walls: walls::State,
    pub looks: looks::State,
    pub login: login::State,
    pub plugs: plugs::State,
    pub system: system::State,
    pub extras: extras::State,
    pub fyzen: fyzen::Status,

    window: Option<window::Id>,
    pub size: Size,
    focused: bool,
    pub motion: Motion,
    pub preview: Option<Preview>,
    pub voice: Option<Result<den_core::voice::Engine, String>>,
    elapsed: f32,
    pub now: Instant,
    pub page: Page,
    /// When this page was entered.
    pub since: Instant,
    pill: Spring,
    orbit: [Spring; 4],

    from: Skin,
    to: Skin,
    wipe: (Point, Instant),
    stamp: (String, Option<std::time::SystemTime>),

    watcher: Arc<Mutex<Watcher>>,
    pub facts: Option<Facts>,
    pub live: Option<Live>,
    pub sampled: Instant,
    /// Processor, memory, disk and battery, moving to their readings.
    pub gauges: [Spring; 4],
    pub cpu_past: Vec<f32>,
    pub net_past: Vec<f32>,

    pub packs: Vec<Pack>,
    pub look: Look,
    pub thumbs: HashMap<String, Handle>,
    asked: HashSet<String>,
    pub hover: HashMap<String, Spring>,
    pub draft: Option<studio::Studio>,
    toast: Option<Toast>,
    toast_a: Spring,
    doomed: Option<(String, Instant)>,
}

/// The pointer, kept outside the messages: it moves far too often to redraw
/// everything for it. Only theme changes ask where it was.
static POINTER: AtomicU64 = AtomicU64::new(0);

fn pointer() -> Point {
    let v = POINTER.load(Ordering::Relaxed);
    Point::new(f32::from_bits((v >> 32) as u32), f32::from_bits(v as u32))
}

fn listen(event: Event, _: event::Status, id: window::Id) -> Option<Message> {
    match event {
        Event::Mouse(iced::mouse::Event::CursorMoved { position: p }) => {
            POINTER.store((p.x.to_bits() as u64) << 32 | p.y.to_bits() as u64, Ordering::Relaxed);
            None
        }
        Event::Window(window::Event::Opened { size, .. }) => Some(Message::Opened(id, size)),
        Event::Window(window::Event::Resized(size)) => Some(Message::Resized(size)),
        Event::Window(window::Event::Focused) => Some(Message::Focus(true)),
        Event::Window(window::Event::Unfocused) => Some(Message::Focus(false)),
        Event::Keyboard(keyboard::Event::KeyPressed { key, modifiers, .. }) => Some(Message::Key(key, modifiers)),
        _ => None,
    }
}

/// Run something slow beside the window.
pub fn beside<T: Send + 'static>(work: impl FnOnce() -> T + Send + 'static, done: impl Fn(T) -> Message + Send + 'static) -> Task<Message> {
    Task::future(tokio::task::spawn_blocking(work)).then(move |r| r.map_or_else(|_| Task::none(), |v| Task::done(done(v))))
}

pub fn run() -> iced::Result {
    fur_ui::prefer_low_power();
    iced::application(Den::new, Den::update, Den::view)
        .title("Mirai Den Legacy")
        .default_font(FONT)
        .antialiasing(true)
        .style(|den: &Den, _| iced::theme::Style { background_color: den.skin().ink, text_color: den.skin().fg })
        .theme(|_: &Den| iced::Theme::Dark)
        .window(window::Settings {
            size: Size::new(1200.0, 820.0),
            min_size: Some(Size::new(860.0, 580.0)),
            decorations: false,
            platform_specific: window::settings::PlatformSpecific { application_id: "den".into(), ..Default::default() },
            ..Default::default()
        })
        .subscription(Den::subscription)
        .run()
}

impl Den {
    fn new() -> (Self, Task<Message>) {
        let now = Instant::now();
        let skin = Skin::from(&theme::palette());
        let mut store = Store::open();
        store.aside = true;
        let look = store.look();
        let den = Self {
            motion: Motion::read(&store),
            store,
            touched: now,
            written: now,
            texts: HashMap::new(),
            color: None,
            more: HashSet::new(),
            filter: String::new(),
            pulse: None,
            search: None,
            anim: Default::default(),
            perf: Default::default(),
            keys: Default::default(),
            rules: Default::default(),
            things: Default::default(),
            helpers: Default::default(),
            walls: Default::default(),
            looks: Default::default(),
            login: Default::default(),
            plugs: Default::default(),
            system: Default::default(),
            extras: Default::default(),
            fyzen: Default::default(),
            window: None,
            size: Size::new(1200.0, 820.0),
            focused: true,
            preview: None,
            voice: None,
            elapsed: 0.0,
            now,
            page: Page::Home,
            since: now,
            pill: Spring::lively(0.0),
            // It begins small and dark, and swings into place.
            orbit: [Spring::calm(1180.0), Spring::calm(380.0), Spring::calm(40.0), Spring::calm(0.0)],
            from: skin,
            to: skin,
            wipe: (Point::ORIGIN, now - WIPE),
            stamp: theme::stamp(),
            watcher: Arc::default(),
            facts: None,
            live: None,
            sampled: now,
            gauges: [Spring::calm(0.0); 4],
            cpu_past: vec![],
            net_past: vec![],
            packs: packs::list(),
            look,
            thumbs: HashMap::new(),
            asked: HashSet::new(),
            hover: HashMap::new(),
            draft: None,
            toast: None,
            toast_a: Spring::lively(0.0),
            doomed: None,
        };
        let first = Task::batch([beside(machine::facts, Message::Facts), Task::done(Message::Sample), FIRST.get().map_or_else(Task::none, |p| Task::done(Message::Go(*p)))]);
        (den, first)
    }

    /// The colours at this moment, also halfway through a change.
    pub fn skin(&self) -> Skin {
        if !self.motion.on { return self.to; }
        self.from.mix(&self.to, ease_out(progress(self.wipe.1, self.now, WIPE.mul_f32(0.8))))
    }

    /// How far item `i` of the page has arrived, and the colours for it.
    pub fn arriving(&self, i: usize) -> (f32, Skin) {
        let a = self.motion.arrival(self.since, self.now, i);
        (a, self.skin().faded(self.motion.reveal.opacity(a)))
    }

    /// Animation time, paused while the window is resting.
    pub fn seconds(&self) -> f32 {
        self.elapsed
    }

    pub fn worn(&self) -> Option<&Pack> {
        self.packs.iter().find(|p| p.name == self.look.theme)
    }

    fn read_motion(&mut self) {
        let motion = Motion::read(&self.store);
        // How often it draws is no reason to begin anew.
        self.motion.fps = motion.fps;
        if motion != self.motion {
            // Moving a slider should never collapse the panel containing it.
            self.since = self.now - Duration::from_secs(2);
            self.preview = None;
            self.motion = motion;
        }
    }

    /// The tuner may have changed how often we draw since.
    fn follow_tuner(&mut self) {
        let live = den_core::tuner::levels();
        self.motion.fps = den_core::tuner::app_fps(&self.store, &live);
        self.motion.on = self.store.get("desktop:motion") != false && self.motion.fps > 0.0;
        self.perf.detail = !live.windows_plain;
        self.perf.refresh = live.hz();
        self.perf.window_level = live.levels.get("Windows").copied().unwrap_or(100.0);
    }

    fn dress(&mut self, to: Skin) {
        if to != self.to {
            self.from = self.skin();
            self.to = to;
            self.wipe = (pointer(), self.now);
        }
    }

    pub fn say(&mut self, words: impl Into<String>, bad: bool, undo: bool) {
        self.toast = Some(Toast { words: words.into(), bad, undo, since: self.now });
        self.toast_a.target = 1.0;
    }

    // Search, keyboard shortcuts and "den open" can all target a page
    // outside the visible part of the navigation list.
    fn reveal_page(&self, page: Page) -> Task<Message> {
        let y = (place(page) - (self.size.height - 155.0) * 0.60).max(0.0);
        operation::scroll_to(NAV_SCROLL, operation::AbsoluteOffset { x: 0.0, y })
    }

    pub fn go(&mut self, page: Page) -> Task<Message> {
        if page == self.page {
            return Task::none();
        }
        self.now = Instant::now();
        (self.page, self.since, self.color) = (page, self.now, None);
        if page == Page::Animations { self.anim.restart(self.now); }
        self.preview = None;
        self.voice = (page == Page::Settings("hologram")).then(|| den_core::voice::found(&self.store));
        self.hover.clear();
        self.texts.clear();
        let load = match page {
            Page::Settings("fyzen") => beside(fyzen::detect, Message::FyzenFound),
            Page::Performance => Task::done(Message::Perform(performance::Message::Look)),
            Page::Rules => beside(den_core::rules::windows, |w| Message::Rules(rules::Message::Windows(w))),
            Page::Widgets => beside(things::look, |(t, s)| Message::Things(things::Message::Seen(t, s))),
            Page::Agents => beside(helpers::look, |(l, c)| Message::Helpers(helpers::Message::Seen(l, c))),
            Page::Walls => beside(walls::look, |s| Message::Walls(walls::Message::Screens(s))),
            Page::Login => beside(login::look, |l| Message::Login(login::Message::Seen(l))),
            Page::System(p) => system::look(p),
            Page::Extras(p) => extras::look(p),
            Page::Plugs | Page::Animations => beside(plugs::look, |(p, a)| Message::Plugs(plugs::Message::Seen(p, a))),
            _ => Task::none(),
        };
        Task::batch([operation::scroll_to(PAGE, operation::AbsoluteOffset { x: 0.0, y: 0.0 }), load])
    }

    /// After a change: keep it soon, or say what was wrong.
    pub fn changed(&mut self, result: Result<(), String>) {
        self.touched = Instant::now();
        self.read_motion();
        if let Err(e) = result {
            self.say(e, true, false);
        }
    }

    /// Wear what the settings say.
    fn follow(&mut self) -> Task<Message> {
        self.look = self.store.look();
        self.stamp = theme::stamp();
        if self.draft.is_none() && let Some(p) = packs::find(&self.packs, &self.look.theme) {
            self.dress(Skin::from(&Palette::from_colors(&p.colors)));
        }
        self.fetch()
    }

    fn step(&mut self, back: bool) -> Task<Message> {
        let done = if back { self.store.undo() } else { self.store.redo() };
        self.read_motion();
        self.touched = Instant::now();
        self.color = None;
        self.texts.clear();
        match done {
            Ok(name) => self.say(format!("{} {name}", if back { "Undone:" } else { "Redone:" }), false, false),
            Err(e) => self.say(e, true, false),
        }
        self.follow()
    }

    /// Read themes and settings again, and fetch pictures not seen yet.
    pub fn refresh(&mut self) -> Task<Message> {
        self.packs = packs::list();
        self.look = self.store.look();
        self.stamp = theme::stamp();
        if self.draft.is_none() {
            self.dress(Skin::from(&theme::palette()));
        }
        self.fetch()
    }

    pub fn fetch(&mut self) -> Task<Message> {
        let mut wanted: Vec<String> = self.packs.iter().filter(|p| !p.auto).map(|p| p.wallpaper.clone()).collect();
        wanted.extend(self.worn().into_iter().flat_map(|p| p.wallpapers.clone()));
        wanted.push(self.look.wallpaper.clone());
        wanted.extend(self.walls.found.iter().map(|f| f.small.clone()));
        wanted.extend(self.draft.iter().flat_map(|d| d.draft.wallpapers.iter().cloned()));
        let new: Vec<_> = wanted.into_iter().filter(|w| !w.is_empty() && self.asked.insert(w.clone())).collect();
        Task::batch(new.into_iter().map(|w| {
            let path = w.clone();
            beside(move || thumbs::load(path.as_ref()), move |r| Message::Thumb(w.clone(), r))
        }))
    }

    fn resting(&self) -> bool {
        let springs = self.orbit.iter().chain(&self.gauges).chain(&self.perf.load).chain(self.hover.values()).chain([&self.pill, &self.toast_a]);
        springs.into_iter().all(Spring::resting)
            && self.preview.is_none()
            && self.pulse.is_none()
            && self.search.as_ref().is_none_or(|s| self.now.saturating_duration_since(s.since) > Duration::from_millis(400))
            && self.motion.arrival(self.since, self.now, 14) >= 1.0
            && self.now.saturating_duration_since(self.wipe.1) > WIPE
            && self.doomed.as_ref().is_none_or(|d| self.now.saturating_duration_since(d.1) > Duration::from_millis(400))
    }

    fn subscription(&self) -> Subscription<Message> {
        let moving = if let Some(period) = self.motion.interval(self.focused, self.page) {
            time::every(period).map(Message::Tick)
        } else if self.motion.on && self.focused && !self.resting() {
            if self.motion.fps >= EVERY_FRAME { window::frames().map(Message::Tick) } else { time::every(self.motion.period()).map(Message::Tick) }
        } else if !self.store.is_saved() {
            time::every(Duration::from_millis(60)).map(Message::Tick)
        } else {
            Subscription::none()
        };
        let sample = if self.focused && self.page == Page::Home { time::every(SAMPLE).map(|_| Message::Sample) } else { Subscription::none() };
        let beat = if self.page == Page::Performance && self.focused { time::every(Duration::from_secs(1)).map(|_| Message::Perform(performance::Message::Look)) } else if let Page::System(p) = self.page && self.focused && !self.system.busy && let Some(every) = system::beat(p) { time::every(every).map(|_| Message::System(system::Message::Look)) } else if let Page::Extras(p) = self.page && self.focused && let Some(every) = extras::beat(p) { time::every(every).map(|_| Message::Extras(extras::Message::Look)) } else { Subscription::none() };
        Subscription::batch([event::listen_with(listen), moving, sample, beat, time::every(Duration::from_secs(1)).map(|_| Message::Check)])
    }

    fn tick(&mut self, now: Instant) {
        let dt = now.saturating_duration_since(self.now).as_secs_f32().min(1.0);
        if self.motion.on && self.focused { self.elapsed += dt * self.motion.speed; }
        self.now = now;
        let since = |t| now.saturating_duration_since(t);
        if self.preview.is_some_and(|p| p.position(now, self.motion) == (1.0, false)) {
            self.preview = None;
        }
        if self.pulse.as_ref().is_some_and(|(_, t)| since(*t) >= Duration::from_millis(2400)) {
            self.pulse = None;
        }
        if !self.store.is_saved() {
            if since(self.touched) > Duration::from_millis(160) {
                self.store.flush();
                self.written = now;
            } else if self.store.is_light() && since(self.written) > Duration::from_millis(110) {
                self.store.flush_light();
                self.written = now;
            }
        }
        // Large beside the profile, else a mascot beside the name.
        let (w, h) = (self.size.width, self.size.height);
        let to = if self.page == Page::Home {
            let room = w - NAV;
            let core = (h * 0.19).min(room * 0.145).clamp(70.0, 210.0);
            // Beside the text; the outer rings may leave the window.
            let free = (room - 640.0).max(0.0);
            [w - (free * 0.5).clamp(core * 1.05, core * 2.4), h * 0.5, core, 1.0]
        } else {
            [NAV - 50.0, 50.0, 17.0, 0.9]
        };
        for (s, t) in self.orbit.iter_mut().zip(to) {
            s.target = t;
        }
        self.pill.target = place(self.page);
        if self.toast.as_ref().is_some_and(|t| now.saturating_duration_since(t.since) > Duration::from_secs(5)) {
            self.toast_a.target = 0.0;
        }
        let springs = self.orbit.iter_mut().chain(&mut self.gauges).chain(&mut self.perf.load).chain(self.hover.values_mut()).chain([&mut self.pill, &mut self.toast_a]);
        springs.for_each(|s| if self.motion.on { s.step(dt) } else { s.finish() });
        if self.toast_a.target == 0.0 && self.toast_a.resting() {
            self.toast = None;
        }
    }

    fn update(&mut self, message: Message) -> Task<Message> {
        // No continuous ticks on a settled page. Start each new action at
        // the current time, even after minutes spent reading a page.
        if !matches!(message, Message::Tick(_)) && (!self.motion.on || self.resting()) {
            self.now = Instant::now();
        }
        let task = self.handle(message);
        if !self.motion.on { self.tick(Instant::now()); }
        task
    }

    fn handle(&mut self, message: Message) -> Task<Message> {
        match message {
            Message::Tick(now) => if self.motion.on { self.tick(now) },
            Message::Replay => {
                self.now = Instant::now();
                self.preview = Some(Preview::replay(self.preview, self.now, self.motion));
            }
            Message::Listen(event) => {
                self.store.flush();
                return beside(move || crate::tell_shell(&["sounds", "preview", event]), Message::Owned);
            }
            Message::Check => {
                if self.motion.on { self.tick(Instant::now()); }
                if self.keys.listening.is_some_and(|t| t.elapsed() > Duration::from_secs(10)) {
                    return self.update(Message::Keys(keys::Message::Cancel));
                }
                if self.store.is_stale() {
                    self.store.read_again();
                    self.read_motion();
                }
                if self.focused { self.follow_tuner(); }
                if self.voice.is_some() { self.voice = Some(den_core::voice::found(&self.store)); }
                if theme::stamp() != self.stamp || self.store.look() != self.look {
                    self.now = Instant::now();
                    return self.refresh();
                }
            }
            Message::Sample => {
                let watcher = self.watcher.clone();
                return beside(move || watcher.lock().unwrap().look(), Message::Sampled);
            }
            Message::Sampled(l) => {
                let first = self.live.is_none();
                for (s, v) in self.gauges.iter_mut().zip([l.cpu, l.memory, l.disk, l.battery.unwrap_or(0.0)]) {
                    s.target = v as f32;
                }
                if !first {
                    let push = |past: &mut Vec<f32>, v: f32| {
                        past.push(v);
                        past.drain(..past.len().saturating_sub(HISTORY));
                    };
                    push(&mut self.cpu_past, l.cpu as f32);
                    push(&mut self.net_past, l.traffic() as f32);
                }
                self.live = Some(l);
                self.sampled = Instant::now();
                if first {
                    return Task::done(Message::Sample); // rates need a second look
                }
            }
            Message::Facts(f) => self.facts = Some(f),
            Message::Thumb(path, Ok((w, h, data))) => {
                self.thumbs.insert(path, Handle::from_rgba(w, h, data));
            }
            Message::Thumb(_, Err(e)) => eprintln!("den: {e}"),
            Message::Opened(id, size) => {
                self.window = Some(id);
                self.size = size;
                self.now = Instant::now();
                self.since = self.now;
                self.orbit[0] = Spring::calm(size.width);
                self.orbit[1] = Spring::calm(size.height * 0.5);
                return Task::batch([self.fetch(), self.reveal_page(self.page)]);
            }
            Message::Resized(size) => {
                self.size = size;
                self.tick(Instant::now());
                return self.reveal_page(self.page);
            }
            Message::Focus(on) => {
                self.focused = on;
                self.now = Instant::now();
                if !on && self.keys.listening.is_some() {
                    return self.update(Message::Keys(keys::Message::Cancel));
                }
            }
            Message::Key(key, mods) => return self.key(key, mods),
            Message::Drag => return self.window.map_or_else(Task::none, window::drag),
            Message::Close => {
                self.hear(false);
                self.store.flush();
                den_core::kitty::settle();
                return iced::exit();
            }
            Message::Go(page) => return Task::batch([self.reveal_page(page), self.handle(Message::Select(page))]),
            Message::Select(page) => {
                if self.draft.take().is_some() {
                    self.dress(Skin::from(&theme::palette()));
                }
                return self.go(page);
            }
            Message::Hover(name, on) => self.hover.entry(name).or_insert(Spring::lively(0.0)).target = on as u8 as f32,
            Message::Own(what) => {
                self.store.flush();
                return beside(
                    move || {
                        let me = std::env::current_exe().map_err(|e| e.to_string())?;
                        let out = std::process::Command::new(me).args(what).output().map_err(|e| e.to_string())?;
                        if out.status.success() { Ok(()) } else { Err(String::from_utf8_lossy(&out.stderr).trim().to_owned()) }
                    },
                    Message::Owned,
                );
            }
            Message::Owned(r) => if let Err(e) = r { self.say(e, true, false) },
            Message::FyzenFound(status) => self.fyzen = status,
            Message::OpenFyzen(args) => {
                self.store.flush();
                if let Err(e) = self.fyzen.launch(args) {
                    self.say(e, true, false);
                    return beside(fyzen::detect, Message::FyzenFound);
                }
            }
            Message::Wear(name) => {
                let Some(p) = packs::find(&self.packs, &name) else { return Task::none() };
                let title = p.title.clone();
                let result = self.store.choose_theme(p, None);
                if result.is_ok() {
                    self.say(format!("Wearing {title}."), false, true);
                }
                self.changed(result);
                return self.follow();
            }
            Message::Wallpaper(path) => {
                let Some(p) = packs::find(&self.packs, &self.look.theme) else { return Task::none() };
                self.walls.on.clear();
                let result = self.store.choose_theme(p, Some(&path));
                self.changed(result);
                return self.follow();
            }
            Message::PickPicture => {
                let ask = || rfd::FileDialog::new().set_title("Choose a wallpaper").add_filter("Pictures and videos", &["png", "jpg", "jpeg", "webp", "gif", "mp4", "webm", "mkv"]).pick_file();
                return beside(ask, |p| Message::Picked(p.map(|p| p.display().to_string())));
            }
            Message::Picked(None) => {}
            Message::Picked(Some(path)) => return self.wear_wall(&path),
            Message::Undo => return self.step(true),
            Message::Redo => return self.step(false),
            Message::Set(id, v) => {
                self.texts.remove(&id);
                let result = self.put(&id, v);
                if id == "desktop:voice" { self.voice = Some(den_core::voice::found(&self.store)); }
                self.changed(result);
            }
            Message::Reset(id) => {
                self.texts.remove(&id);
                self.color = None;
                let result = if let Some((wid, key)) = id.strip_prefix("widget:").and_then(|r| r.split_once(':')) {
                    self.set_widget(wid, key, None)
                } else {
                    self.store.reset(&id)
                };
                self.changed(result);
            }
            Message::Draft(id, words) => {
                self.texts.insert(id, words);
            }
            Message::Commit(id) => {
                if let Some(words) = self.texts.remove(&id) {
                    let result = if self.store.setting(&id).is_some_and(|s| matches!(s.kind, den_core::settings::Kind::Number { .. })) {
                        words.trim().parse::<u32>().map_err(|_| "Enter a whole number of frames per second".to_owned())
                            .and_then(|n| self.put(&id, n.into()))
                    } else {
                        self.put(&id, words.into())
                    };
                    self.changed(result);
                }
            }
            Message::OpenColor(id) => {
                let now = self.value(&id).as_str().unwrap_or_default().to_owned();
                let open = self.color.as_ref().is_some_and(|c| c.id == id);
                let alpha = (now.len() == 9).then(|| u8::from_str_radix(&now[7..], 16).map_or(1.0, |a| a as f32 / 255.0));
                self.color = (!open).then(|| ColorEdit { id, at: fur_ui::hex(&now).into(), alpha });
            }
            Message::PickColor(at) => {
                if let Some(c) = &mut self.color {
                    c.at = at;
                }
                self.paint_setting();
            }
            Message::Alpha(a) => {
                if let Some(c) = &mut self.color {
                    c.alpha = Some(a as f32);
                }
                self.paint_setting();
            }
            Message::More(section) => {
                if !self.more.remove(section) {
                    self.more.insert(section);
                }
            }
            Message::Filter(words) => self.filter = words,
            Message::Search(true) if self.draft.is_none() => {
                self.now = Instant::now();
                self.search = Some(Search { words: String::new(), at: 0, hits: rows::hits(self, ""), since: self.now });
                return operation::focus("find");
            }
            Message::Search(_) => self.search = None,
            Message::Query(words) => {
                let hits = rows::hits(self, &words);
                if let Some(s) = &mut self.search {
                    (s.words, s.at, s.hits) = (words, 0, hits);
                }
            }
            Message::Jump(i) => {
                let Some(hit) = self.search.take().and_then(|s| s.hits.into_iter().nth(i)) else { return Task::none() };
                return self.jump(hit);
            }
            Message::Reach(y) => return operation::scroll_to(PAGE, operation::AbsoluteOffset { x: 0.0, y: (y - self.size.height * 0.38).max(0.0) }),
            Message::Anim(m) => return self.animate(m),
            Message::Perform(m) => self.perform(m),
            Message::Keys(m) => return self.shortcut(m),
            Message::Things(m) => return self.thing(m),
            Message::Helpers(m) => return self.helper(m),
            Message::Walls(m) => return self.wall(m),
            Message::Looks(m) => return self.looks(m),
            Message::Login(m) => return self.login(m),
            Message::Plugs(m) => return self.plugs(m),
            Message::System(m) => return self.system(m),
            Message::Extras(m) => return self.extras(m),
            Message::Rules(m) => match m {
                rules::Message::Windows(w) => self.rules.windows = w,
                rules::Message::Typed(t) => self.rules.typed = t,
                rules::Message::Edit(m) => {
                    if matches!(m, den_core::rules::Edit::Add { .. }) {
                        self.rules.typed.clear();
                    }
                    if let Some((name, all)) = den_core::rules::edit(self.store.rules(), &m) {
                        let result = self.store.set_rules(&name, &all);
                        self.changed(result);
                    }
                }
            },
            Message::Done(result) => {
                if let Err(e) = result {
                    self.say(e, true, false);
                }
                return self.refresh();
            }
            Message::Doom(name) => self.doomed = name.map(|n| (n, self.now)),
            Message::Delete => {
                let Some((name, _)) = self.doomed.take() else { return Task::none() };
                if name == self.look.theme {
                    self.say("Switch to another theme before deleting this one.", true, false);
                    return Task::none();
                }
                self.say("It's in the trash.", false, false);
                return beside(move || packs::delete(&folders(), &name), Message::Done);
            }
            Message::Hide => self.toast_a.target = 0.0,
            Message::Studio(m) => return self.studio(m),
        }
        Task::none()
    }

    fn studio(&mut self, message: studio::Message) -> Task<Message> {
        use studio::Message as S;
        match message {
            S::Open(name, copy) => {
                let base = packs::find(&self.packs, &name).or(self.packs.first());
                self.draft = base.map(|p| studio::Studio::new(p, copy));
                let go = self.go(Page::Studio);
                self.paint();
                return Task::batch([go, self.fetch(), operation::focus("title")]);
            }
            S::Fresh => {
                let base = self.look.theme.clone();
                let task = self.studio(S::Open(base, true));
                if let Some(d) = &mut self.draft {
                    d.draft.title.clear();
                    d.draft.logo.clear();
                    d.draft.wallpaper.clear();
                    d.draft.wallpapers.clear();
                    d.draft.mark.clear();
                }
                return task;
            }
            S::Prompt => {
                self.say("Prompt copied. Add your idea in your AI tool, then paste the JSON here.", false, false);
                return iced::clipboard::write(den_core::theme_file::PROMPT.into());
            }
            S::Paste => return iced::clipboard::read().map(|text| {
                let result = text.ok_or_else(|| "Copy the theme JSON first".to_string())
                    .and_then(|t| den_core::theme_file::from_text(&t));
                Message::Studio(S::Review(result.map(Box::new)))
            }),
            S::Import => {
                return beside(|| rfd::FileDialog::new().set_title("Preview a theme").add_filter("Mirai theme", &["json"]).pick_file()
                    .map(|path| den_core::theme_file::from_file(&path).map(Box::new)),
                    |result| result.map_or(Message::Picked(None), |r| Message::Studio(S::Review(r))));
            }
            S::Review(Err(e)) | S::Exported(Err(e)) | S::Extracted(Err(e)) => self.say(e, true, false),
            S::Review(Ok(draft)) => {
                self.draft = Some(studio::Studio::from_draft(*draft));
                self.paint();
                return Task::batch([self.go(Page::Studio), self.fetch()]);
            }
            S::Export => {
                let Some(pack) = self.worn().cloned() else { return Task::none() };
                return beside(move || rfd::FileDialog::new().set_title("Choose a parent folder for the theme").pick_folder()
                    .map(|parent| den_core::theme_file::export(&pack, &parent.join(&pack.name)).map(|path| path.display().to_string())),
                    |result| result.map_or(Message::Picked(None), |r| Message::Studio(S::Exported(r))));
            }
            S::Exported(Ok(path)) => self.say(format!("Exported to {path}"), false, false),
            S::PickLogo | S::AddPictures => {
                let logo = matches!(message, S::PickLogo);
                return beside(move || {
                    let dialog = rfd::FileDialog::new().add_filter("Pictures", &["png", "jpg", "jpeg", "webp"]);
                    if logo {
                        dialog.set_title("Choose a theme logo").pick_file().map(|p| S::Logo(p.display().to_string()))
                    } else {
                        dialog.set_title("Add wallpapers").pick_files().map(|files| S::Pictures(files.iter().map(|p| p.display().to_string()).collect()))
                    }
                }, |result| result.map_or(Message::Picked(None), Message::Studio));
            }
            S::Extract => {
                if let Some(d) = &self.draft {
                    let file = d.draft.wallpaper.clone();
                    return beside(move || crate::extract::from_file(file.as_ref()), |r| Message::Studio(S::Extracted(r)));
                }
            }
            S::Save => {
                let Some(d) = self.draft.as_ref().filter(|d| d.ready()) else { return Task::none() };
                let draft = d.to_save();
                match packs::save(&folders(), &draft) {
                    Err(e) => self.say(e, true, false),
                    Ok(name) => {
                        // A changed cover replaces a previous gallery selection.
                        // Keep personal files and independent monitor choices.
                        let reset = self.worn().is_some_and(|p| {
                            p.name == name && p.wallpapers.contains(&self.look.wallpaper)
                                && (p.wallpaper != draft.wallpaper || !draft.wallpapers.contains(&self.look.wallpaper))
                        });
                        self.draft = None;
                        self.packs = packs::list();
                        if reset {
                            let look = Look { wallpaper: String::new(), ..self.look.clone() };
                            let result = self.store.set_look(&draft.title, &look);
                            if result.is_err() {
                                self.changed(result);
                                return self.go(Page::Themes);
                            }
                        }
                        let go = self.go(Page::Themes);
                        // A changed picture may have kept its name.
                        self.asked.retain(|p| !p.contains(&format!("/{name}/")));
                        return Task::batch([go, self.update(Message::Wear(name))]);
                    }
                }
            }
            S::Cancel => return self.update(Message::Go(Page::Themes)),
            edit => {
                if let Some(d) = &mut self.draft {
                    let fetch = matches!(edit, S::Pictures(_));
                    d.edit(edit);
                    self.paint();
                    if fetch { return self.fetch() }
                }
            }
        }
        Task::none()
    }

    /// A setting, or `widget:ID:KEY`.
    fn put(&mut self, id: &str, v: Value) -> Result<(), String> {
        if let Some((name, key)) = id.strip_prefix("addon:").and_then(|r| r.split_once(':')) {
            return den_core::addons::set(&mut self.store, name, key, &v);
        }
        if let Some(key) = id.strip_prefix("screen:") {
            return self.screen_option(key, &v);
        }
        if let Some(key) = id.strip_prefix("login:") {
            return self.login_option(key, &v);
        }
        let Some((wid, key)) = id.strip_prefix("widget:").and_then(|r| r.split_once(':')) else { return self.store.set(id, v) };
        self.set_widget(wid, key, Some(v))
    }

    fn value(&self, id: &str) -> Value {
        let Some((wid, key)) = id.strip_prefix("widget:").and_then(|r| r.split_once(':')) else { return self.store.get(id) };
        self.store.widgets().iter().find(|w| w.id == wid).map_or(Value::Null, |w| den_core::settings::widgets::edit::value(w, &self.things.types, key))
    }

    fn helper(&mut self, m: helpers::Message) -> Task<Message> {
        use helpers::Message as H;
        let mut all = self.store.reactions().to_vec();
        let look = || beside(helpers::look, |(l, c)| Message::Helpers(H::Seen(l, c)));
        match m {
            H::Seen(log, connected) => (self.helpers.log, self.helpers.connected, self.helpers.busy) = (log, connected, false),
            H::Open(name) => self.helpers.open = if self.helpers.open == name { String::new() } else { name },
            H::Connect(on) => {
                self.helpers.busy = true;
                return beside(move || helpers::connect(on), |r| Message::Helpers(H::Connected(r)));
            }
            H::Connected(r) => {
                match r {
                    Ok(()) => self.say("Done. It counts for sessions you start from now on.", false, false),
                    Err(e) => self.say(e, true, false),
                }
                return look();
            }
            H::Mode(..) | H::Act(..) => {
                if let Some((name, p)) = helpers::edit(self.store.policy(), &m) {
                    let result = self.store.set_policy(&name, &p);
                    self.changed(result);
                }
            }
            H::On(on) => self.helpers.on = on,
            H::About(t) => self.helpers.about = t,
            H::Kind(i) => self.helpers.kind = i,
            H::Words(t) => self.helpers.words = t,
            H::Add => {
                let result = helpers::build(&self.helpers, den_core::events::Reaction::fresh_id(&all)).and_then(|r| {
                    let name = format!("Reaction: {}", r.name);
                    all.push(r);
                    self.store.set_reactions(&name, &all)
                });
                if result.is_ok() {
                    self.helpers.words.clear();
                    self.helpers.about.clear();
                }
                self.changed(result);
            }
            H::Switch(i) => {
                if let Some(r) = all.get_mut(i) {
                    r.off = !r.off;
                    let name = format!("Reaction: {}", r.name);
                    let result = self.store.set_reactions(&name, &all);
                    self.changed(result);
                }
            }
            H::Remove(i) => {
                if i < all.len() {
                    let name = format!("Removing: {}", all.remove(i).name);
                    let result = self.store.set_reactions(&name, &all);
                    self.say("Reaction removed.", false, true);
                    self.changed(result);
                }
            }
        }
        Task::none()
    }

    /// Pass the colour being picked to its setting.
    fn paint_setting(&mut self) {
        if let Some(c) = &self.color {
            let (id, v) = (c.id.clone(), rows::color_value(c.at.into(), c.alpha));
            let result = self.put(&id, v);
            self.changed(result);
        }
    }

    fn jump(&mut self, hit: rows::Hit) -> Task<Message> {
        match hit {
            rows::Hit::Page(page, _) => self.update(Message::Go(page)),
            rows::Hit::Theme(name) => self.update(Message::Wear(name)),
            rows::Hit::Setting(id) => {
                let Some(s) = self.store.setting(&id) else { return Task::none() };
                let (page, section, deep) = (s.page, s.section, s.deep);
                let to = match page {
                    "everything" => {
                        self.filter = id.trim_start_matches("hypr:").to_owned();
                        Page::Everything
                    }
                    "animations" => Page::Animations,
                    "performance" => Page::Performance,
                    "wallpapers" => Page::Walls,
                    "lock" => Page::Login,
                    "plugins" => Page::Plugs,
                    "backups" => Page::System(system::Part::Backups),
                    "gaming" => Page::Extras(extras::Part::Gaming),
                    "lights" => Page::Extras(extras::Part::Lights),
                    "sounds" => Page::Extras(extras::Part::Sounds),
                    "shots" => Page::Extras(extras::Part::Shots),
                    "themes" => Page::Themes,
                    page => Page::Settings(page),
                };
                if deep {
                    self.more.insert(section);
                }
                let go = Task::batch([self.reveal_page(to), self.go(to)]);
                let hidden = match section {
                    "Vortex" => Some("vortex"),
                    "Key sounds" => Some("keysounds"),
                    _ => None,
                };
                if let Some(p) = hidden && self.store.plugins().get(p) != Some(&true) {
                    self.say(format!("Enable {p} to change this setting."), false, false);
                    return go;
                }
                let id = if section == "Curves" {
                    let part = den_core::tuner::PARTS.iter().position(|(key, ..)| id.ends_with(key));
                    self.perform(performance::Message::Part(part));
                    "desktop:tunerCurve".to_owned()
                } else { id };
                self.pulse = Some((id.clone(), Instant::now()));
                let find = selector::find(selector::id(format!("row-{id}"))).then(|found| {
                    found.map_or_else(Task::none, |t| Task::done(Message::Reach(t.bounds().y)))
                });
                go.chain(find)
            }
        }
    }

    fn animate(&mut self, m: animations::Message) -> Task<Message> {
        use animations::Message as A;
        match m {
            A::Choose(leaf) => self.anim.chosen = leaf,
            A::Replay => self.anim.restart(self.now),
            A::Pause => self.anim.pause(self.now),
            A::Effect(style, open, close) => {
                let set: Vec<_> = [("open", open), ("close", close)].into_iter().filter(|(_, on)| *on).map(|(d, _)| (format!("hypr:plugin:vortex:{d}_style"), Value::from(style))).collect();
                let result = self.store.set_several("Window effect", &set);
                self.changed(result);
                self.anim.restart(self.now);
            }
            A::Edit(e) => {
                if let Some((name, all)) = den_core::curve::edited(den_core::curve::current(&self.store), self.anim.chosen, &e) {
                    let result = self.store.set_animations(&name, &all);
                    self.changed(result);
                }
            }
        }
        Task::none()
    }

    /// Listen to keys instead of Hyprland, or stop.
    fn hear(&mut self, on: bool) {
        if on || self.keys.listening.is_some() {
            if let Err(e) = den_core::keys::hush(on) { eprintln!("den: {e}"); }
        }
        self.keys.listening = on.then(Instant::now);
    }

    fn shortcut(&mut self, m: keys::Message) -> Task<Message> {
        use keys::Message as K;
        match m {
            K::Filter(words) => self.keys.filter = words,
            K::Record(target) => {
                self.keys.recording = Some((target, String::new()));
                self.hear(true);
            }
            K::Cancel => {
                self.hear(false);
                if self.keys.recording.take().is_none() {
                    self.keys.new = None;
                }
            }
            K::Keep => {
                self.hear(false);
                match self.keys.recording.take() {
                    Some((Some(i), pressed)) => {
                        let mut all = self.store.binds().to_vec();
                        let Some(name) = all.get(i).map(|b| b.name.clone()) else { return Task::none() };
                        den_core::keys::assign(&mut all, i, &pressed);
                        let result = self.store.set_binds(&name, &all);
                        self.changed(result);
                    }
                    Some((None, pressed)) => {
                        if let Some(d) = &mut self.keys.new {
                            d.keys = pressed;
                        }
                    }
                    None => {}
                }
            }
            K::Remove(i) => {
                let mut all = self.store.binds().to_vec();
                if i < all.len() {
                    let name = all.remove(i).name;
                    let result = self.store.set_binds(&name, &all);
                    if result.is_ok() {
                        self.say(format!("Removed \u{201C}{name}\u{201D}."), false, true);
                    }
                    self.changed(result);
                }
            }
            K::New => self.keys.new = Some(den_core::keys::Draft::default()),
            K::Add => {
                let Some(Ok(b)) = self.keys.new.as_ref().map(den_core::keys::Draft::bind) else { return Task::none() };
                let mut all = self.store.binds().to_vec();
                let (name, pressed) = (b.name.clone(), b.keys.clone());
                all.push(b);
                let last = all.len() - 1;
                den_core::keys::assign(&mut all, last, &pressed);
                let result = self.store.set_binds(&name, &all);
                if result.is_ok() {
                    self.keys.new = None;
                }
                self.changed(result);
            }
            m => keys::edit(&mut self.keys, m),
        }
        Task::none()
    }

    /// While a theme is being made, the window wears it.
    fn paint(&mut self) {
        if let Some(d) = &self.draft {
            let skin = Skin::from(&Palette::from_colors(&d.draft.colors));
            (self.from, self.to) = (skin, skin);
        }
    }

    fn key(&mut self, key: keyboard::Key, mods: keyboard::Modifiers) -> Task<Message> {
        use keyboard::{Key, key::Named};
        if self.keys.listening.is_some() {
            if key == Key::Named(Named::Escape) && mods.is_empty() {
                return self.update(Message::Keys(keys::Message::Cancel));
            }
            if let (Some(pressed), Some(r)) = (keys::spelled(&key, mods), &mut self.keys.recording) {
                r.1 = pressed;
                self.hear(false);
            }
            return Task::none();
        }
        if let Some(s) = &mut self.search {
            let last = s.hits.len().saturating_sub(1);
            match key.as_ref() {
                Key::Named(Named::ArrowDown) => s.at = if s.at >= last { 0 } else { s.at + 1 },
                Key::Named(Named::ArrowUp) => s.at = if s.at == 0 { last } else { s.at - 1 },
                Key::Named(Named::Escape) => self.search = None,
                Key::Character("k") if mods.command() => self.search = None,
                _ => {}
            }
            return Task::none();
        }
        match key.as_ref() {
            Key::Character("k" | "f") if mods.command() => return self.update(Message::Search(true)),
            Key::Named(Named::Escape) if self.keys.recording.is_some() || self.keys.new.is_some() => return self.update(Message::Keys(keys::Message::Cancel)),
            Key::Named(Named::Escape) if self.color.is_some() => self.color = None,
            Key::Named(Named::Tab) => return if mods.shift() { operation::focus_previous() } else { operation::focus_next() },
            Key::Named(Named::Escape) if self.doomed.is_some() => self.doomed = None,
            Key::Named(Named::Escape) if self.draft.is_some() => return self.update(Message::Go(Page::Themes)),
            Key::Character("1") if mods.command() => return self.update(Message::Go(Page::Home)),
            Key::Character("2") if mods.command() => return self.update(Message::Go(Page::Themes)),
            Key::Character("n") if mods.command() && self.draft.is_none() => return self.studio(studio::Message::Fresh),
            Key::Character("s") if mods.command() => return self.studio(studio::Message::Save),
            Key::Character("z" | "Z") if mods.command() && self.draft.is_none() => return self.step(!mods.shift()),
            Key::Character("y") if mods.command() && self.draft.is_none() => return self.step(false),
            _ => {}
        }
        Task::none()
    }

    fn scene(&self) -> Scene {
        let t = if self.motion.on { progress(self.wipe.1, self.now, WIPE) } else { 1.0 };
        let far = self.size.width.hypot(self.size.height) + 80.0;
        Scene {
            logo: self.draft.as_ref().map(|s| s.draft.logo.clone()).or_else(|| self.worn().map(|p| p.logo.clone())).unwrap_or_default(),
            time: self.seconds(),
            old: self.from,
            new: self.to,
            wipe: (self.wipe.0, if t < 1.0 { ease_in_out(t) * far } else { 1e6 }),
            edge: if t < 1.0 { 0.75 * (1.0 - t).sqrt() } else { 0.0 },
            orbit: Point::new(self.orbit[0].value, self.orbit[1].value),
            core: self.orbit[2].value,
            strength: self.orbit[3].value.clamp(0.0, 1.0),
            charge: self.gauges[0].value,
            energy: if t < 1.0 { (1.0 - t) * 0.9 } else { 0.0 },
        }
    }

    fn nav(&self) -> El<'_, Message> {
        let k = self.skin();
        let here = if self.page == Page::Studio { Page::Themes } else { self.page };
        let mut names = column![];
        for (group, items) in NAV_ITEMS {
            if !group.is_empty() {
                names = names.push(container(caps(group, fade(k.second, 0.8))).height(GROUP).padding(Padding { top: 12.0, left: 14.0, ..Padding::ZERO }));
            }
            for (page, symbol, name) in items {
                let on = here == *page;
                let line = row![container(text(*symbol).size(16).line_height(1.0).font(fur_ui::MONO)).width(20), text(*name).size(13).font(FONT)].spacing(11).align_y(Center);
                names = names.push(button(line).width(Fill).height(ITEM).padding([7, 14]).on_press(Message::Select(*page)).style(move |_, status| button::Style {
                    text_color: if on { k.accent } else if matches!(status, button::Status::Active) { k.dim } else { k.fg },
                    ..Default::default()
                }));
            }
        }
        // The lit pill slides behind the names.
        let pill = container(space()).width(Fill).height(ITEM).style(move |_| container::Style {
            background: Some(fade(k.accent, 0.11).into()),
            border: Border { color: fade(k.accent, 0.35), width: 1.0, radius: fur_ui::round(13.0).into() },
            shadow: iced::Shadow { color: fade(k.accent, 0.22), offset: iced::Vector::ZERO, blur_radius: 16.0 },
            ..Default::default()
        });
        let items = stack![names, container(pill).padding(Padding { top: self.pill.value.max(0.0), ..Padding::ZERO })];
        let free = self.draft.is_none();
        let tool = |symbol: &'static str, message: Message, on: bool, words: String| {
            iced::widget::tooltip(
                press(k, Tone::Quiet, symbol, "", (on && free).then_some(message)),
                container(label(words, 11.0, k.fg)).padding([6, 11]).panel(k, 10.0),
                iced::widget::tooltip::Position::Top,
            )
        };
        let (back, again) = (self.store.can_undo(), self.store.can_redo());
        let tools = row![
            tool(icon::SEARCH, Message::Search(true), true, "Search everything · Ctrl K".into()),
            tool(icon::UNDO, Message::Undo, back.is_some(), format!("Undo: {} · Ctrl Z", back.unwrap_or("nothing"))),
            tool(icon::REDO, Message::Redo, again.is_some(), format!("Redo: {} · Ctrl Shift Z", again.unwrap_or("nothing"))),
        ]
        .spacing(6);
        let head = mouse_area(container(column![fur_ui::widgets::thin("den", 30.0, k.fg), caps("Mirai Legacy", k.second)].spacing(2)).padding([4, 14]).width(Fill)).on_press(Message::Drag);
        container(column![head, gap(16), container(iced::widget::scrollable(items).id(NAV_SCROLL).direction(iced::widget::scrollable::Direction::Vertical(iced::widget::scrollable::Scrollbar::hidden()))).height(Fill), gap(8), container(tools).center_x(Fill)])
            .width(NAV)
            .height(Fill)
            .padding(Padding { top: 22.0, bottom: 14.0, left: 14.0, right: 14.0 })
            .style(move |_| container::Style { background: Some(fade(k.ink, 0.38).into()), ..Default::default() })
            .into()
    }

    fn finder<'a>(&'a self, s: &'a Search, k: Skin) -> El<'a, Message> {
        let field = text_input("Search settings, pages and themes", &s.words).id("find").on_input(Message::Query).on_submit(Message::Jump(s.at)).size(18).font(FONT).padding([12, 14]).style(input_style(k));
        let list = column(s.hits.iter().enumerate().map(|(i, h)| rows::hit(self, h, k, i == s.at, i))).spacing(2);
        let none = s.hits.is_empty().then(|| container(label("Nothing by that name.", 13.0, k.dim)).padding([12, 14]));
        column![field, gap(10), list, none].into()
    }

    fn view(&self) -> El<'_, Message> {
        crate::appearance::configure(&self.store);
        let k = self.skin();
        let page = match (self.page, &self.draft) {
            (Page::Studio, Some(d)) => studio::view(self, d),
            (Page::Home, _) => home::view(self),
            (Page::Settings(name), _) => rows::view(self, name),
            (Page::Animations, _) => animations::view(self),
            (Page::Performance, _) => performance::view(self),
            (Page::Keys, _) => keys::view(self),
            (Page::Rules, _) => rules::view(self),
            (Page::Widgets, _) => things::view(self),
            (Page::Walls, _) => walls::view(self),
            (Page::Login, _) => login::view(self),
            (Page::System(p), _) => system::view(self, p),
            (Page::Extras(p), _) => extras::view(self, p),
            (Page::Plugs, _) => plugs::view(self),
            (Page::Looks, _) => looks::view(self),
            (Page::Agents, _) => helpers::agents(self),
            (Page::Reactions, _) => helpers::reactions(self),
            (Page::Everything, _) => rows::everything(self),
            _ => themes::view(self),
        };
        let close = container(press(k, Tone::Quiet, icon::CLOSE, "", Some(Message::Close))).align_x(Right).width(Fill).padding(12);
        let mut layers = stack![
            self.scene().view(),
            row![self.nav(), container(space()).width(1).height(Fill).style(move |_| container::background(fade(k.line, 0.35))), page],
            close
        ];
        if let Some(t) = &self.toast {
            let a = self.toast_a.value.clamp(0.0, 1.0);
            let f = k.faded(a);
            let undo = t.undo.then(|| press(f, Tone::Main, "", "Undo", Some(Message::Undo)));
            let card = mouse_area(
                container(row![container(label(t.words.clone(), 13.0, if t.bad { f.danger } else { f.fg })).padding([9, 0]), undo].spacing(18).align_y(Center))
                    .padding(Padding { top: 6.0, bottom: 6.0, left: 22.0, right: if t.undo { 8.0 } else { 22.0 } })
                    .max_width(520)
                    .panel(f, 24.0),
            )
            .on_press(Message::Hide);
            layers = layers.push(container(card).align_right(Fill).align_bottom(Fill).padding(Padding { right: 26.0, bottom: 26.0 - (1.0 - a) * 24.0, ..Padding::ZERO }));
        }
        if let Some(s) = &self.search {
            let a = if self.motion.on { ease_out(progress(s.since, self.now, Duration::from_millis(260))) } else { 1.0 };
            return modal(k, a, layers.into(), self.finder(s, k.faded(a)), Message::Search(false));
        }
        if let Some((target, pressed)) = &self.keys.recording {
            return modal(k, 1.0, layers.into(), keys::recorder(self, k, *target, pressed), Message::Keys(keys::Message::Cancel));
        }
        if let Some(d) = &self.keys.new {
            return modal(k, 1.0, layers.into(), keys::maker(d, self.keys.group, k), Message::Keys(keys::Message::Cancel));
        }
        let Some((name, since)) = &self.doomed else { return layers.into() };
        let a = if self.motion.on { ease_out(progress(*since, self.now, Duration::from_millis(320))) } else { 1.0 };
        let f = k.faded(a);
        let title = packs::find(&self.packs, name).map_or(name.as_str(), |p| p.title.as_str());
        let ask = column![
            caps(&format!("Delete {title}?"), f.danger),
            gap(14),
            label("It goes to the trash together with its wallpapers.", 13.0, f.fg),
            gap(22),
            row![space().width(Fill), press(f, Tone::Quiet, "", "Keep it", Some(Message::Doom(None))), press(f, Tone::Danger, icon::TRASH, "Delete", Some(Message::Delete))].spacing(8)
        ];
        modal(k, a, layers.into(), ask.into(), Message::Doom(None))
    }
}

/// A new draft starts from these.
pub fn hsv_of(colors: &std::collections::BTreeMap<String, String>, key: &str) -> Hsv {
    fur_ui::hex(colors.get(key).map_or("", String::as_str)).into()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_pill_finds_every_page() {
        let mut seen: Vec<f32> = NAV_ITEMS.iter().flat_map(|(_, i)| i.iter()).map(|(p, ..)| place(*p)).collect();
        assert_eq!((place(Page::Studio), seen[0]), (place(Page::Themes), 0.0));
        seen.dedup();
        assert!(seen.len() == 38 && seen.is_sorted());
    }
}
