//! One catalogue and instance editor for the desktop and Game Bar.

use crate::app::{self, Den};
use crate::rows::{heading, line, page};
use crate::{extras, plugs};
use den_core::settings::widgets::{self, Type, Widget};
use den_core::settings::{Kind, Setting};
use fur_ui::holo::Panel;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press};
use fur_ui::{FONT, Skin};
use iced::widget::{button, column, container, row, selector, space, text_input, tooltip};
use iced::{Center, Fill, Task};
use serde_json::{Value, json};

type M = app::Message;
const GAME: &str = "gamebar";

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

pub fn value(w: &Widget, types: &[Type], key: &str) -> Value {
    match key {
        "x" => json!(w.x),
        "y" => json!(w.y),
        "scale" => json!(w.scale),
        "turn" => json!(w.turn),
        "opacity" => json!(w.opacity),
        "tilt" => json!(w.tilt),
        "lean" => json!(w.lean),
        "locked" => json!(w.locked),
        "pin" => json!(w.pin),
        "through" => json!(w.through),
        "away" => json!(w.away),
        "spot" => json!(w.spot),
        "back" => json!(w.back),
        "tone" => json!(w.tone),
        "screen" => json!(w.screen),
        _ => w.set.get(key).cloned().or_else(|| types.iter().find(|t| t.name == w.kind)?.options.iter().find(|o| o.key == key).map(|o| o.default.clone())).unwrap_or_default(),
    }
}

fn send(m: Message) -> M {
    M::Things(m)
}

fn number(min: f64, max: f64, step: f64, unit: &str) -> Kind {
    Kind::Number { min, max, step, unit: unit.into() }
}

fn settings<'a>(den: &'a Den, w: &Widget, t: Option<&Type>, k: Skin) -> El<'a, M> {
    let named = |of: &[(&str, &str)]| Kind::Choice { of: of.iter().map(|(v, n)| (json!(v), (*n).to_owned())).collect() };
    let field = |key: &str, title: &str, kind: Kind, reset| {
        let s = Setting { id: format!("widget:{}:{key}", w.id), page: "", section: "", title: title.into(), help: String::new(), kind, deep: false, words: "" };
        line(den, &s, value(w, &den.things.types, key), reset, k)
    };
    let section = |title| container(caps(title, k.second)).padding([10, 18]);
    let mut tones = vec![("accent", "Accent"), ("second", "Second"), ("text", "Text"), ("amber", "Amber"), ("red", "Red"), ("green", "Green"), ("violet", "Violet")];
    if w.tone.starts_with('#') {
        tones.push((&w.tone, "Your own"));
    }
    let mut screens = vec![("", "All desktops"), (GAME, "Game Bar")];
    screens.extend(den.things.screens.iter().map(|s| (s.as_str(), s.as_str())));
    let mut out = column![section("Placement"), field("screen", "Show on", named(&screens), false)];
    if w.screen == GAME {
        out = out.push(field("pin", "Stay over the game", Kind::Switch, false));
        if w.pin {
            out = out.push(field("through", "Pass clicks to the game", Kind::Switch, false));
        }
        out = out.push(field("away", "Hide in spread view and over the game", Kind::Switch, false));
    } else {
        out = out.push(field("spot", "New wallpaper", named(&[("free", "Stay here"), ("quiet", "Quiet area"), ("busy", "Busy area")]), false));
    }
    out = out.push(field("locked", "Lock position", Kind::Switch, false))
        .push(field("x", "Across", number(0.0, 1.0, 0.005, ""), false))
        .push(field("y", "Down", number(0.0, 1.0, 0.005, ""), false));

    // Broken definitions can include invalid slider bounds. Keep placement
    // and removal usable while the author repairs the plugin.
    if let Some(t) = t.filter(|t| t.broken.is_none() && !t.options.is_empty()) {
        out = out.push(section("Widget options"));
        for o in &t.options {
            if o.when.as_ref().is_none_or(|(key, v)| value(w, &den.things.types, key) == *v) {
                out = out.push(field(&o.key, &o.title, o.kind.clone(), w.set.contains_key(&o.key)));
            }
        }
    }
    out = out.push(section("Appearance"));
    for (key, title, kind) in [
        ("tone", "Colour", named(&tones)),
        ("back", "Background", named(&[("none", "None"), ("glass", "Glass"), ("solid", "Solid")])),
        ("scale", "Size", number(0.3, 4.0, 0.05, "x")),
        ("turn", "Turn", number(-180.0, 180.0, 1.0, "°")),
        ("tilt", "Tilt sideways", number(-60.0, 60.0, 1.0, "°")),
        ("lean", "Tilt back", number(-60.0, 60.0, 1.0, "°")),
        ("opacity", "Opacity", number(0.1, 1.0, 0.01, "")),
    ] {
        out = out.push(field(key, title, kind, false));
    }
    out.into()
}

fn matches(t: Option<&Type>, id: &str, query: &str) -> bool {
    if query.is_empty() { return true; }
    let words = match t {
        Some(t) => format!("{id} {} {} {} {} {}", t.name, t.title, t.help, t.category, t.keywords.join(" ")),
        None => id.to_owned(),
    }.to_lowercase();
    query.split_whitespace().all(|word| words.contains(word))
}

fn folder<'a>(k: Skin, t: &Type) -> El<'a, M> {
    press(k, Tone::Quiet, "", "Open folder", Some(M::Plugs(plugs::Message::Folder(t.folder.clone()))))
}

fn catalog<'a>(s: &'a State, k: Skin, query: &str, here: &[&Widget]) -> El<'a, M> {
    let types: Vec<_> = s.types.iter().filter(|t| matches(Some(t), "", query)).collect();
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

// Desktop is listed front to back. Game Bar follows the left-to-right strip.
fn order(all: &[Widget], gamebar: bool) -> Vec<usize> {
    let mut indices: Vec<_> = (0..all.len()).filter(|&i| (all[i].screen == GAME) == gamebar).collect();
    if !gamebar { indices.reverse(); }
    indices
}

fn reorder(all: &mut [Widget], id: &str, up: bool) -> bool {
    let Some(w) = all.iter().find(|w| w.id == id) else { return false };
    let indices = order(all, w.screen == GAME);
    let Some(pair) = indices.windows(2).find(|p| all[p[usize::from(up)]].id == id) else { return false };
    all.swap(pair[0], pair[1]);
    true
}

fn instance<'a>(den: &'a Den, w: &'a Widget, t: Option<&'a Type>, k: Skin, index: usize, count: usize) -> El<'a, M> {
    let open = den.things.open == w.id;
    let title = t.map_or(w.kind.as_str(), |t| t.title.as_str());
    let target = match w.screen.as_str() {
        GAME if w.away => "Hidden in spread view",
        GAME if w.pin && w.through => "Pinned · Click-through",
        GAME if w.pin => "Pinned",
        GAME => "Game Bar",
        "" => "All desktops",
        screen => screen,
    };
    let info = column![
        label(title, 15.0, if open { k.accent } else { k.fg }),
        label(format!("{} · {target}", w.id), 11.0, k.dim)
    ].spacing(3).width(Fill);
    let head = button(row![info, label(if open { "Close" } else { "Set up" }, 11.0, k.dim)].spacing(8).align_y(Center))
        .width(Fill).padding([10, 16]).on_press(send(Message::Open(w.id.clone()))).style(|_, _| button::Style::default());
    let quick = if w.screen == GAME {
        let (key, text, v) = if w.away { ("away", "Show", false) } else if w.pin { ("pin", "Unpin", false) } else { ("pin", "Pin", true) };
        Some(press(k, if w.pin || w.away { Tone::Main } else { Tone::Quiet }, "", text, Some(M::Set(format!("widget:{}:{key}", w.id), json!(v)))))
    } else { None };
    let move_button = |up, symbol, hint: &'static str, enabled: bool| {
        let action = enabled.then(|| send(Message::Move { id: w.id.clone(), up }));
        tooltip(press(k, Tone::Quiet, symbol, "", action), container(label(hint, 11.0, k.fg)).padding([6, 11]).panel(k, 10.0), tooltip::Position::Top)
    };
    let arrows = (count > 1 && den.things.search.trim().is_empty()).then(|| row![
        move_button(true, icon::UP, if w.screen == GAME { "Earlier in Game Bar" } else { "Raise one layer" }, index > 0),
        move_button(false, icon::DOWN, if w.screen == GAME { "Later in Game Bar" } else { "Lower one layer" }, index + 1 < count)
    ]);
    let mut card = column![row![head, quick, arrows, press(k, Tone::Danger, icon::TRASH, "", Some(send(Message::Remove(w.id.clone()))))].align_y(Center)];
    if let Some(error) = t.and_then(|t| t.broken.as_deref()).or_else(|| (t.is_none() && den.things.loaded).then_some("Widget files missing. Restore the folder and rescan.")) {
        card = card.push(container(label(error, 12.0, k.danger)).padding([5, 16]));
    }
    if open {
        if let Some(t) = t {
            let copy = |across| t.broken.is_none().then(|| send(Message::Copy { id: w.id.clone(), across }));
            let other = if w.screen == GAME { "Copy to desktop" } else { "Copy to Game Bar" };
            card = card.push(row![press(k, Tone::Quiet, icon::COPY, "Duplicate", copy(false)), press(k, Tone::Quiet, "", other, copy(true)), folder(k, t)].wrap());
        }
        card = card.push(settings(den, w, t, k));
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
        if !matches(t, &w.id, &query) { continue; }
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

fn new_widget(types: &[Type], all: &[Widget], kind: &str, gamebar: bool, copy: Option<&Widget>) -> Result<Widget, String> {
    let t = types.iter().find(|t| t.name == kind).ok_or("This widget is missing. Rescan its folder.")?;
    t.ensure_ready()?;
    let target = if gamebar { GAME } else { "" };
    if let Some(old) = copy {
        let screen = ((old.screen == GAME) != gamebar).then_some(target);
        return Ok(widgets::duplicate(t, all, old, screen));
    }
    Ok(Widget { screen: target.into(), ..widgets::fresh(t, all) })
}

impl Den {
    pub fn set_widget(&mut self, id: &str, key: &str, v: Option<Value>) -> Result<(), String> {
        let mut all = self.store.widgets().to_vec();
        let w = all.iter_mut().find(|w| w.id == id).ok_or("This widget is gone.")?;
        if let Some(v) = v {
            widgets::set(w, &self.things.types, key, v)?;
        } else {
            // Drop the override so this instance follows future plugin defaults.
            w.set.remove(key);
        }
        if key == "pin" && w.pin { w.away = false; }
        let gamebar = w.screen == GAME;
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
        let (id, gamebar) = (w.id.clone(), w.screen == GAME);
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
                let new = new_widget(&s.types, all, &kind, s.gamebar, None);
                return self.add_widget(new);
            }
            T::Copy { id, across } => {
                let Some(w) = all.iter().find(|w| w.id == id) else { return Task::none() };
                let gamebar = (w.screen == GAME) != across;
                let new = new_widget(&s.types, all, &w.kind, gamebar, Some(w));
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

#[cfg(test)]
mod tests {
    use super::*;

    fn example() -> Type {
        serde_json::from_value(json!({
            "name": "pulse", "title": "Pulse", "category": "System", "keywords": ["memory", "processor"],
            "options": [{ "key": "graph", "kind": "switch", "title": "Graph", "default": true }]
        })).unwrap()
    }

    #[test]
    fn duplicate_and_cross_surface_copies_are_independent() {
        let types = [example()];
        let mut w = new_widget(&types, &[], "pulse", false, None).unwrap();
        w.screen = "DP-2".into();
        w.spot = "busy".into();
        w.x = 0.99;
        widgets::set(&mut w, &types, "graph", json!(false)).unwrap();
        let mut all = vec![w.clone()];
        let clone = new_widget(&types, &all, "pulse", false, Some(&w)).unwrap();
        assert_eq!((&clone.screen, &clone.spot, &clone.set), (&w.screen, &w.spot, &w.set));
        assert!(clone.x < w.x);
        all.push(clone);
        let mut game = new_widget(&types, &all, "pulse", true, Some(&w)).unwrap();
        assert_eq!((game.screen.as_str(), game.id.as_str(), game.spot.as_str()), (GAME, "pulse-3", "free"));
        assert_eq!(game.set, w.set);
        game.set.remove("graph");
        assert_eq!(value(&game, &types, "graph"), true);
        assert_eq!(value(&w, &types, "graph"), false);
        game.pin = true;
        game.through = true;
        game.away = true;
        let back = new_widget(&types, &all, "pulse", false, Some(&game)).unwrap();
        assert!(back.screen.is_empty() && !back.pin && !back.through && !back.away);
    }

    #[test]
    fn find_by_tags_and_instance_but_skip_broken_widgets() {
        let mut t = example();
        assert!(matches(Some(&t), "pulse-2", "system processor pulse-2"));
        assert!(!matches(Some(&t), "pulse-2", "memory pulse-3"));
        t.broken = Some("bad bounds".into());
        assert!(new_widget(&[t], &[], "pulse", true, None).is_err());
    }

    #[test]
    fn moving_a_tab_or_layer_skips_the_other_surface() {
        let widget = |id: &str, screen: &str| Widget { id: id.into(), screen: screen.into(), ..Widget::default() };
        let mut all = [widget("a", ""), widget("b", GAME), widget("c", "DP-1"), widget("d", GAME)];
        assert_eq!(order(&all, false), [2, 0]);
        assert_eq!(order(&all, true), [1, 3]);
        assert!(!reorder(&mut all, "b", true));
        assert!(reorder(&mut all, "d", true));
        assert_eq!(all.each_ref().map(|w| w.id.as_str()), ["a", "d", "c", "b"]);
        assert!(reorder(&mut all, "c", false));
        assert_eq!(all.each_ref().map(|w| w.id.as_str()), ["c", "d", "a", "b"]);
        assert!(!reorder(&mut all, "c", false));
    }
}
