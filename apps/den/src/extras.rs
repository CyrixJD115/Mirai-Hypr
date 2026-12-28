//! Games, dictation, lights, the phone and key sounds.

mod games;

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page, sections};
use den_core::extras::{self, MODELS, Phone, Ring, Voice};
use den_core::settings::desk::{Act, Bind, normal};
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, label, press, toggle};
use fur_ui::{FONT, Skin};
use iced::widget::{Column, column, container, row, text};
use iced::{Center, Fill, Task};

type M = app::Message;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Part {
    Shots,
    Gaming,
    Voice,
    Lights,
    Phone,
    Sounds,
}

#[derive(Clone, Debug)]
pub enum Message {
    Look,
    Gaming(Box<den_core::gaming::Status>),
    Voice(Voice),
    VoiceOn(bool),
    Model(String),
    Language(&'static str),
    Shortcut(&'static str, &'static str, &'static str),
    Phones(Result<Vec<Phone>, String>),
    Phone(String, Ring),
    File(String),
    FindLights,
    Lights(Result<Vec<String>, String>),
    Glow,
    Cooling,
    Thermal(fur_ui::fan::Edit),
    Packages,
    Checked(Result<Vec<den_core::gaming::packages::Package>, String>),
    Line,
    Overlay,
    Done(Result<String, String>),
}

#[derive(Default)]
pub struct State {
    voice: Option<Voice>,
    phones: Option<Vec<Phone>>,
    lights: Option<Vec<String>>,
    games: games::State,
    /// What takes a while, in words.
    busy: String,
}

fn send(m: Message) -> M {
    M::Extras(m)
}

pub fn look(part: Part) -> Task<M> {
    match part {
        Part::Gaming => app::beside(den_core::gaming::status, |now| send(Message::Gaming(Box::new(now)))),
        Part::Voice => app::beside(extras::voice, |v| send(Message::Voice(v))),
        Part::Phone if extras::has("kdeconnect-cli") => app::beside(extras::phones, |p| send(Message::Phones(p))),
        _ => Task::none(),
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

/// A name, words under it, and something to press.
fn item<'a>(k: Skin, name: impl Into<String>, words: impl Into<String>, right: impl Into<El<'a, M>>) -> El<'a, M> {
    row![column![label(name.into(), 14.0, k.fg), small(words, k)].spacing(3).width(Fill), right.into()].spacing(16).align_y(Center).into()
}

fn missing<'a>(k: Skin, what: &'static str, package: &'static str) -> El<'a, M> {
    card(k, small(format!("{what} is not installed. In a terminal: sudo pacman -S {package}"), k))
}

/// The keys that run a command, or a button that gives it some.
fn shortcut<'a>(den: &Den, k: Skin, name: &'static str, command: &'static str, keys: &'static str) -> El<'a, M> {
    match den.store.binds().iter().find(|b| matches!(&b.act, Act::Run { command: c } if c == command)) {
        Some(b) => item(k, name, "Change it under Shortcuts", press(k, Tone::Quiet, "", &b.keys, Some(M::Go(app::Page::Keys)))),
        None => item(k, name, format!("It has no shortcut yet. {keys} is free to use or change."), press(k, Tone::Main, icon::PLUS, "Add it", Some(send(Message::Shortcut(name, command, keys))))),
    }
}

pub fn view(den: &Den, part: Part) -> El<'_, M> {
    let (name, large) = match part {
        Part::Shots => ("Screenshots", "Leave a mark"),
        Part::Gaming => ("Gaming", "Power, cooling and FPS"),
        Part::Voice => ("Dictation", "Say it"),
        Part::Lights => ("Lights", "Glow along"),
        Part::Phone => ("Phone", "The other screen"),
        Part::Sounds => ("Sounds", "Effects and ambience"),
    };
    let out = column![heading(den, name, large), gap(22)].spacing(0);
    page(den, match part {
        Part::Shots => shots(den, out),
        Part::Gaming => games::view(den, out),
        Part::Voice => voice(den, out),
        Part::Lights => lights(den, out),
        Part::Phone => phone(den, out),
        Part::Sounds => sounds(den, out),
    })
}

fn shots<'a>(den: &'a Den, out: Column<'a, M>) -> Column<'a, M> {
    let (a, k) = den.arriving(1);
    let (b, j) = den.arriving(3);
    let ways = column![
        shortcut(den, k, "Choose an area or window", "pawprint", "SUPER + Print"),
        shortcut(den, k, "The active window", "pawprint window", "ALT + Print"),
        shortcut(den, k, "The whole screen", "pawprint screen", "CTRL + Print"),
        shortcut(den, k, "Copy the words in an area", "pawprint words", "SUPER + SHIFT + T"),
    ].spacing(15);
    out.push(arrive(k, a, column![title("Pawprint", k), gap(9), card(k, ways)])).push(gap(18)).push(sections(den, "shots", 2)).push(gap(18))
        .push(arrive(k, b, card(j, column![
            small("Arrows, boxes, a pen, text and numbers; hide what others shall not read; cut, and put it in a frame of the theme's colours. Keys 1 to 8 choose a tool, Enter copies.", j),
            small("Print alone still copies an area at once, without the editor. Saved pictures are in ~/Pictures/Screenshots.", j),
        ].spacing(8))))
}

fn voice<'a>(den: &'a Den, mut out: Column<'a, M>) -> Column<'a, M> {
    let s = &den.extras;
    let (a, k) = den.arriving(1);
    let Some(v) = &s.voice else { return out.push(small("Looking…", k)) };
    if !v.here {
        return out.push(missing(k, "Voxtype", "voxtype-bin, from the AUR"));
    }
    let free = s.busy.is_empty();
    let ready = v.have.contains(&v.model);
    let words = if ready { "Press the shortcut, speak, press it again: the words are typed where the cursor is" } else { "Choose a model below first" };
    out = out.push(arrive(k, a, card(k, column![
        item(k, "Listen when I ask", words, toggle(k, v.on, (free && (ready || v.on)).then(|| send(Message::VoiceOn(!v.on))))),
        shortcut(den, k, "Dictate", "voxtype record toggle", "SUPER + ALT + D"),
        small("Everything is worked out on this computer. Nothing you say is sent anywhere.", k),
    ].spacing(16)))).push(gap(18));
    let (a, k) = den.arriving(3);
    let list = MODELS.iter().map(|(name, words, size)| {
        let here = v.have.iter().any(|h| h == name);
        let mine = here && v.model == *name;
        let go = free.then(|| send(Message::Model((*name).into())));
        let right = if s.busy == *name { small("Working…", k) } else if mine { press(k, Tone::Main, icon::CHECK, "In use", None) } else if here { press(k, Tone::Quiet, "", "Use it", go) } else { press(k, Tone::Quiet, icon::DOWN, &format!("Get, {size}"), go) };
        item(k, *name, *words, right)
    });
    out = out.push(arrive(k, a, column![title("How well it listens", k), gap(9), card(k, column(list).spacing(13))])).push(gap(18));
    if !v.model.ends_with(".en") {
        let (a, k) = den.arriving(5);
        let pills = row([("en", "English"), ("auto", "Whatever I speak")].map(|(l, n)| press(k, if v.language == l { Tone::Main } else { Tone::Quiet }, "", n, free.then(|| send(Message::Language(l))))));
        out = out.push(arrive(k, a, card(k, item(k, "Language", "", pills))));
    }
    out
}

fn lights<'a>(den: &'a Den, out: Column<'a, M>) -> Column<'a, M> {
    let (a, k) = den.arriving(3);
    if !extras::has("openrgb") {
        return out.push(missing(k, "OpenRGB", "openrgb"));
    }
    let s = &den.extras;
    let free = s.busy.is_empty();
    let found = match &s.lights {
        None if !free => "Looking at your hardware…".to_owned(),
        None => "OpenRGB looks at every device in the computer, which takes some seconds".into(),
        Some(all) if all.is_empty() => "Nothing here can glow, or OpenRGB may not reach it (its udev rules are missing)".into(),
        Some(all) => all.join(", "),
    };
    let tools = row![press(k, Tone::Quiet, icon::SEARCH, "Look for lights", free.then(|| send(Message::FindLights))), press(k, Tone::Main, "", "Glow now", (free && s.lights.as_ref().is_some_and(|l| !l.is_empty())).then(|| send(Message::Glow)))].spacing(4);
    out.push(sections(den, "lights", 1)).push(gap(18)).push(arrive(k, a, column![title("What glows", k), gap(9), card(k, item(k, "Devices", found, tools))]))
}

fn phone<'a>(den: &'a Den, mut out: Column<'a, M>) -> Column<'a, M> {
    let (a, k) = den.arriving(1);
    if !extras::has("kdeconnect-cli") {
        return out.push(missing(k, "KDE Connect", "kdeconnect"));
    }
    let free = den.extras.busy.is_empty();
    let all = den.extras.phones.as_deref().unwrap_or_default();
    if all.is_empty() {
        let words = if den.extras.phones.is_none() { "Looking…" } else { "Install KDE Connect on the phone, open it, and be in the same network. It shows up here by itself." };
        out = out.push(arrive(k, a, card(k, small(words, k))));
    }
    for (i, p) in all.iter().enumerate() {
        let (a, k) = den.arriving(1 + i * 2);
        let mut words = if !p.near { "not in reach".to_owned() } else if p.paired { "connected".into() } else { "found; both have to agree".into() };
        if let Some(c) = p.charge {
            words += &format!(", {c}%{}", if p.charging { " and charging" } else { "" });
        }
        let act = |tone, symbol, name, what| press(k, tone, symbol, name, (free && (p.near || what == Ring::Unpair)).then(|| send(Message::Phone(p.id.clone(), what))));
        let tools = if p.paired {
            row![act(Tone::Quiet, "\u{F009A}", "Ring it", Ring::Ring), act(Tone::Quiet, icon::COPY, "Send the clipboard", Ring::Clipboard), press(k, Tone::Quiet, "\u{F0214}", "Send a file", (free && p.near).then(|| send(Message::File(p.id.clone())))), act(Tone::Quiet, icon::CLOSE, "Forget", Ring::Unpair)]
        } else {
            row![act(Tone::Main, icon::PLUS, "Pair", Ring::Pair)]
        };
        out = out.push(arrive(k, a, card(k, column![item(k, p.name.clone(), words, gap(0)), tools.spacing(4).wrap()].spacing(10)))).push(gap(14));
    }
    let (a, k) = den.arriving(5);
    out.push(gap(4)).push(arrive(k, a, container(small("Notifications from the phone, its files and the rest are set in the phone's app.", k)).padding([0, 18])))
}

/// Use the same player, overrides and levels as the desktop. An explicit
/// preview can audition a disabled group without enabling it.
pub fn preview<'a>(den: &Den, id: &str, k: Skin) -> Option<El<'a, M>> {
    let group = id.strip_prefix("desktop:sounds")?;
    let events: &[(&str, &str)] = match group {
        "Windows" => &[("Open", "open"), ("Close", "close"), ("Switch", "workspace")],
        "Panels" => &[("Open", "panel-open"), ("Close", "panel-close")],
        "Menus" => &[("Open", "menu-open"), ("Close", "menu-close")],
        "Buttons" => &[("Press", "press"), ("On", "on"), ("Off", "off")],
        "Hover" => &[("Hover", "hover")],
        "Login" => &[("Start", "start"), ("Lock", "lock"), ("Unlock", "unlock")],
        "Alerts" => &[("Note", "note"), ("Alarm", "alarm"), ("Plug", "plug"), ("Unplug", "unplug")],
        _ => return None,
    };
    let enabled = den.store.get("desktop:sounds") == true
        && den.store.get("desktop:soundVolume") != 0.0
        && den.store.get(&format!("desktop:soundVolume{group}")) != 0.0;
    let buttons = row(events.iter().map(|(title, event)| press(k, Tone::Quiet, "\u{F040A}", title, enabled.then_some(M::Listen(event)))));
    Some(container(buttons.wrap()).max_width(if den.size.width < 1050.0 { 245.0 } else { 440.0 }).into())
}

fn sounds<'a>(den: &'a Den, out: Column<'a, M>) -> Column<'a, M> {
    let (a, k) = den.arriving(1);
    let on = den.store.plugins().get("keysounds") == Some(&true);
    let busy = !den.plugs.busy.is_empty();
    let words = if busy { "Building it for your Hyprland…" } else { "It never keeps which keys you press, and is silent on the lock screen" };
    let hint = if den.store.get("desktop:sounds") != true || den.store.get("desktop:soundVolume") == 0.0 {
        "Turn on sounds and raise the volume to preview effects."
    } else {
        "Play a sample beside any group, even when its switch is off."
    };
    let out = out.push(arrive(k, a, small(hint, k))).push(gap(18));
    let keys = card(k, item(k, "A sound for every key", words, toggle(k, on, (!busy).then(|| M::Plugs(crate::plugs::Message::Plugin("keysounds".into(), !on))))));
    out.push(crate::rows::sections_where(den, "sounds", 2, |s| s.section != "Key sounds"))
        .push(gap(18)).push(arrive(k, a, keys)).push(gap(18))
        .push(crate::rows::sections_where(den, "sounds", 8, |s| s.section == "Key sounds"))
}

impl Den {
    pub fn extras(&mut self, m: Message) -> Task<M> {
        let part = if let app::Page::Extras(p) = self.page { p } else { Part::Gaming };
        let run = |s: &mut State, what: &str, work: Box<dyn FnOnce() -> Result<String, String> + Send>| {
            s.busy = what.into();
            app::beside(work, |r| send(Message::Done(r)))
        };
        let s = &mut self.extras;
        match m {
            Message::Look => return look(part),
            Message::Gaming(now) => s.games.sample(*now),
            Message::Voice(v) => s.voice = Some(v),
            Message::VoiceOn(on) => return run(s, "voice", Box::new(move || extras::voice_on(on).map(|()| String::new()))),
            Message::Model(name) => {
                let n = name.clone();
                return run(s, &n, Box::new(move || extras::voice_model(&name).map(|()| format!("{name} listens now."))));
            }
            Message::Language(l) => return run(s, "voice", Box::new(move || extras::voice_language(l).map(|()| String::new()))),
            Message::Shortcut(name, command, keys) => {
                let mut all = self.store.binds().to_vec();
                if let Some(b) = all.iter().find(|b| normal(&b.keys) == normal(keys)) {
                    self.say(format!("{keys} is taken by {}. Add it under Shortcuts with other keys.", b.name), true, false);
                    return Task::none();
                }
                all.push(Bind { keys: keys.into(), name: name.into(), group: "Tools".into(), act: Act::Run { command: command.into() }, locked: false, repeat: false });
                let result = self.store.set_binds(&format!("Shortcut {keys}"), &all);
                self.changed(result);
            }
            Message::Phones(Ok(all)) => s.phones = Some(all),
            Message::Phones(Err(e)) => {
                s.phones = Some(vec![]);
                self.say(e, true, false);
            }
            Message::Phone(id, what) => {
                let words = match what { Ring::Pair => "Say yes on the phone.", Ring::Unpair => "Forgotten.", Ring::Ring => "It rings.", Ring::Clipboard => "Sent." };
                return run(s, "phone", Box::new(move || extras::phone(&id, what).map(|()| words.into())));
            }
            Message::File(id) => {
                return run(s, "phone", Box::new(move || match rfd::FileDialog::new().set_title("Send to the phone").pick_file() {
                    Some(f) => extras::phone_file(&id, &f).map(|()| "Sent.".into()),
                    None => Ok(String::new()),
                }));
            }
            Message::FindLights => {
                s.busy = "lights".into();
                return app::beside(extras::lights, |l| send(Message::Lights(l)));
            }
            Message::Lights(r) => {
                s.busy.clear();
                match r {
                    Ok(all) => s.lights = Some(all),
                    Err(e) => self.say(e, true, false),
                }
            }
            Message::Glow => return run(s, "lights", Box::new(|| extras::light(&den_core::theme::palette().accent).map(|()| String::new()))),
            Message::Thermal(edit) => {
                let old = den_core::gaming::thermal::curve(&self.store);
                let (points, i) = crate::performance::edited(old.clone(), s.games.chosen, edit);
                s.games.chosen = i;
                if points != old {
                    let result = self.store.set("desktop:gameCurve", den_core::tuner::to_json(&points));
                    self.changed(result);
                }
            }
            Message::Cooling => return run(s, "cooling", Box::new(|| den_core::gaming::cooling::open_editor().map(|()| String::new()))),
            Message::Packages => {
                s.busy = "packages".into();
                return app::beside(den_core::gaming::packages::check, |p| send(Message::Checked(p)));
            }
            Message::Checked(result) => {
                s.busy.clear();
                match result {
                    Ok(packages) => s.games.packages = Some(packages),
                    Err(e) => self.say(e, true, false),
                }
            }
            Message::Line => {
                let line = games::steam_line();
                self.say("Copied.", false, false);
                return iced::clipboard::write(line);
            }
            Message::Overlay => {
                let result = den_core::hypr::request("dispatch hl.dsp.global('quickshell:overlayToggle')").map(|_| ());
                if let Err(e) = result { self.say(e, true, false) }
            }
            Message::Done(r) => {
                s.busy.clear();
                match r {
                    Ok(words) if words.is_empty() => {}
                    Ok(words) => self.say(words, false, false),
                    Err(e) => self.say(e, true, false),
                }
                return look(part);
            }
        }
        Task::none()
    }
}

/// How often a page looks again by itself.
pub fn beat(part: Part) -> Option<std::time::Duration> {
    match part {
        Part::Gaming => Some(std::time::Duration::from_secs(2)),
        Part::Phone => Some(std::time::Duration::from_secs(6)),
        _ => None,
    }
}
