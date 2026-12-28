//! The pages for the computer itself.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, line, page};
use den_core::settings::{Kind, Setting};
use den_core::system::{self, Net, Plugged, Power, Screen, Sound, Thing, Update, Where, Wifi};
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press, slide, toggle};
use fur_ui::{FONT, Skin, fade};
use iced::mouse;
use iced::widget::canvas::{self, Action, Canvas, Frame, Path, Stroke, Text};
use iced::widget::{Column, column, container, row, space, text, text_input};
use iced::{Center, Fill, Point, Rectangle, Renderer, Size, Theme, Vector};
use serde_json::{Value, json};
use std::time::Duration;

type M = app::Message;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Part {
    Displays,
    Sound,
    Network,
    Power,
    Updates,
    Backups,
}

#[derive(Clone, Debug)]
pub enum Message {
    Look,
    Screens(Vec<Plugged>),
    Pick(usize),
    Moved(usize, i64, i64),
    Apply,
    Keep,
    /// Nobody said that the new screens can be seen.
    Late(u32),
    Sounds(Result<Vec<Sound>, String>),
    Volume(usize, f64),
    Mute(usize),
    Main(usize),
    Net(Net),
    Search,
    WifiPower(bool),
    Join(Wifi),
    Password(String),
    BluePower(bool),
    Pair(Thing),
    Done(Result<(), String>),
    Power(Power),
    Profile(String),
    Light(f64),
    Updates(Vec<Update>),
    Update,
    Backups(Vec<(String, u64)>),
    BackUp,
    BackedUp(Result<String, String>),
    Restore(String),
    Restored(Result<(), String>),
}

#[derive(Default)]
pub struct State {
    pub plugged: Vec<Plugged>,
    /// As they shall be.
    pub screens: Vec<Screen>,
    pub picked: usize,
    /// What to go back to, and which try it was.
    trial: Option<Value>,
    tries: u32,
    sounds: Vec<Sound>,
    net: Option<Net>,
    asked: String,
    password: String,
    power: Power,
    updates: Option<Vec<Update>>,
    backups: Vec<(String, u64)>,
    sure: String,
    pub busy: bool,
}

fn send(m: Message) -> M {
    M::System(m)
}

pub fn look(part: Part) -> iced::Task<M> {
    match part {
        Part::Displays => app::beside(system::plugged, |v| send(Message::Screens(v))),
        Part::Sound => app::beside(system::sounds, |v| send(Message::Sounds(v))),
        Part::Network => app::beside(|| system::net(false), |v| send(Message::Net(v))),
        Part::Power => app::beside(system::power, |v| send(Message::Power(v))),
        Part::Updates => app::beside(system::updates, |v| send(Message::Updates(v))),
        Part::Backups => app::beside(|| system::backups(&system::backup_dir()), |v| send(Message::Backups(v))),
    }
}

/// How often a page looks again by itself.
pub fn beat(part: Part) -> Option<Duration> {
    match part {
        Part::Sound => Some(Duration::from_millis(1500)),
        Part::Network => Some(Duration::from_secs(8)),
        Part::Power => Some(Duration::from_secs(4)),
        _ => None,
    }
}

fn card<'a>(k: Skin, inside: impl Into<El<'a, M>>) -> El<'a, M> {
    container(inside).padding([16, 22]).width(Fill).panel(k, 22.0).into()
}

fn small<'a>(t: impl Into<String>, k: Skin) -> El<'a, M> {
    text(t.into()).size(11).font(FONT).color(k.dim).into()
}

fn title<'a>(name: &'static str, k: Skin) -> El<'a, M> {
    container(caps(name, k.second)).padding([0, 18]).into()
}

pub fn view(den: &Den, part: Part) -> El<'_, M> {
    let (small_words, large) = match part {
        Part::Displays => ("Displays", "Where the windows are"),
        Part::Sound => ("Sound", "Turn it up"),
        Part::Network => ("Network", "Out into the world"),
        Part::Power => ("Power", "How hard it works"),
        Part::Updates => ("Updates", "Fresh from the forest"),
        Part::Backups => ("Backups", "A way back"),
    };
    let out = column![heading(den, small_words, large), gap(22)];
    page(den, match part {
        Part::Displays => displays(den, out),
        Part::Sound => sound(den, out),
        Part::Network => network(den, out),
        Part::Power => power(den, out),
        Part::Updates => updates(den, out),
        Part::Backups => backups(den, out),
    })
}

// Displays ---------------------------------------------------------------------

struct Plan {
    all: Vec<Screen>,
    picked: usize,
    skin: Skin,
}

#[derive(Default)]
struct Held {
    which: Option<usize>,
    from: Point,
    by: Vector,
}

impl Plan {
    /// Scale and shift from the desktop to the picture.
    fn fit(&self, size: Size) -> (f32, Vector) {
        let on = || self.all.iter().filter(|s| s.on);
        let far = |f: fn(&Screen) -> f64| on().map(f).fold(0.0, f64::max);
        let (w, h) = (far(|s| s.x as f64 + s.size().0).max(1.0) as f32, far(|s| s.y as f64 + s.size().1).max(1.0) as f32);
        let z = ((size.width - 90.0) / w).min((size.height - 70.0) / h);
        (z, Vector::new((size.width - w * z) * 0.5, (size.height - h * z) * 0.5))
    }

    fn place(&self, i: usize, size: Size) -> Rectangle {
        let ((z, d), s) = (self.fit(size), &self.all[i]);
        let (w, h) = s.size();
        Rectangle { x: s.x as f32 * z + d.x, y: s.y as f32 * z + d.y, width: w as f32 * z, height: h as f32 * z }
    }
}

impl canvas::Program<M> for Plan {
    type State = Held;

    fn update(&self, held: &mut Held, event: &iced::Event, bounds: Rectangle, cursor: mouse::Cursor) -> Option<Action<M>> {
        match event {
            iced::Event::Mouse(mouse::Event::ButtonPressed(mouse::Button::Left)) => {
                let at = cursor.position_in(bounds)?;
                let i = (0..self.all.len()).find(|i| self.all[*i].on && self.place(*i, bounds.size()).contains(at))?;
                *held = Held { which: Some(i), from: at, by: Vector::ZERO };
                Some(Action::publish(send(Message::Pick(i))).and_capture())
            }
            iced::Event::Mouse(mouse::Event::CursorMoved { .. }) if held.which.is_some() => {
                let at = cursor.position_from(bounds.position())?;
                held.by = at - held.from;
                Some(Action::request_redraw())
            }
            iced::Event::Mouse(mouse::Event::ButtonReleased(mouse::Button::Left)) => {
                let i = held.which.take()?;
                let (by, z) = (held.by, self.fit(bounds.size()).0);
                held.by = Vector::ZERO;
                if by.x.hypot(by.y) < 4.0 {
                    return None;
                }
                let s = &self.all[i];
                Some(Action::publish(send(Message::Moved(i, s.x + (by.x / z) as i64, s.y + (by.y / z) as i64))).and_capture())
            }
            _ => None,
        }
    }

    fn draw(&self, held: &Held, renderer: &Renderer, _: &Theme, bounds: Rectangle, _: mouse::Cursor) -> Vec<canvas::Geometry> {
        let mut f = Frame::new(renderer, bounds.size());
        let k = self.skin;
        for (i, s) in self.all.iter().enumerate().filter(|(_, s)| s.on) {
            let mut r = self.place(i, bounds.size());
            if held.which == Some(i) {
                (r.x, r.y) = (r.x + held.by.x, r.y + held.by.y);
            }
            let hot = i == self.picked;
            let shape = Path::rounded_rectangle(Point::new(r.x + 3.0, r.y + 3.0), Size::new(r.width - 6.0, r.height - 6.0), 9.0.into());
            f.fill(&shape, fade(if hot { k.accent } else { k.second }, if hot { 0.17 } else { 0.08 }));
            f.stroke(&shape, Stroke::default().with_color(fade(if hot { k.accent } else { k.dim }, 0.9)).with_width(if hot { 2.0 } else { 1.0 }));
            let mut say = |words: String, dy: f32, size: f32, color| f.fill_text(Text { content: words, position: Point::new(r.center_x(), r.center_y() + dy), color, size: size.into(), font: FONT, align_x: iced::alignment::Horizontal::Center.into(), align_y: iced::alignment::Vertical::Center, ..Text::default() });
            say(s.name.clone(), -9.0, 15.0, k.fg);
            say(if s.mirror.is_empty() { format!("{} × {}  {:.0} Hz", s.width, s.height, s.rate) } else { format!("same as {}", s.mirror) }, 11.0, 11.0, k.dim);
        }
        vec![f.into_geometry()]
    }

    fn mouse_interaction(&self, held: &Held, bounds: Rectangle, cursor: mouse::Cursor) -> mouse::Interaction {
        if held.which.is_some() { return mouse::Interaction::Grabbing }
        let over = cursor.position_in(bounds).is_some_and(|at| (0..self.all.len()).any(|i| self.all[i].on && self.place(i, bounds.size()).contains(at)));
        if over { mouse::Interaction::Grab } else { mouse::Interaction::default() }
    }
}

fn displays<'a>(den: &'a Den, mut out: Column<'a, M>) -> Column<'a, M> {
    let s = &den.system;
    let (a, k) = den.arriving(1);
    if s.screens.is_empty() {
        return out.push(small("Looking for screens…", k));
    }
    if s.trial.is_some() {
        out = out.push(arrive(k, a, card(k, row![column![label("Can you see this?", 15.0, k.fg), small("If you don't answer, the screens go back to how they were.", k)].spacing(4).width(Fill), press(k, Tone::Main, icon::CHECK, "Keep it", Some(send(Message::Keep))), press(k, Tone::Quiet, icon::UNDO, "Go back", Some(send(Message::Late(s.tries))))].spacing(8).align_y(Center)))).push(gap(12));
    }
    let plan = Canvas::new(Plan { all: s.screens.clone(), picked: s.picked, skin: k }).width(Fill).height(280);
    let changed = s.plugged.iter().map(|p| &p.now).ne(s.screens.iter()) && s.trial.is_none();
    let foot = row![container(small("Drag them to how they stand on your desk.", k)).width(Fill), press(k, Tone::Quiet, icon::RESET, "Reset", changed.then_some(send(Message::Look))), press(k, if changed { Tone::Main } else { Tone::Quiet }, icon::CHECK, "Try it", changed.then_some(send(Message::Apply)))].spacing(6).align_y(Center);
    out = out.push(arrive(k, a, card(k, column![plan, foot]))).push(gap(18));
    let Some((one, about)) = s.screens.get(s.picked).zip(s.plugged.get(s.picked)) else { return out };
    let mut names = row![].spacing(2);
    for (i, p) in s.plugged.iter().enumerate() {
        names = names.push(press(k, if i == s.picked { Tone::Main } else { Tone::Quiet }, "", &p.now.name, Some(send(Message::Pick(i)))));
    }
    let choice = |of: Vec<(Value, String)>| Kind::Choice { of };
    let mut sizes: Vec<(u32, u32)> = about.modes.iter().map(|m| (m.0, m.1)).collect();
    sizes.dedup();
    let mut rates: Vec<f64> = about.modes.iter().filter(|m| (m.0, m.1) == (one.width, one.height)).map(|m| m.2).collect();
    rates.dedup_by(|a, b| (*a - *b).abs() < 0.6);
    let others: Vec<(Value, String)> = std::iter::once((json!(""), "Itself".to_owned())).chain(s.screens.iter().filter(|o| o.name != one.name && o.on).map(|o| (json!(o.name), o.name.clone()))).collect();
    let alone = s.screens.iter().filter(|o| o.on).count() == 1 && one.on;
    let mut rows = vec![];
    if !alone {
        rows.push(("on", "Use this screen", Kind::Switch, json!(one.on)));
    }
    if one.on {
        let rate = rates.iter().copied().min_by(|a, b| (a - one.rate).abs().total_cmp(&(b - one.rate).abs())).unwrap_or(one.rate);
        rows.push(("size", "Size", choice(sizes.iter().take(8).map(|(w, h)| (json!(format!("{w}x{h}")), format!("{w} × {h}"))).collect()), json!(format!("{}x{}", one.width, one.height))));
        rows.push(("rate", "Refreshes", choice(rates.iter().map(|r| (json!(r), format!("{r:.0} Hz"))).collect()), json!(rate)));
        rows.push(("scale", "Everything larger", choice([1.0, 1.25, 1.5, 1.75, 2.0].iter().map(|v| (json!(v), format!("{:.0} %", v * 100.0))).collect()), json!(one.scale)));
        rows.push(("turn", "Turned", choice(["No", "Left", "Upside down", "Right"].iter().enumerate().map(|(i, n)| (json!(i), (*n).to_owned())).collect()), json!(one.turn)));
        rows.push(("vrr", "Follow the game's speed", Kind::Switch, json!(one.vrr)));
        if others.len() > 1 {
            rows.push(("mirror", "Shows", choice(others), json!(one.mirror)));
        }
    }
    let rows = column(rows.into_iter().map(|(key, name, kind, v)| line(den, &Setting { id: format!("screen:{key}"), page: "", section: "", title: name.into(), help: String::new(), kind, deep: false, words: "" }, v, false, k)));
    out.push(arrive(k, a, card(k, column![row![names, space().width(Fill), small(about.title.clone(), k)].align_y(Center), gap(8), rows])))
}

// Sound --------------------------------------------------------------------------

fn sound<'a>(den: &'a Den, mut out: Column<'a, M>) -> Column<'a, M> {
    for (n, (kind, name)) in [(Where::Out, "Speakers and headphones"), (Where::In, "Microphones"), (Where::App, "Programs")].into_iter().enumerate() {
        let (a, k) = den.arriving(1 + n * 2);
        let here: Vec<(usize, &Sound)> = den.system.sounds.iter().enumerate().filter(|(_, s)| s.kind == kind).collect();
        let mut inside = column![].spacing(14);
        if here.is_empty() {
            inside = inside.push(small(if kind == Where::App { "Nothing makes a sound." } else { "There are none." }, k));
        }
        for (i, s) in here {
            let main = (kind != Where::App).then(|| press(k, if s.main { Tone::Main } else { Tone::Quiet }, if s.main { icon::CHECK } else { "" }, if s.main { "In use" } else { "Use" }, (!s.main).then_some(send(Message::Main(i)))));
            inside = inside.push(row![
                press(k, if s.mute { Tone::Danger } else { Tone::Quiet }, if s.mute { "\u{F075F}" } else if kind == Where::In { "\u{F036C}" } else { "\u{F057E}" }, "", Some(send(Message::Mute(i)))),
                container(label(s.title.clone(), 13.0, if s.mute { k.dim } else { k.fg })).width(Fill),
                container(slide(k, (0.0, 150.0, 1.0), s.volume, move |v| send(Message::Volume(i, v)))).width(210),
                container(label(format!("{:.0}%", s.volume), 12.0, if s.volume > 100.0 { k.accent } else { k.dim })).width(48).align_x(iced::Right),
            ].push(main.map(|m| container(m).width(110).align_x(iced::Right))).spacing(12).align_y(Center));
        }
        out = out.push(arrive(k, a, column![title(name, k), gap(9), card(k, inside)])).push(gap(18));
    }
    out
}

// Network ------------------------------------------------------------------------

fn network<'a>(den: &'a Den, mut out: Column<'a, M>) -> Column<'a, M> {
    let s = &den.system;
    let (a, k) = den.arriving(1);
    let Some(net) = &s.net else { return out.push(small("Listening…", k)) };
    let search = press(k, Tone::Quiet, icon::SEARCH, if s.busy { "One moment…" } else { "Search again" }, (!s.busy).then_some(send(Message::Search)));
    let mut wifi = column![row![label("Wi-Fi", 15.0, k.fg), space().width(Fill), search, toggle(k, net.wifi, (!s.busy).then_some(send(Message::WifiPower(!net.wifi))))].spacing(12).align_y(Center)].spacing(8);
    for (name, state) in &net.wires {
        wifi = wifi.push(small(format!("Cable {name}: {state}"), k));
    }
    for w in net.near.iter().take(14) {
        let bars = ["\u{F092F}", "\u{F091F}", "\u{F0922}", "\u{F0925}", "\u{F0928}"][(usize::from(w.signal) + 12) / 25];
        let act = if w.on { "Disconnect" } else { "Connect" };
        wifi = wifi.push(row![label(bars, 17.0, if w.on { k.accent } else { k.second }), container(label(w.name.clone(), 13.0, if w.on { k.accent } else { k.fg })).width(Fill), small(if w.known { "known" } else if w.locked { "needs a password" } else { "open" }, k), press(k, Tone::Quiet, "", act, (!s.busy).then_some(send(Message::Join(w.clone()))))].spacing(14).align_y(Center));
        if s.asked == w.name && !w.on {
            wifi = wifi.push(row![text_input("password", &s.password).secure(true).on_input(|t| send(Message::Password(t))).on_submit(send(Message::Join(w.clone()))).size(13).font(FONT).padding([8, 12]).style(input_style(k)), press(k, Tone::Main, icon::CHECK, "Join", (s.password.len() >= 8 && !s.busy).then_some(send(Message::Join(w.clone()))))].spacing(8).align_y(Center));
        }
    }
    out = out.push(arrive(k, a, card(k, wifi))).push(gap(18));
    let (a, k) = den.arriving(3);
    let mut blue = column![row![label("Bluetooth", 15.0, k.fg), space().width(Fill), toggle(k, net.blue, (!s.busy).then_some(send(Message::BluePower(!net.blue))))].align_y(Center)].spacing(8);
    for t in &net.things {
        let about = match (t.battery, t.paired) { (Some(b), _) => format!("battery {b}%"), (_, true) => "known".into(), _ => "new".into() };
        blue = blue.push(row![container(label(t.name.clone(), 13.0, if t.on { k.accent } else { k.fg })).width(Fill), small(about, k), press(k, Tone::Quiet, "", if t.on { "Disconnect" } else if t.paired { "Connect" } else { "Pair" }, (!s.busy).then_some(send(Message::Pair(t.clone()))))].spacing(14).align_y(Center));
    }
    if net.blue && net.things.is_empty() {
        blue = blue.push(small("Nothing yet. Make the device visible, then search again.", k));
    }
    out.push(arrive(k, a, card(k, blue)))
}

// Power ----------------------------------------------------------------------------

fn power<'a>(den: &'a Den, mut out: Column<'a, M>) -> Column<'a, M> {
    let p = &den.system.power;
    let (a, k) = den.arriving(1);
    let mut inside = column![].spacing(16);
    if !p.profiles.is_empty() {
        let pills = row(p.profiles.iter().map(|n| press(k, if *n == p.profile { Tone::Main } else { Tone::Quiet }, "", match n.as_str() { "power-saver" => "Save", "balanced" => "Balanced", _ => "Fast" }, Some(send(Message::Profile(n.clone()))))));
        inside = inside.push(row![container(label("How it runs", 14.0, k.fg)).width(Fill), pills].align_y(Center));
    }
    if let Some(l) = p.light {
        inside = inside.push(row![container(label("Laptop screen brightness", 14.0, k.fg)).width(Fill), container(slide(k, (1.0, 100.0, 1.0), l, |v| send(Message::Light(v)))).width(210), container(label(format!("{l:.0}%"), 12.0, k.dim)).width(48).align_x(iced::Right)].spacing(12).align_y(Center));
    }
    out = out.push(arrive(k, a, card(k, inside))).push(gap(18));
    if let Some(b) = &p.battery {
        let (a, k) = den.arriving(3);
        let state = match b.state.as_str() { "Discharging" => "in use", "Charging" => "charging", "Full" => "full", _ => "plugged in" };
        let mut facts = vec![(format!("{:.0}%", b.charge), state.to_owned())];
        if let Some(h) = b.hours.filter(|h| *h < 48.0) {
            facts.push((format!("{}:{:02}", h as u32, (h.fract() * 60.0) as u32), if b.state == "Charging" { "until full" } else { "left" }.into()));
        }
        if b.watts > 0.1 { facts.push((format!("{:.1} W", b.watts), "right now".into())) }
        if let Some(h) = b.health { facts.push((format!("{h:.0}%"), "of what it held when new".into())) }
        if b.cycles > 0 { facts.push((b.cycles.to_string(), "times charged".into())) }
        out = out.push(arrive(k, a, column![title("Battery", k), gap(9), card(k, row(facts.into_iter().map(|(n, w)| column![fur_ui::widgets::thin(n, 26.0, k.fg), small(w, k)].spacing(4).into())).spacing(38).wrap().vertical_spacing(14))])).push(gap(18));
    }
    let (a, k) = den.arriving(5);
    out.push(arrive(k, a, card(k, row![container(small("When the screens turn off, lock and sleep is set under Login & lock.", k)).width(Fill), press(k, Tone::Quiet, "", "Go there", Some(M::Go(app::Page::Login)))].align_y(Center))))
}

// Updates and backups ----------------------------------------------------------------

fn updates<'a>(den: &'a Den, out: Column<'a, M>) -> Column<'a, M> {
    let (a, k) = den.arriving(1);
    let Some(all) = &den.system.updates else { return out.push(small("Asking what is new. This takes some seconds…", k)) };
    let words = if all.is_empty() { "Everything is up to date.".to_owned() } else { format!("{} updates{}", all.len(), if system::wants_restart(all) { "; restart the computer after them" } else { "" }) };
    let head = row![container(label(words, 15.0, k.fg)).width(Fill), press(k, Tone::Quiet, icon::SEARCH, "Look again", Some(send(Message::Look))), press(k, Tone::Main, icon::DOWN, "Update", (!all.is_empty()).then_some(send(Message::Update)))].spacing(6).align_y(Center);
    let mut list = column![head, gap(4), small("Opens a terminal, where you see what happens and give your password. Your desktop's settings are backed up first.", k)];
    if !all.is_empty() { list = list.push(gap(14)) }
    for u in all {
        list = list.push(row![container(label(u.name.clone(), 13.0, k.fg)).width(Fill), small(if u.from.is_empty() { u.to.clone() } else { format!("{} → {}", u.from, u.to) }, k), container(small(u.source, k)).width(60).align_x(iced::Right)].spacing(14).padding([4, 0]));
    }
    out.push(arrive(k, a, card(k, list)))
}

fn backups<'a>(den: &'a Den, mut out: Column<'a, M>) -> Column<'a, M> {
    let s = &den.system;
    let (a, k) = den.arriving(1);
    let daily = Setting { id: "desktop:dailyBackup".into(), page: "", section: "", title: "One every day".into(), help: "The last 20 are kept".into(), kind: Kind::Switch, deep: false, words: "" };
    let words = "Everything Den, Hyprland and the shell know about your desktop, with your themes, widgets and looks. Not your files, and not Lupus Guard's codes.";
    out = out.push(arrive(k, a, card(k, column![small(words, k), gap(8), line(den, &daily, den.store.get("desktop:dailyBackup"), false, k), row![container(small(system::backup_dir().display().to_string(), k)).width(Fill), press(k, Tone::Main, icon::PLUS, "Back up now", (!s.busy).then_some(send(Message::BackUp)))].align_y(Center)]))).push(gap(16));
    for (i, (name, size)) in s.backups.iter().enumerate() {
        let (a, k) = den.arriving(2 + i.min(8));
        let sure = s.sure == *name;
        let act = press(k, if sure { Tone::Danger } else { Tone::Quiet }, icon::UNDO, if sure { "Yes, put it back" } else { "Put it back" }, (!s.busy).then_some(send(Message::Restore(name.clone()))));
        out = out.push(arrive(k, a, card(k, row![column![label(name.clone(), 13.0, k.fg), small(format!("{:.1} MB", *size as f64 / 1e6), k)].spacing(4).width(Fill), act].align_y(Center)))).push(gap(8));
    }
    out
}

impl Den {
    pub fn system(&mut self, m: Message) -> iced::Task<M> {
        let s = &mut self.system;
        let part = if let app::Page::System(p) = self.page { p } else { Part::Displays };
        let run = |s: &mut State, work: Box<dyn FnOnce() -> Result<(), String> + Send>| {
            s.busy = true;
            app::beside(work, |r| send(Message::Done(r)))
        };
        match m {
            Message::Look => {
                s.updates = None;
                return look(part);
            }
            Message::Screens(all) => {
                s.screens = all.iter().map(|p| p.now.clone()).collect();
                s.picked = s.picked.min(all.len().saturating_sub(1));
                s.plugged = all;
            }
            Message::Pick(i) => s.picked = i,
            Message::Moved(i, x, y) => {
                if let Some(one) = s.screens.get_mut(i) {
                    (one.x, one.y) = (x, y);
                    system::settle(&mut s.screens, i);
                }
            }
            Message::Apply => {
                let before = serde_json::to_value(self.store.screens()).unwrap_or_default();
                let old: Vec<Screen> = s.plugged.iter().map(|p| p.now.clone()).collect();
                s.trial = Some(if before.is_null() || before == json!([]) { serde_json::to_value(old).unwrap_or_default() } else { before });
                s.tries += 1;
                let (n, new) = (s.tries, s.screens.clone());
                let result = self.store.set_screens(&new);
                let ok = result.is_ok();
                self.changed(result);
                if !ok {
                    self.system.trial = None;
                    return look(Part::Displays);
                }
                return app::beside(|| std::thread::sleep(Duration::from_secs(15)), move |()| send(Message::Late(n)));
            }
            Message::Keep => {
                s.trial = None;
                return look(Part::Displays);
            }
            Message::Late(n) => {
                if n == s.tries && let Some(old) = s.trial.take() {
                    let result = serde_json::from_value::<Vec<Screen>>(old).map_err(|e| e.to_string()).and_then(|o| self.store.set_screens(&o));
                    self.changed(result);
                    return app::beside(|| { std::thread::sleep(Duration::from_millis(700)); system::plugged() }, |v| send(Message::Screens(v)));
                }
            }
            Message::Sounds(Ok(all)) => s.sounds = all,
            Message::Volume(i, v) => {
                if let Some(one) = s.sounds.get_mut(i) {
                    one.volume = v;
                    let result = system::set_volume(one, v);
                    self.complain(result);
                }
            }
            Message::Mute(i) => {
                if let Some(one) = s.sounds.get_mut(i) {
                    one.mute = !one.mute;
                    let result = system::set_mute(one, one.mute);
                    self.complain(result);
                }
            }
            Message::Main(i) => {
                if let Some(one) = s.sounds.get(i) {
                    let result = system::set_main(one);
                    self.complain(result);
                    return look(Part::Sound);
                }
            }
            Message::Net(n) => (s.net, s.busy) = (Some(n), false),
            Message::Search => {
                s.busy = true;
                return app::beside(|| system::net(true), |n| send(Message::Net(n)));
            }
            Message::WifiPower(on) => return run(s, Box::new(move || system::wifi_power(on))),
            Message::Join(w) => {
                if w.locked && !w.known && !w.on && s.password.is_empty() {
                    s.asked = w.name;
                    return iced::Task::none();
                }
                let password = std::mem::take(&mut s.password);
                s.asked.clear();
                return run(s, Box::new(move || system::wifi_join(&w, &password)));
            }
            Message::Password(t) => s.password = t,
            Message::BluePower(on) => return run(s, Box::new(move || system::blue_power(on))),
            Message::Pair(t) => return run(s, Box::new(move || system::blue_join(&t))),
            Message::Done(r) => {
                s.busy = false;
                self.complain(r);
                return look(part);
            }
            Message::Power(p) => s.power = p,
            Message::Profile(p) => {
                s.power.profile.clone_from(&p);
                let result = system::set_profile(&p);
                self.complain(result);
            }
            Message::Light(v) => {
                s.power.light = Some(v);
                let result = system::set_light(v);
                self.complain(result);
            }
            Message::Updates(all) => s.updates = Some(all),
            Message::Update => {
                let result = system::back_up(&den_core::config_dir(), &system::backup_dir(), "before-update").and_then(|_| {
                    let terminal = self.store.get("desktop:terminal").as_str().unwrap_or("kitty").to_owned();
                    let work = "if command -v yay >/dev/null; then yay -Syu; else sudo pacman -Syu; fi; command -v flatpak >/dev/null && flatpak update; echo; read -rp 'Done. Press Enter to close.'";
                    std::process::Command::new(&terminal).args(["-e", "bash", "-c", work]).spawn().map(|_| ()).map_err(|e| format!("{terminal}: {e}"))
                });
                self.complain(result);
            }
            Message::Backups(all) => (s.backups, s.busy) = (all, false),
            Message::BackUp => {
                s.busy = true;
                return app::beside(|| system::back_up(&den_core::config_dir(), &system::backup_dir(), "mine"), |r| send(Message::BackedUp(r)));
            }
            Message::BackedUp(r) => {
                match r {
                    Ok(name) => self.say(format!("Saved as {name}."), false, false),
                    Err(e) => self.say(e, true, false),
                }
                return look(Part::Backups);
            }
            Message::Restore(name) => {
                if s.sure != name {
                    s.sure = name;
                    return iced::Task::none();
                }
                (s.busy, s.sure) = (true, String::new());
                self.store.flush();
                return app::beside(move || system::restore(&den_core::config_dir(), &system::backup_dir(), &name), |r| send(Message::Restored(r)));
            }
            Message::Restored(r) => {
                match r {
                    Ok(()) => {
                        self.store = den_core::settings::Store::open();
                        let _ = den_core::hypr::request("reload");
                        let _ = crate::restart_shell();
                        self.say("Your desktop is back as it was then. What was there a moment ago is a backup too.", false, false);
                    }
                    Err(e) => self.say(e, true, false),
                }
                return look(Part::Backups);
            }
            Message::Sounds(Err(e)) => self.say(e, true, false),
        }
        iced::Task::none()
    }

    fn complain(&mut self, r: Result<(), String>) {
        if let Err(e) = r {
            self.say(e, true, false);
        }
    }

    /// One thing about the picked screen. Only the plan changes.
    pub fn screen_option(&mut self, key: &str, v: &Value) -> Result<(), String> {
        let s = &mut self.system;
        let i = s.picked;
        let modes = s.plugged.get(i).map(|p| p.modes.clone()).unwrap_or_default();
        let one = s.screens.get_mut(i).ok_or("there is no such screen")?;
        match key {
            "on" => one.on = v == true,
            "size" => {
                let (w, h) = v.as_str().and_then(|t| t.split_once('x')).and_then(|(w, h)| Some((w.parse().ok()?, h.parse().ok()?))).ok_or("that is not a size")?;
                (one.width, one.height) = (w, h);
                one.rate = modes.iter().filter(|m| (m.0, m.1) == (w, h)).map(|m| m.2).fold(0.0, f64::max);
            }
            "rate" => one.rate = v.as_f64().unwrap_or(one.rate),
            "scale" => one.scale = v.as_f64().unwrap_or(1.0),
            "turn" => one.turn = v.as_u64().unwrap_or(0) as u8,
            "vrr" => one.vrr = v == true,
            "mirror" => one.mirror = v.as_str().unwrap_or_default().into(),
            _ => return Err("there is no such option".into()),
        }
        system::settle(&mut s.screens, i);
        Ok(())
    }
}
