//! One catalogue and instance editor for the desktop and Game Bar.

use crate::app::{self, Den};
use crate::rows::{heading, line, page};
use crate::{extras, plugs};
use den_core::settings::Setting;
use den_core::settings::widgets::edit::{another, change, fields, fits, order, reorder, value};
use den_core::settings::widgets::{self, Type, Widget};
use fur_ui::holo::Panel;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press};
use fur_ui::{FONT, Skin};
use iced::widget::{button, column, container, row, selector, space, text_input, tooltip};
use iced::{Center, Fill, Task};
use serde_json::{Value, json};

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Seen(Vec<Type>, Vec<String>),
    Refresh,
    GameBar(bool),
    Search(String),
    Browse,
    Open(String),
    Add(String),
    Copy { id: String, across: bool },
    Move { id: String, up: bool },
    Remove(String),
    Arrange,
    Name(String),
    Create(Option<String>),
    Created(Result<std::path::PathBuf, String>),
}

#[derive(Default)]
pub struct State {
    pub types: Vec<Type>,
    screens: Vec<String>,
    loaded: bool,
    gamebar: bool,
    browse: bool,
    search: String,
    open: String,
    name: String,
}

pub fn look() -> (Vec<Type>, Vec<String>) {
    (widgets::types(), den_core::walls::screens())
}

fn send(m: Message) -> M {
    M::Things(m)
}

fn settings<'a>(den: &'a Den, w: &Widget, k: Skin) -> El<'a, M> {
    let types = &den.things.types;
    let mut out = column![];
    let mut section = "";
    for f in fields(w, types, &den.things.screens).into_iter().filter(|f| f.counts) {
        if f.section != section {
            section = f.section;
            out = out.push(container(caps(section, k.second)).padding([10, 18]));
        }
        let reset = f.own && w.set.contains_key(&f.key);
        let v = value(w, types, &f.key);
        let s = Setting { id: format!("widget:{}:{}", w.id, f.key), page: "", section: "", title: f.title, help: String::new(), kind: f.kind, deep: false, words: "" };
        out = out.push(line(den, &s, v, reset, k));
    }
    out.into()
}

fn folder<'a>(k: Skin, t: &Type) -> El<'a, M> {
    press(k, Tone::Quiet, "", "Open folder", Some(M::Plugs(plugs::Message::Folder(t.folder.clone()))))
}

fn catalog<'a>(s: &'a State, k: Skin, query: &str, here: &[&Widget]) -> El<'a, M> {
    let types: Vec<_> = s.types.iter().filter(|t| fits(Some(t), "", query)).collect();
    let target = if s.gamebar { "Add to Game Bar" } else { "Add to desktop" };
    let mut out = column![caps(target, k.second), gap(8)];
    if types.is_empty() {
        out = out.push(label(if s.loaded { "No matching widgets." } else { "Reading widgets…" }, 12.0, k.dim));
    }
    let adding = row(types.iter().filter(|t| t.broken.is_none()).map(|t| {
        let count = here.iter().filter(|w| w.kind == t.name).count();
        let title = if count == 0 { t.title.clone() } else { format!("{} ({count})", t.title) };
        let button = press(k, Tone::Quiet, icon::PLUS, &title, Some(send(Message::Add(t.name.clone()))));
        let source = if t.own { "Local" } else { "Built-in" };
        let info = [source, &t.category, &t.help].into_iter().filter(|s| !s.is_empty()).collect::<Vec<_>>().join(" · ");
        tooltip(button, container(label(info, 11.0, k.fg)).max_width(340).padding([6, 11]).panel(k, 10.0), tooltip::Position::Top).into()
    })).wrap().vertical_spacing(2);
    out = out.push(adding);
    for t in types.iter().filter(|t| t.broken.is_some()) {
        out = out.push(row![container(label(format!("{} · {}", t.name, t.broken.as_deref().unwrap_or_default()), 12.0, k.danger)).width(Fill), folder(k, t)].align_y(Center));
    }
    container(out).padding([14, 18]).width(Fill).panel(k, 20.0)
}

fn instance<'a>(den: &'a Den, w: &'a Widget, t: Option<&'a Type>, k: Skin, index: usize, count: usize) -> El<'a, M> {
    let open = den.things.open == w.id;
    let title = t.map_or(w.kind.as_str(), |t| t.title.as_str());
    let info = column![
        label(title, 15.0, if open { k.accent } else { k.fg }),
        label(format!("{} · {}", w.id, w.whereabouts()), 11.0, k.dim)
    ].spacing(3).width(Fill);
    let head = button(row![info, label(if open { "Close" } else { "Set up" }, 11.0, k.dim)].spacing(8).align_y(Center))
        .width(Fill).padding([10, 16]).on_press(send(Message::Open(w.id.clone()))).style(|_, _| button::Style::default());
    let quick = if w.in_game_bar() {
        let (key, text, v) = if w.away { ("away", "Show", false) } else if w.pin { ("pin", "Unpin", false) } else { ("pin", "Pin", true) };
        Some(press(k, if w.pin || w.away { Tone::Main } else { Tone::Quiet }, "", text, Some(M::Set(format!("widget:{}:{key}", w.id), json!(v)))))
    } else { None };
    let move_button = |up, symbol, hint: &'static str, enabled: bool| {
        let action = enabled.then(|| send(Message::Move { id: w.id.clone(), up }));
        tooltip(press(k, Tone::Quiet, symbol, "", action), container(label(hint, 11.0, k.fg)).padding([6, 11]).panel(k, 10.0), tooltip::Position::Top)
    };
    let arrows = (count > 1 && den.things.search.trim().is_empty()).then(|| row![
        move_button(true, icon::UP, if w.in_game_bar() { "Earlier in Game Bar" } else { "Raise one layer" }, index > 0),
        move_button(false, icon::DOWN, if w.in_game_bar() { "Later in Game Bar" } else { "Lower one layer" }, index + 1 < count)
    ]);
    let mut card = column![row![head, quick, arrows, press(k, Tone::Danger, icon::TRASH, "", Some(send(Message::Remove(w.id.clone()))))].align_y(Center)];
    if let Some(error) = t.and_then(|t| t.broken.as_deref()).or_else(|| (t.is_none() && den.things.loaded).then_some("Widget files missing. Restore the folder and rescan.")) {
        card = card.push(container(label(error, 12.0, k.danger)).padding([5, 16]));
    }
    if open {
        if let Some(t) = t {
            let copy = |across| t.broken.is_none().then(|| send(Message::Copy { id: w.id.clone(), across }));
            let other = if w.in_game_bar() { "Copy to desktop" } else { "Copy to Game Bar" };
            card = card.push(row![press(k, Tone::Quiet, icon::COPY, "Duplicate", copy(false)), press(k, Tone::Quiet, "", other, copy(true)), folder(k, t)].wrap());
        }
        card = card.push(settings(den, w, k));
    }
    container(card).id(format!("instance-{}", w.id)).padding(7).width(Fill).panel(k, 20.0)
}

pub fn view(den: &Den) -> El<'_, M> {
    let (a, k) = den.arriving(1);
    let s = &den.things;
    let all = den.store.widgets();
    let here: Vec<_> = order(all, s.gamebar).into_iter().map(|i| &all[i]).collect();
    let tab = |gamebar, title| {
        let count = if gamebar == s.gamebar { here.len() } else { all.len() - here.len() };
        press(k, if gamebar == s.gamebar { Tone::Main } else { Tone::Quiet }, "", &format!("{title}  {count}"), Some(send(Message::GameBar(gamebar))))
    };
    let launch = press(k, Tone::Quiet, "", if s.gamebar { "Open Game Bar" } else { "Arrange desktop" }, Some(send(Message::Arrange)));
    let tabs = row![tab(false, "Desktop"), tab(true, "Game Bar"), space().width(Fill), launch].align_y(Center);
    let mut top = column![tabs].spacing(8);
    if s.gamebar {
        let compact = den.store.get("shell:overlay.compact") == true;
        let mode = |on, title: &str| press(k, if on == compact { Tone::Main } else { Tone::Quiet }, "", title, Some(M::Set("shell:overlay.compact".into(), json!(on))));
        top = top.push(row![label("Super G", 12.0, k.dim), space().width(Fill), mode(true, "Compact"), mode(false, "Spread")].align_y(Center));
    }
    let query = s.search.trim().to_lowercase();
    let browse = s.browse || here.is_empty();
    let search = text_input("Search widgets and IDs", &s.search).on_input(|t| send(Message::Search(t))).size(13).font(FONT).padding([9, 12]).style(input_style(k));
    let clear = (!query.is_empty()).then(|| press(k, Tone::Quiet, icon::CLOSE, "", Some(send(Message::Search(String::new())))));
    let toggle = (!here.is_empty()).then(|| press(k, Tone::Main, if browse { icon::LESS } else { icon::PLUS }, if browse { "Close list" } else { "Add widget" }, Some(send(Message::Browse))));
    let refresh = press(k, Tone::Quiet, icon::RESET, if s.loaded { "Rescan" } else { "Scanning" }, s.loaded.then_some(send(Message::Refresh)));
    top = top.push(row![search, clear, refresh, toggle].spacing(6).align_y(Center));
    if browse { top = top.push(catalog(s, k, &query, &here)); }
    let mut out = column![heading(den, "Widgets", "Desktop and Game Bar"), gap(18), arrive(k, a, top), gap(14)];
    let mut shown = 0;
    for (index, w) in here.iter().enumerate() {
        let t = s.types.iter().find(|t| t.name == w.kind);
        if !fits(t, &w.id, &query) { continue; }
        let (a, k) = den.arriving(2 + shown);
        out = out.push(arrive(k, a, instance(den, w, t, k, index, here.len()))).push(gap(10));
        shown += 1;
    }
    if shown == 0 && !here.is_empty() {
        out = out.push(label(if s.gamebar { "No matches in Game Bar." } else { "No matches on the desktop." }, 12.0, k.dim));
    }
    let name = &s.name;
    let fork = all.iter().find(|w| w.id == s.open)
        .and_then(|w| s.types.iter().find(|t| t.name == w.kind && t.broken.is_none()))
        .map(|t| press(k, Tone::Quiet, icon::COPY, &format!("Fork {}", t.title),
            (!name.trim().is_empty()).then(|| send(Message::Create(Some(t.name.clone()))))));
    let make = row![
        text_input("Widget name", name).on_input(|t| send(Message::Name(t))).on_submit_maybe((!name.trim().is_empty()).then_some(send(Message::Create(None)))).size(13).font(FONT).padding([8, 12]).width(260).style(input_style(k)),
        press(k, Tone::Quiet, icon::PLUS, "Make", (!name.trim().is_empty()).then_some(send(Message::Create(None)))),
        fork
    ].spacing(8).align_y(Center).wrap();
    let help = "Make a starter plugin or open a widget above to fork its files. Edit Widget.qml and widget.json, then rescan.";
    out = out.push(gap(14)).push(container(column![caps("Make your own", k.second), gap(8), label(help, 11.0, k.dim), gap(12), make]).padding([18, 22]).width(Fill).panel(k, 22.0));
    page(den, out)
}

impl Den {
    pub fn set_widget(&mut self, id: &str, key: &str, v: Option<Value>) -> Result<(), String> {
        let mut all = self.store.widgets().to_vec();
        change(&mut all, &self.things.types, id, key, v)?;
        let gamebar = all.iter().any(|w| w.id == id && w.in_game_bar());
        self.store.set_widgets(&format!("Widget {id} · {key}"), &all)?;
        if key == "screen" { self.things.gamebar = gamebar; }
        Ok(())
    }

    fn add_widget(&mut self, new: Result<Widget, String>) -> Task<M> {
        let w = match new {
            Ok(w) => w,
            Err(e) => { self.say(e, true, false); return Task::none(); }
        };
        let mut all = self.store.widgets().to_vec();
        let (id, gamebar) = (w.id.clone(), w.in_game_bar());
        all.push(w);
        let result = self.store.set_widgets(&format!("Adding {id}"), &all);
        let saved = result.is_ok();
        self.changed(result);
        if !saved { return Task::none(); }
        self.things.gamebar = gamebar;
        self.things.open.clone_from(&id);
        self.things.browse = false;
        self.things.search.clear();
        self.color = None;
        // New Game Bar tabs are appended. Bring the new controls into view
        // even if the strip is longer than the window.
        Task::done(M::Reach(0.0)).chain(selector::find(selector::id(format!("instance-{id}"))).then(|found| {
            found.map_or_else(Task::none, |t| Task::done(M::Reach(t.bounds().y)))
        }))
    }

    pub fn thing(&mut self, m: Message) -> Task<M> {
        use Message as T;
        let s = &mut self.things;
        let all = self.store.widgets();
        let refresh = || app::beside(|| {
            let _ = crate::tell_shell(&["widgets", "refresh"]);
            look()
        }, |(t, screens)| send(T::Seen(t, screens)));
        match m {
            T::Seen(types, screens) => (s.types, s.screens, s.loaded) = (types, screens, true),
            T::Refresh => {
                self.store.read_again();
                s.loaded = false;
                s.browse = true;
                return Task::batch([Task::done(M::Reach(0.0)), refresh()]);
            }
            T::GameBar(on) => {
                if s.gamebar != on {
                    s.gamebar = on;
                    self.color = None;
                    s.open.clear();
                    return Task::done(M::Reach(0.0));
                }
            }
            T::Search(words) => {
                if s.search.is_empty() && !words.is_empty() { s.browse = true; }
                s.search = words;
            }
            T::Browse => {
                s.browse = !s.browse;
                return Task::done(M::Reach(0.0));
            }
            T::Open(id) => {
                self.color = None;
                s.open = if s.open == id { String::new() } else { id };
            }
            T::Name(n) => s.name = n,
            T::Arrange => {
                self.store.flush();
                if s.gamebar { return Task::done(M::Extras(extras::Message::Overlay)); }
                let result = den_core::hypr::eval("hl.dispatch(hl.dsp.global('furarchy:widgets'))");
                self.changed(result);
            }
            T::Add(kind) => {
                let new = another(&s.types, all, &kind, s.gamebar, None);
                return self.add_widget(new);
            }
            T::Copy { id, across } => {
                let Some(w) = all.iter().find(|w| w.id == id) else { return Task::none() };
                let gamebar = w.in_game_bar() != across;
                let new = another(&s.types, all, &w.kind, gamebar, Some(w));
                return self.add_widget(new);
            }
            T::Move { id, up } => {
                let mut kept = all.to_vec();
                if reorder(&mut kept, &id, up) {
                    let result = self.store.set_widgets(&format!("Reordering {id}"), &kept);
                    self.changed(result);
                }
            }
            T::Remove(id) => {
                let mut kept = all.to_vec();
                kept.retain(|w| w.id != id);
                let result = self.store.set_widgets(&format!("Removing {id}"), &kept);
                if result.is_ok() {
                    if s.open == id { s.open.clear(); self.color = None; }
                    let prefix = format!("widget:{id}:");
                    self.texts.retain(|key, _| !key.starts_with(&prefix));
                    self.say("Widget removed.", false, true);
                }
                self.changed(result);
            }
            T::Create(from) => {
                let name = s.name.clone();
                return app::beside(move || match from {
                    Some(kind) => widgets::fork(&widgets::types(), &kind, &name),
                    None => widgets::create(&name),
                }, |r| send(T::Created(r)));
            }
            T::Created(result) => match result {
                Ok(folder) => {
                    s.name.clear();
                    s.search = folder.file_name().unwrap_or_default().to_string_lossy().into_owned();
                    s.browse = true;
                    self.say(format!("Its files are in {}", folder.display()), false, false);
                    return Task::batch([Task::done(M::Reach(0.0)), Task::done(M::Plugs(plugs::Message::Folder(folder))), refresh()]);
                }
                Err(e) => self.say(e, true, false),
            },
        }
        Task::none()
    }
}
