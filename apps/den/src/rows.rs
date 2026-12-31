//! Pages made from the catalogue: a card for each section, a row for each
//! setting, and the control that fits its kind.

use fur_ui::holo::Panel;
use crate::app::{Den, Message, Page};
use crate::extras;
use den_core::settings::{Kind, PAGES, Setting, catalog::places};
use fur_ui::motion::{ease_in_out, progress};
use fur_ui::picker::Picker;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press, scroll, slide, thin, toggle};
use fur_ui::{FONT, Skin, fade, hex};
use iced::widget::{button, column, container, mouse_area, row, space, text, text_input};
use iced::{Border, Center, Fill, Padding};
use serde_json::{Value, json};
use std::time::Duration;

pub fn title_of(page: &str) -> &str {
    PAGES.iter().find(|(p, _)| *p == page).map_or("Everything", |(_, n)| n)
}

/// Small words over large ones, and a place to drag the window.
pub fn heading<'a>(den: &Den, small: &str, large: &'a str) -> El<'a, Message> {
    let (a, k) = den.arriving(0);
    mouse_area(arrive(k, a, container(column![caps(small, k.second), gap(10), thin(large, 32.0, k.fg)]).width(Fill))).on_press(Message::Drag).into()
}

pub fn page<'a>(den: &'a Den, inside: impl Into<El<'a, Message>>) -> El<'a, Message> {
    scroll(den.skin(), container(container(inside).max_width(980)).padding(Padding { top: 38.0, bottom: 70.0, left: 46.0, right: 46.0 }).width(Fill))
}

fn show(v: f64, step: f64, unit: &str) -> String {
    let n = if step.fract() == 0.0 { format!("{v:.0}") } else if (step * 10.0).fract() == 0.0 { format!("{v:.1}") } else { format!("{v:.2}") };
    if unit.is_empty() { n } else if unit == "%" || unit == "x" { format!("{n}{unit}") } else { format!("{n} {unit}") }
}

#[test]
fn scroll_speed_shows_quarter_steps() {
    assert_eq!(show(1.25, 0.25, "x"), "1.25x");
    assert_eq!(show(1.75, 0.25, "x"), "1.75x");
    assert_eq!(show(1.5, 0.1, "x"), "1.5x");
    assert_eq!(show(120.0, 1.0, "fps"), "120 fps");
}

fn control<'a>(den: &'a Den, s: &Setting, v: Value, k: Skin) -> (El<'a, Message>, bool) {
    let id = s.id.clone();
    match &s.kind {
        Kind::Switch => {
            let on = v.as_bool().unwrap_or(false);
            (toggle(k, on, Some(Message::Set(id, json!(!on)))), false)
        }
        Kind::Number { min, max, step, unit } => {
            let n = v.as_f64().unwrap_or(*min);
            let bar = slide(k, (*min, *max, *step), n, move |n| Message::Set(id.clone(), json!(n)));
            if unit == "fps" && matches!(s.page, "performance" | "gaming") {
                let id = s.id.clone();
                let draft = den.texts.get(&id);
                let value = draft.cloned().unwrap_or_else(|| format!("{n:.0}"));
                let field = text_input("FPS", &value)
                    .on_input(move |t| Message::Draft(id.clone(), t))
                    .on_submit(Message::Commit(s.id.clone()))
                    .width(56).size(13).font(FONT).padding([6, 9]).style(input_style(k));
                let end = if draft.is_some() {
                    press(k, Tone::Main, icon::CHECK, "", Some(Message::Commit(s.id.clone())))
                } else { label("fps", 12.0, k.dim) };
                return (row![container(bar).width(190), field, container(end).width(46)].spacing(12).align_y(Center).into(), den.size.width < 945.0);
            }
            (row![container(bar).width(210), container(label(show(n, *step, unit), 13.0, k.fg)).width(94).align_x(iced::Right)].spacing(12).align_y(Center).into(), false)
        }
        Kind::Choice { of } => {
            let of = of.clone();
            let needed = of.iter().map(|(_, name)| 38 + name.chars().count() * 9).sum::<usize>() as f32;
            let long = needed > (den.size.width - crate::app::NAV - 410.0).clamp(215.0, 530.0);
            let pills = row(of.into_iter().map(|(o, name)| press(k, if o == v { Tone::Main } else { Tone::Quiet }, "", &name, Some(Message::Set(id.clone(), o)))));
            (if long { pills.spacing(4).wrap().vertical_spacing(4).into() } else { pills.spacing(2).into() }, long)
        }
        // Drawn, not typed, on the page of the tuner.
        Kind::Curve => (press(k, Tone::Quiet, "", "Draw it", Some(Message::Go(Page::Performance))), false),
        Kind::Color => {
            let c = fade(hex(v.as_str().unwrap_or_default()), k.fg.a);
            let ball = container(space()).width(46).height(24).style(move |_| container::Style { background: Some(c.into()), border: Border { color: fade(k.fg, 0.7), width: 1.5, radius: fur_ui::round(99.0).into() }, ..Default::default() });
            let code = label(v.as_str().unwrap_or("").chars().take(7).collect::<String>(), 13.0, k.dim);
            (button(row![code, ball].spacing(12).align_y(Center)).padding(0).on_press(Message::OpenColor(id)).style(|_, _| button::Style::default()).into(), false)
        }
        Kind::Text { .. } | Kind::Places => {
            let (hint, wide) = if let Kind::Text { hint } = &s.kind { (hint.as_str(), hint.len() > 24 || s.id.ends_with("Prompt")) } else { ("Dallas, Texas (TX); Oslo, Norway", true) };
            let kept = if s.kind == Kind::Places { places(&v) } else { v.as_str().unwrap_or_default().to_owned() };
            let draft = den.texts.get(&s.id).cloned();
            let changed = draft.as_ref().is_some_and(|d| *d != kept);
            let (i, j) = (id.clone(), id.clone());
            let field = text_input(hint, &draft.unwrap_or(kept)).on_input(move |t| Message::Draft(i.clone(), t)).on_submit(Message::Commit(j)).width(if wide { Fill } else { 210.into() }).size(13).font(FONT).padding([7, 11]).style(input_style(k));
            (row![field, press(k, if changed { Tone::Main } else { Tone::Quiet }, icon::CHECK, "", changed.then_some(Message::Commit(id)))].spacing(6).align_y(Center).into(), wide)
        }
    }
}

pub fn setting<'a>(den: &'a Den, s: &Setting, k: Skin) -> El<'a, Message> {
    line(den, s, den.store.get(&s.id), den.store.is_set(&s.id), k)
}

/// A row for anything that can be described as a setting.
pub fn line<'a>(den: &'a Den, s: &Setting, v: Value, set: bool, k: Skin) -> El<'a, Message> {
    let mut name = row![label(s.title.clone(), 14.0, k.fg)].spacing(9).align_y(Center);
    if set {
        name = name.push(iced::widget::tooltip(
            button(text(icon::RESET).size(14).font(fur_ui::MONO)).padding([0, 3]).on_press(Message::Reset(s.id.clone())).style(fur_ui::widgets::press_style(k, Tone::Quiet)),
            container(label("Back to the default", 11.0, k.fg)).padding([6, 11]).panel(k, 10.0),
            iced::widget::tooltip::Position::Top,
        ));
    }
    let words = column![name].push((!s.help.is_empty()).then(|| text(s.help.clone()).size(11).font(FONT).color(k.dim).line_height(1.4))).spacing(3);
    let (control, below) = control(den, s, v, k);
    let control = if let Some(sound) = extras::preview(den, &s.id, k) {
        row![sound, control].spacing(20).align_y(Center).into()
    } else {
        control
    };
    let mut all = if below { column![words, gap(9), control] } else { column![row![container(words).width(Fill), control].spacing(20).align_y(Center)] };
    if let Some(c) = den.color.as_ref().filter(|c| c.id == s.id) {
        let mut parts = column![gap(12), Picker { at: c.at, skin: k, on_change: Message::PickColor }.view(190.0)];
        if c.alpha.is_some() {
            let a = c.alpha.unwrap_or(1.0) as f64;
            parts = parts.push(gap(10)).push(row![label("See-through", 12.0, k.dim), slide(k, (0.0, 1.0, 0.01), a, Message::Alpha)].spacing(16).align_y(Center));
        }
        all = all.push(container(parts).max_width(420));
    }
    // Found by searching: it glows for a moment.
    let lit = den.pulse.as_ref().filter(|(id, _)| *id == s.id).map_or(0.0, |(_, t)| 1.0 - ease_in_out(progress(*t, den.now, Duration::from_millis(2400))));
    container(all)
        .id(format!("row-{}", s.id))
        .padding([11, 18])
        .width(Fill)
        .style(move |_| container::Style { background: Some(fade(k.accent, 0.20 * lit).into()), border: Border { color: fade(k.accent, lit), width: 1.0, radius: fur_ui::round(14.0).into() }, ..Default::default() })
        .into()
}

/// The sections of one page, with the deep settings folded away.
pub fn sections<'a>(den: &'a Den, page: &str, first: usize) -> El<'a, Message> {
    sections_where(den, page, first, |_| true)
}

pub fn sections_where<'a>(den: &'a Den, page: &str, first: usize, include: impl Fn(&Setting) -> bool) -> El<'a, Message> {
    let all: Vec<&Setting> = den.store.all.iter().filter(|s| s.page == page && include(s)).collect();
    let mut names: Vec<&'static str> = vec![];
    all.iter().for_each(|s| if !names.contains(&s.section) { names.push(s.section) });
    let mut out = column![].spacing(20);
    for (i, name) in names.into_iter().filter(|n| {
        let on = |name| den.store.plugins().get(name) == Some(&true);
        (*n != "Vortex" || on("vortex")) && (*n != "Key sounds" || on("keysounds"))
    }).enumerate() {
        let (a, k) = den.arriving(first + i * 2);
        let open = den.more.contains(name);
        let of = || all.iter().filter(|s| s.section == name);
        let deep = of().filter(|s| s.deep).count();
        let mut card = column(of().filter(|s| open || !s.deep).map(|s| setting(den, s, k)));
        if deep > 0 {
            let words = if open { "Less".to_owned() } else { format!("{deep} more") };
            card = card.push(container(press(k, Tone::Quiet, if open { icon::LESS } else { icon::MORE }, &words, Some(Message::More(name)))).padding([4, 3]));
        }
        out = out.push(arrive(k, a, column![container(caps(name, k.second)).padding([0, 18]), gap(9), container(card).padding(7).width(Fill).panel(k, 22.0)]));
    }
    out.into()
}

pub fn view<'a>(den: &'a Den, name: &'a str) -> El<'a, Message> {
    let large = match name {
        "windows" => "Shape, glass and focus",
        "bar" => "At the edges of your screens",
        "hologram" => "Light and motion",
        "fyzen" => "Your file manager",
        "terminal" => "Where you type",
        "island" => "What matters now",
        "launcher" => "Finding things",
        "sidebars" => "Left and right",
        "widgets" => "Wallpaper and clock",
        "alerts" => "What tells you things",
        _ => "Hands on",
    };
    let mut out = column![heading(den, title_of(name), large), gap(22)];
    if name == "hologram" {
        out = out.push(crate::appearance::preview(den)).push(gap(20));
    } else if name == "fyzen" {
        out = out.push(crate::fyzen::card(den)).push(gap(20));
    } else if name == "bar" {
        out = out.push(panels(den)).push(gap(20));
    }
    out = out.push(sections(den, name, 2));
    if name == "hologram" && let Some(voice) = &den.voice {
        let (a, k) = den.arriving(12);
        let words = voice.as_ref().map_or_else(|e| format!("Voice: {e}"), |v| format!("Voice: {}", if *v == den_core::voice::Engine::Piper { "Piper" } else { "eSpeak" }));
        let hear = press(k, Tone::Quiet, "", "Hear the voice", voice.is_ok().then_some(Message::Own(&["voice", "say", "Good evening. All systems are ready."])));
        let play = press(k, Tone::Main, "", "Play the startup", Some(Message::Own(&["startup"])));
        let line = row![container(label(words, 12.0, k.dim)).width(iced::Fill), hear, play].spacing(8).align_y(iced::Center);
        out = out.push(gap(20)).push(arrive(k, a, container(line).padding([14, 20]).width(iced::Fill).panel(k, 18.0)));
    }
    page(den, out)
}

/// What is there, and the way to the editor: panels are arranged where they are.
fn panels(den: &Den) -> El<'_, Message> {
    let (a, k) = den.arriving(1);
    let names: Vec<&str> = den.store.panels().panels.iter().map(|p| p.name.as_str()).collect();
    let words = column![
        label(if names.is_empty() { "No panels yet".to_owned() } else { names.join(", ") }, 16.0, k.fg),
        text("Drag parts around, add panels to any edge, and set each one up right where it is.").size(11).font(FONT).color(k.dim).line_height(1.4),
    ].spacing(4);
    let edit = press(k, Tone::Main, "\u{F03EB}", "Edit panels", Some(Message::Own(&["panel", "edit"])));
    arrive(k, a, container(row![container(words).width(Fill), edit].spacing(20).align_y(Center)).padding([18, 22]).width(Fill).panel(k, 22.0))
}

/// Every option Hyprland has. Long, so it begins with what was changed.
pub fn everything(den: &Den) -> El<'_, Message> {
    let (_, k) = den.arriving(1);
    let words = den.filter.trim();
    let hits: Vec<&Setting> = if words.is_empty() {
        let changed = den.store.all.iter().filter(|s| s.id.starts_with("hypr:") && den.store.is_set(&s.id));
        changed.chain(den.store.all.iter().filter(|s| s.page == "everything" && !den.store.is_set(&s.id))).take(40).collect()
    } else {
        den.store.search(words).into_iter().filter(|s| s.id.starts_with("hypr:")).take(60).collect()
    };
    let total = den.store.all.iter().filter(|s| s.id.starts_with("hypr:")).count();
    let search = text_input("blur, cursor, tearing…", &den.filter).id("filter").on_input(Message::Filter).size(15).font(FONT).padding([11, 14]).style(input_style(k));
    let note = if words.is_empty() { format!("{total} options. The ones you changed come first; type to find any other.") } else { format!("{} found", hits.len()) };
    let list = column(hits.into_iter().map(|s| column![setting(den, s, k), container(label(s.id.trim_start_matches("hypr:"), 10.0, fade(k.dim, 0.6))).padding(Padding { left: 18.0, bottom: 6.0, ..Padding::ZERO })].into()));
    page(den, column![heading(den, "Everything", "All of Hyprland"), gap(22), search, gap(8), label(note, 12.0, k.dim), gap(14), container(list).padding(7).width(Fill).panel(k, 22.0)])
}

/// What the search window can lead to.
#[derive(Clone, Debug, PartialEq)]
pub enum Hit {
    Page(Page, &'static str),
    Setting(String),
    Theme(String),
}

pub fn hits(den: &Den, query: &str) -> Vec<Hit> {
    let q = query.trim().to_lowercase();
    let pages = crate::app::NAV_ITEMS.iter().flat_map(|(_, items)| items.iter()).filter(|(_, _, n)| q.is_empty() || n.to_lowercase().starts_with(&q) || (*n == "Panels" && ["bar", "dock"].iter().any(|old| old.starts_with(&q)))).map(|(p, _, n)| Hit::Page(*p, n));
    let themes = den.packs.iter().filter(|p| !p.auto && !q.is_empty() && (p.title.to_lowercase().starts_with(&q) || "theme".starts_with(&q))).map(|p| Hit::Theme(p.name.clone()));
    let settings = den.store.search(&q).into_iter().map(|s| Hit::Setting(s.id.clone()));
    pages.take(if q.is_empty() { 9 } else { 3 }).chain(themes.take(3)).chain(settings).take(9).collect()
}

pub fn hit<'a>(den: &'a Den, h: &Hit, k: Skin, on: bool, i: usize) -> El<'a, Message> {
    let (name, place, value) = match h {
        Hit::Page(_, n) => ((*n).to_owned(), "Page".to_owned(), String::new()),
        Hit::Theme(n) => (den.packs.iter().find(|p| p.name == *n).map_or(String::new(), |p| format!("Wear {}", p.title)), "Theme".into(), String::new()),
        Hit::Setting(id) => {
            let Some(s) = den.store.setting(id) else { return space().into() };
            let v = den.store.get(id);
            let v = match &s.kind {
                Kind::Switch => if v == json!(true) { "on".into() } else { "off".into() },
                Kind::Number { step, unit, .. } => v.as_f64().map(|n| show(n, *step, unit)).unwrap_or_default(),
                Kind::Choice { of } => of.iter().find(|(o, _)| *o == v).map(|(_, n)| n.clone()).unwrap_or_default(),
                _ => v.as_str().unwrap_or_default().chars().take(18).collect(),
            };
            (s.title.clone(), if s.page == "everything" { "Everything".into() } else { format!("{} › {}", title_of(s.page), s.section) }, v)
        }
    };
    let line = row![column![label(name, 14.0, if on { k.accent } else { k.fg }), label(place, 10.0, k.dim)].spacing(2), space().width(Fill), label(value, 12.0, k.dim)].align_y(Center);
    button(line)
        .width(Fill)
        .padding([8, 14])
        .on_press(Message::Jump(i))
        .style(move |_, s| button::Style { background: Some(fade(k.accent, if on { 0.14 } else if s == button::Status::Hovered { 0.06 } else { 0.0 }).into()), border: Border { radius: fur_ui::round(12.0).into(), ..Default::default() }, ..Default::default() })
        .into()
}

/// A picked colour, with the see-through part if the setting had one.
pub fn color_value(c: iced::Color, alpha: Option<f32>) -> Value {
    let base = fur_ui::to_hex(c);
    match alpha {
        Some(a) => format!("{base}{:02X}", (a.clamp(0.0, 1.0) * 255.0).round() as u8).into(),
        None => base.into(),
    }
}
