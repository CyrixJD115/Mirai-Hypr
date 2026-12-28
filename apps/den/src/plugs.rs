//! Plugins for Hyprland and add-ons for the shell: switch, get, make.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, line, page, setting};
use den_core::plugins::{self, From, OFFERS, Plugin};
use den_core::settings::widgets::Type;
use den_core::settings::{Setting, Store};
use den_core::addons;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press, toggle};
use fur_ui::{FONT, Skin};
use iced::widget::{button, column, container, row, text, text_input};
use iced::{Center, Fill};
use serde_json::Value;
use std::path::PathBuf;

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Seen(Vec<Plugin>, Vec<Type>),
    Open(String),
    Plugin(String, bool),
    Built(String, Result<(), String>),
    Rebuild(String),
    Try(String),
    Tried(String, Result<(), String>),
    Remove(String),
    Install(&'static str, &'static str),
    Address(String),
    Get,
    Got(Result<(&'static str, String), String>),
    Addon(String, bool),
    Folder(PathBuf),
    Name(String),
    MakeAddon,
    MakePlugin,
}

#[derive(Default)]
pub struct State {
    pub plugins: Vec<Plugin>,
    pub addons: Vec<Type>,
    pub open: String,
    pub address: String,
    pub name: String,
    /// What is being built or fetched.
    pub busy: String,
}

pub fn look() -> (Vec<Plugin>, Vec<Type>) {
    (plugins::list(), addons::list())
}

fn send(m: Message) -> M {
    M::Plugs(m)
}

/// Build one if it must be, let it prove itself if it is not ours, and
/// switch it on.
pub fn switch(s: &mut Store, name: &str, on: bool) -> Result<(), String> {
    ready(name, on)?;
    s.learn_plugins();
    s.set_plugin(name, on)
}

/// The slow half of [`switch`].
pub fn ready(name: &str, on: bool) -> Result<(), String> {
    let p = plugins::find(name)?;
    if on && (!p.fits || p.held || p.stale) {
        plugins::build(name)?;
        if p.from != From::FurArchy {
            plugins::attempt(name)?;
        }
    }
    Ok(())
}

pub fn addon_value(den: &Den, name: &str, key: &str) -> Value {
    let kept = addons::chosen(&den.store).remove(name).and_then(|mut c| c.set.remove(key));
    kept.or_else(|| den.plugs.addons.iter().find(|t| t.name == name)?.options.iter().find(|o| o.key == key).map(|o| o.default.clone())).unwrap_or_default()
}

fn card<'a>(k: Skin, inside: impl Into<El<'a, M>>) -> El<'a, M> {
    container(inside).padding([14, 20]).width(Fill).panel(k, 20.0).into()
}

fn head<'a>(k: Skin, id: String, title: &str, tag: &str, help: &str, open: bool, more: bool) -> El<'a, M> {
    let small = |t: &str, c| text(t.to_owned()).size(11).font(FONT).color(c);
    let words = column![row![label(title.to_owned(), 15.0, if open { k.accent } else { k.fg }), small(tag, k.second)].spacing(10).align_y(Center), small(help, k.dim)].spacing(4).width(Fill);
    if more { button(words).padding(0).width(Fill).on_press(send(Message::Open(id))).style(|_, _| button::Style::default()).into() } else { words.into() }
}

pub fn view(den: &Den) -> El<'_, M> {
    let s = &den.plugs;
    let idle = s.busy.is_empty();
    let mut out = column![heading(den, "Plugins", "Teach it new tricks"), gap(20)];

    let (a, k) = den.arriving(1);
    out = out.push(arrive(k, a, container(caps("Inside Hyprland", k.second)).padding([0, 18]))).push(gap(9));
    for p in &s.plugins {
        let on = den.store.plugins().get(&p.name) == Some(&true);
        let busy = s.busy == p.name;
        let help = if busy { "Working on it. This can take a few minutes…" } else if p.held { "Left out: Hyprland ended soon after loading it. Switching it on builds and tries it again." } else if on && !p.fits { "Built for another Hyprland, so it is asleep. Build it again to wake it." } else { &p.help };
        let tag = match p.from { From::FurArchy => "Mirai", From::You => "Yours", From::Net => "From the net" };
        let open = s.open == p.name;
        let mut inside = column![row![head(k, p.name.clone(), &p.title, tag, help, open, true), toggle(k, on && !p.held, idle.then_some(send(Message::Plugin(p.name.clone(), !on || p.held))))].spacing(18).align_y(Center)];
        if open {
            let begin = format!("hypr:plugin:{}:", p.name);
            let own: Vec<String> = plugin_ids(&p.name);
            let options: Vec<&Setting> = den.store.all.iter().filter(|x| x.id.starts_with(&begin) || own.contains(&x.id)).collect();
            inside = inside.push(gap(8));
            if on {
                inside = options.iter().fold(inside, |c, o| c.push(setting(den, o, k)));
            }
            let mut foot = row![press(k, Tone::Quiet, "", "Try in a window", (idle && p.fits).then_some(send(Message::Try(p.name.clone())))), press(k, Tone::Quiet, "", "Build again", idle.then_some(send(Message::Rebuild(p.name.clone())))), press(k, Tone::Quiet, "", "Its folder", Some(send(Message::Folder(p.source.clone()))))].spacing(4);
            if p.from == From::Net {
                foot = foot.push(press(k, Tone::Danger, icon::TRASH, "Remove", (idle && !on).then_some(send(Message::Remove(p.name.clone())))));
            }
            inside = inside.push(gap(8)).push(foot);
        }
        out = out.push(arrive(k, a, card(k, inside))).push(gap(8));
    }

    let (a, k) = den.arriving(3);
    out = out.push(gap(16)).push(arrive(k, a, container(caps("In the shell", k.second)).padding([0, 18]))).push(gap(9));
    let chosen = addons::chosen(&den.store);
    for t in &s.addons {
        let on = chosen.get(&t.name).is_some_and(|c| c.on);
        let id = format!("addon {}", t.name);
        let open = s.open == id;
        let help = t.broken.as_ref().map_or_else(|| t.help.clone(), |e| format!("addon.json: {e}"));
        let mut inside = column![row![head(k, id, &t.title, if t.own { "Yours" } else { "Mirai" }, &help, open, true), toggle(k, on, Some(send(Message::Addon(t.name.clone(), !on))))].spacing(18).align_y(Center)];
        if open {
            inside = inside.push(gap(8));
            for o in &t.options {
                let one = Setting { id: format!("addon:{}:{}", t.name, o.key), page: "", section: "", title: o.title.clone(), help: String::new(), kind: o.kind.clone(), deep: false, words: "" };
                inside = inside.push(line(den, &one, addon_value(den, &t.name, &o.key), false, k));
            }
            inside = inside.push(row![press(k, Tone::Quiet, "", "Its folder", Some(send(Message::Folder(t.folder.clone()))))]);
        }
        out = out.push(arrive(k, a, card(k, inside))).push(gap(8));
    }

    let (a, k) = den.arriving(5);
    out = out.push(gap(16)).push(arrive(k, a, container(caps("Get more", k.second)).padding([0, 18]))).push(gap(9));
    for o in OFFERS.iter().filter(|o| !s.plugins.iter().any(|p| p.name == o.name)) {
        let who = o.url.trim_start_matches("https://github.com/");
        let help = if s.busy == o.name { "Downloading, building and trying it in a window. This can take a few minutes…" } else { o.help };
        out = out.push(arrive(k, a, card(k, row![head(k, String::new(), o.title, who, help, false, false), press(k, Tone::Quiet, icon::PLUS, "Get", idle.then_some(send(Message::Install(o.url, o.name))))].spacing(18).align_y(Center)))).push(gap(8));
    }
    let small = |t: &'static str| text(t).size(11).font(FONT).color(k.dim);
    let field = |hint: &str, v: &str, on: fn(String) -> Message, go: Message| text_input(hint, v).on_input(move |t| send(on(t))).on_submit(send(go)).size(13).font(FONT).padding([9, 13]).style(input_style(k));
    let there = !s.address.trim().is_empty() && idle;
    out = out.push(arrive(k, a, card(k, column![
        row![field("https://github.com/who/what", &s.address, Message::Address, Message::Get), press(k, if there { Tone::Main } else { Tone::Quiet }, icon::PLUS, if s.busy == "address" { "Getting it…" } else { "Get" }, there.then_some(send(Message::Get)))].spacing(10).align_y(Center),
        gap(10),
        small("Any address with a Hyprland plugin, add-on, widget or theme. These are other people's programs and run with your rights: only take what you trust."),
    ])));

    let (a, k) = den.arriving(7);
    let named = !s.name.trim().is_empty();
    out = out.push(gap(24)).push(arrive(k, a, container(caps("Make your own", k.second)).padding([0, 18]))).push(gap(9)).push(arrive(k, a, card(k, column![
        row![field("name it", &s.name, Message::Name, Message::MakeAddon), press(k, Tone::Quiet, icon::PLUS, "Add-on", named.then_some(send(Message::MakeAddon))), press(k, Tone::Quiet, icon::PLUS, "Hyprland plugin", named.then_some(send(Message::MakePlugin)))].spacing(6).align_y(Center),
        gap(10),
        small("Den writes one that works and opens its folder. An add-on shows again each time you save it; for a plugin run: den plugin dev <name>"),
    ])));
    page(den, out)
}

/// Settings of one plugin, also when it calls them by another name.
fn plugin_ids(name: &str) -> Vec<String> {
    plugins::all_options().into_iter().find(|(n, _)| n == name).map(|(_, all)| all.into_iter().map(|o| format!("hypr:{}", o.key)).collect()).unwrap_or_default()
}

impl Den {
    pub fn plugs(&mut self, m: Message) -> iced::Task<M> {
        let again = || app::beside(look, |(p, a)| send(Message::Seen(p, a)));
        let build = |name: String, tried: bool| app::beside(move || { let r = plugins::build(&name).and_then(|()| if tried { plugins::attempt(&name) } else { Ok(()) }); if r.is_ok() { plugins::renew(&name) } (name, r) }, |(n, r)| send(Message::Tried(n, r)));
        match m {
            Message::Seen(p, a) => (self.plugs.plugins, self.plugs.addons) = (p, a),
            Message::Open(id) => self.plugs.open = if self.plugs.open == id { String::new() } else { id },
            Message::Plugin(name, on) => {
                self.plugs.busy.clone_from(&name);
                return app::beside(move || { let r = ready(&name, on); (name, on, r) }, |(n, on, r)| send(if on { Message::Built(n, r) } else { Message::Built(format!("-{n}"), r) }));
            }
            Message::Built(name, r) => {
                self.plugs.busy.clear();
                self.store.learn_plugins();
                let (name, on) = name.strip_prefix('-').map_or((name.as_str(), true), |n| (n, false));
                let result = r.and_then(|()| self.store.set_plugin(name, on));
                self.changed(result);
                return again();
            }
            Message::Rebuild(name) => {
                self.plugs.busy.clone_from(&name);
                return build(name, false);
            }
            Message::Try(name) => {
                self.plugs.busy.clone_from(&name);
                return app::beside(move || { let r = plugins::attempt(&name); (name, r) }, |(n, r)| send(Message::Tried(n, r)));
            }
            Message::Tried(name, r) => {
                self.plugs.busy.clear();
                self.store.learn_plugins();
                match r {
                    Ok(()) => self.say(format!("{name} works with this Hyprland."), false, false),
                    Err(e) => self.say(e, true, false),
                }
                return again();
            }
            Message::Remove(name) => {
                let result = plugins::remove(&name);
                self.changed(result);
                return again();
            }
            Message::Install(url, name) => {
                self.plugs.busy = name.into();
                return app::beside(move || plugins::install(url, name).map(|n| ("plugin", n)), |r| send(Message::Got(r)));
            }
            Message::Address(t) => self.plugs.address = t.chars().take(300).collect(),
            Message::Get => {
                if self.plugs.busy.is_empty() {
                    self.plugs.busy = "address".into();
                    let url = self.plugs.address.clone();
                    return app::beside(move || addons::get(&url, ""), |r| send(Message::Got(r)));
                }
            }
            Message::Got(r) => {
                self.plugs.busy.clear();
                match r {
                    Ok((what, name)) => {
                        self.plugs.address.clear();
                        self.store.learn_plugins();
                        let _ = crate::tell_shell(&["addons", "reload"]);
                        self.say(match what {
                            "plugin" => format!("{name} is here and works. Switch it on above."),
                            "add-on" => format!("The add-on {name} is here. Switch it on above."),
                            _ => format!("The {what} {name} is here."),
                        }, false, false);
                    }
                    Err(e) => self.say(e, true, false),
                }
                return again();
            }
            Message::Addon(name, on) => {
                let result = addons::switch(&mut self.store, &name, on);
                self.changed(result);
            }
            Message::Folder(p) => {
                let _ = std::process::Command::new("xdg-open").arg(p).spawn();
            }
            Message::Name(t) => self.plugs.name = t.chars().take(60).collect(),
            Message::MakeAddon | Message::MakePlugin => {
                let made = if matches!(m, Message::MakeAddon) { addons::create(&self.plugs.name) } else { plugins::create(&self.plugs.name) };
                match made {
                    Ok(dir) => {
                        self.plugs.name.clear();
                        let _ = crate::tell_shell(&["addons", "reload"]);
                        let _ = std::process::Command::new("xdg-open").arg(&dir).spawn();
                        self.say(format!("It is in {}", dir.display()), false, false);
                    }
                    Err(e) => self.say(e, true, false),
                }
                return again();
            }
        }
        iced::Task::none()
    }
}
