//! What single programs do: float, open somewhere, look different.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page};
use den_core::rules::{Edit, SIZES, without};
use den_core::settings::desk::{EFFECTS, Rule};
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press, slide};
use fur_ui::{FONT, Skin};
use iced::widget::{column, container, row, space, text_input};
use iced::{Center, Fill};
use serde_json::{Value, json};

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Windows(Vec<(String, String)>),
    Edit(Edit),
    Typed(String),
}

#[derive(Default)]
pub struct State {
    /// Class and title of what is open.
    pub windows: Vec<(String, String)>,
    pub typed: String,
}

fn add(app: &str) -> M {
    send(Message::Edit(Edit::Add { app: app.into() }))
}

fn effect(at: usize, name: &str, value: Value) -> M {
    send(Message::Edit(Edit::Effect { at, name: name.into(), value }))
}

fn send(m: Message) -> M {
    M::Rules(m)
}

fn card<'a>(i: usize, r: &'a Rule, k: Skin) -> El<'a, M> {
    let has = |e: &str| r.effects.get(e);
    let switches = row(EFFECTS[..10].iter().map(|(e, name)| {
        let on = has(e) == Some(&json!(true));
        press(k, if on { Tone::Main } else { Tone::Quiet }, "", name, Some(effect(i, e, json!(!on))))
    }))
    .wrap()
    .vertical_spacing(2);
    let there = has("workspace").and_then(Value::as_str).unwrap_or_default();
    let places = row(std::iter::once(("", "Any")).chain([("1", "1"), ("2", "2"), ("3", "3"), ("4", "4"), ("5", "5"), ("6", "6"), ("7", "7"), ("8", "8"), ("9", "9"), ("special", "Scratchpad")]).map(|(v, n)| {
        press(k, if there == v { Tone::Main } else { Tone::Quiet }, "", n, Some(effect(i, "workspace", if v.is_empty() { Value::Null } else { json!(v) })))
    }))
    .wrap();
    let solid = has("opacity").and_then(Value::as_str).and_then(|s| s.parse::<f64>().ok());
    let round = has("rounding").and_then(Value::as_f64);
    let size = has("size").and_then(Value::as_array).and_then(|a| Some((a.first()?.as_i64()?, a.get(1)?.as_i64()?)));
    let line = |name: &'static str, control: El<'a, M>, value: String| row![container(label(name, 12.0, k.dim)).width(104), container(control).width(Fill), container(label(value, 12.0, k.fg)).width(70)].spacing(14).align_y(Center);
    let sizes = row(std::iter::once((None, "Its own")).chain(SIZES.map(|(n, [w, h])| (Some((w, h)), n))).map(|(s, n)| {
        press(k, if s == size { Tone::Main } else { Tone::Quiet }, "", n, Some(effect(i, "size", s.map_or(Value::Null, |(w, h)| json!([w, h])))))
    }));
    let title = text_input("only when its title has…", &r.title).on_input(move |title| send(Message::Edit(Edit::Title { at: i, title }))).size(12).font(FONT).padding([6, 10]).width(230).style(input_style(k));
    container(column![
        row![label(r.app.as_str(), 16.0, k.fg), space().width(Fill), title, press(k, Tone::Danger, icon::TRASH, "", Some(send(Message::Edit(Edit::Remove { at: i }))))].spacing(10).align_y(Center),
        gap(8),
        switches,
        gap(10),
        line("Opens on", places.into(), String::new()),
        gap(4),
        line("Size", sizes.into(), String::new()),
        gap(8),
        line("Opacity", slide(k, (0.2, 1.0, 0.01), solid.unwrap_or(1.0), move |v| effect(i, "opacity", if v >= 0.995 { Value::Null } else { json!(format!("{v:.2}")) })), solid.map_or("solid".into(), |s| format!("{s:.2}"))),
        gap(8),
        line("Corners", slide(k, (-1.0, 40.0, 1.0), round.unwrap_or(-1.0), move |v| effect(i, "rounding", if v < 0.0 { Value::Null } else { json!(v as i64) })), round.map_or("as others".into(), |r| format!("{r:.0} px"))),
    ])
    .padding([18, 22])
    .width(Fill)
    .panel(k, 22.0)
    .into()
}

pub fn view(den: &Den) -> El<'_, M> {
    let (a, k) = den.arriving(1);
    let rules = den.store.rules();
    let pills = row(without(&den.rules.windows, rules).into_iter().map(|c| press(k, Tone::Quiet, icon::PLUS, c.rsplit('.').next().unwrap_or(c), Some(add(c))))).wrap().vertical_spacing(2);
    let typed = den.rules.typed.as_str();
    let other = text_input("or type its class…", typed).on_input(|t| send(Message::Typed(t))).on_submit(add(typed)).size(13).font(FONT).padding([8, 12]).width(260).style(input_style(k));
    let more = container(column![caps("Add a rule for something open now", k.dim), gap(8), pills, gap(10), row![other, press(k, Tone::Quiet, icon::PLUS, "Add", (!typed.trim().is_empty()).then_some(add(typed)))].spacing(8).align_y(Center)]).padding([18, 22]).width(Fill).panel(k, 22.0);
    let mut out = column![heading(den, "App rules", "House rules"), gap(8), label("They count for windows opened from now on.", 12.0, k.dim), gap(22), arrive(k, a, more), gap(18)].spacing(0);
    for (i, r) in rules.iter().enumerate().rev() {
        let (a, k) = den.arriving(2 + rules.len() - i);
        out = out.push(arrive(k, a, card(i, r, k))).push(gap(14));
    }
    page(den, out)
}
