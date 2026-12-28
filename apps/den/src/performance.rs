//! Frame rate limits, real-time CPU readings and the response curve editor.

use crate::app::{Den, Message as M};
use crate::rows::{heading, page, sections_where};
use den_core::settings::Store;
use den_core::tuner::{self, Follow, MOST_POINTS, PARTS, PRESETS, Point, Tuner};
use fur_ui::fan::{Edit, Fan, within};
use fur_ui::gauge::Ring;
use fur_ui::holo::Panel;
use fur_ui::motion::Spring;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, label, press, slide, thin, toggle};
use fur_ui::{Skin, fade};
use iced::widget::{button, column, container, row, space, stack, text};
use iced::{Border, Center, Fill};
use serde_json::json;

#[derive(Clone, Debug)]
pub enum Message {
    /// Whose curve: nothing is the one for everything.
    Part(Option<usize>),
    Mode(usize, &'static str),
    Edit(Edit),
    Preset(usize),
    CopyShared,
    Look,
}

pub struct State {
    pub part: Option<usize>,
    pub chosen: usize,
    /// Whether `den watch` is at work.
    pub alive: bool,
    /// The load, and the load as the curves see it.
    pub load: [Spring; 2],
    pub refresh: f64,
    pub window_level: f64,
    /// Nobody is told to do without fine detail.
    pub detail: bool,
}

impl Default for State {
    fn default() -> Self {
        let live = tuner::levels();
        Self {
            part: None,
            chosen: 2,
            alive: false,
            load: [Spring::calm(0.0); 2],
            refresh: live.hz(),
            detail: !live.windows_plain,
            window_level: live.levels.get("Windows").copied().unwrap_or(100.0),
        }
    }
}

fn curve_id(part: Option<usize>) -> String {
    format!("desktop:tunerCurve{}", part.map_or("", |i| PARTS[i].0))
}

fn points(store: &Store, part: Option<usize>) -> Vec<Point> {
    tuner::from_json(&store.get(&curve_id(part))).unwrap_or_else(|_| tuner::BALANCED.to_vec())
}

/// A curve after an edit, and the point that is meant then.
pub(crate) fn edited(mut all: Vec<Point>, chosen: usize, e: Edit) -> (Vec<Point>, usize) {
    match e {
        Edit::Choose(i) => return (all, i),
        Edit::Move(i, to) if i < all.len() => {
            all[i] = within(&all, i, to);
            return (all, i);
        }
        Edit::Add(p) if all.len() < MOST_POINTS && all.iter().all(|q| q.0 != p.0) => {
            let i = all.iter().filter(|q| q.0 < p.0).count();
            all.insert(i, p);
            return (all, i);
        }
        Edit::Remove(i) if i < all.len() && all.len() > 1 => {
            all.remove(i);
        }
        _ => {}
    }
    let last = all.len() - 1;
    (all, chosen.min(last))
}

impl Den {
    pub fn perform(&mut self, m: Message) {
        let part = self.perf.part;
        let result = match m {
            Message::Look => {
                let now = tuner::now();
                let first = !self.perf.alive;
                self.perf.alive = now.is_some();
                if let Some(n) = now {
                    for (s, v) in self.perf.load.iter_mut().zip([n.load, n.held]) {
                        s.target = v as f32;
                        if first || !self.motion.on {
                            s.finish()
                        }
                    }
                }
                return;
            }
            Message::Part(p) => {
                self.perf.part = p;
                self.perf.chosen = self.perf.chosen.min(points(&self.store, p).len() - 1);
                return;
            }
            Message::Mode(i, how) => {
                // One of its own begins as what it followed until now.
                let own = curve_id(Some(i));
                let mut set = vec![(format!("desktop:tuner{}", PARTS[i].0), json!(how))];
                if how == "own" && self.store.desktop_value(own.trim_start_matches("desktop:")).is_null() {
                    set.push((own, tuner::to_json(&points(&self.store, None))));
                }
                self.store.set_several(&format!("Curve for {}", PARTS[i].1.to_lowercase()), &set)
            }
            Message::Edit(e) => {
                let old = points(&self.store, part);
                let (new, chosen) = edited(old.clone(), self.perf.chosen, e);
                self.perf.chosen = chosen;
                if new == old {
                    return;
                }
                self.store.set(&curve_id(part), tuner::to_json(&new))
            }
            Message::Preset(i) => {
                self.perf.chosen = self.perf.chosen.min(PRESETS[i].1.len() - 1);
                self.store.set(&curve_id(part), tuner::to_json(PRESETS[i].1))
            }
            Message::CopyShared => {
                let shared = points(&self.store, None);
                self.perf.chosen = self.perf.chosen.min(shared.len() - 1);
                self.store.set(&curve_id(part), tuner::to_json(&shared))
            }
        };
        self.changed(result);
    }

    /// Frames a second of a part when nothing holds it back.
    fn full(&self, part: usize) -> f64 {
        tuner::full(&self.store, PARTS[part].2, self.perf.refresh)
    }
}

fn send(m: Message) -> M {
    M::Perform(m)
}

/// One of the parts: whose curve is shown, and how fast it runs now.
fn tab<'a>(k: Skin, on: bool, name: &'a str, below: String, tone: iced::Color, m: Message) -> El<'a, M> {
    button(column![label(name, 12.0, if on { k.accent } else { k.fg }), label(below, 11.0, tone)].spacing(4))
        .padding([9, 13])
        .on_press(send(m))
        .style(move |_, s| button::Style {
            background: Some(
                fade(
                    k.accent,
                    if on {
                        0.13
                    } else if s == button::Status::Hovered {
                        0.07
                    } else {
                        0.02
                    },
                )
                .into(),
            ),
            border: Border {
                color: fade(if on { k.accent } else { k.line }, if on { 0.8 } else { 0.4 }),
                width: 1.0,
                radius: fur_ui::round(12.0).into(),
            },
            ..Default::default()
        })
        .into()
}

pub fn view(den: &Den) -> El<'_, M> {
    let (t, p) = (Tuner::read(&den.store), &den.perf);
    let [load, held] = p.load.map(|s| s.value.clamp(0.0, 100.0));
    let input = f64::from(p.load[1].target);
    let level = |i: usize| if p.alive { t.level(i, input) } else { 100.0 };
    let shown = |i: usize| t.fps(den.full(i), level(i));

    // Now.
    let (a, k) = den.arriving(1);
    let all = t.on.then(|| t.scale(&t.shared, input));
    let what = match t.watch.as_str() {
        "core" => "Busiest core",
        "heat" => "CPU temperature",
        _ => "CPU usage",
    };
    let (large, small) = match all {
        None => ("Automatic tuning off".to_owned(), "Your fixed frame rate limits still apply.".to_owned()),
        Some(_) if !p.alive => ("Waiting for a reading".into(), "Den samples the processor while the shell is running.".into()),
        Some(_) if t.watch == "heat" && load == 0.0 => {
            ("Temperature unavailable".into(), "Choose CPU usage or busiest core below.".into())
        }
        Some(l) => (
            format!("Shared rate   {l:.0}%"),
            format!(
                "{} at {input:.0}{} after smoothing. Display refresh {:.0} Hz.",
                if t.watch == "heat" { "Temperature" } else { "CPU load" },
                if t.watch == "heat" { " °C" } else { "%" },
                p.refresh
            ),
        ),
    };
    let ring = Ring { value: load / 100.0, size: 104.0, width: 3.4, segments: 32, skin: k, danger: load > 92.0 };
    let unit = if t.watch == "heat" { "\u{B0}C" } else { "%" };
    let number = column![thin(if t.on && p.alive { format!("{load:.0}") } else { "—".into() }, 25.0, k.fg), label(unit, 10.0, k.dim)]
        .align_x(Center);
    let words =
        column![caps(what, k.second), label(large, 18.0, k.fg), text(small).size(12).font(fur_ui::FONT).color(k.dim).line_height(1.4)]
            .spacing(6)
            .width(Fill);
    let switch = column![toggle(k, t.on, Some(M::Set("desktop:tuner".into(), json!(!t.on)))), label("Auto", 11.0, k.dim)]
        .spacing(5)
        .align_x(Center);
    let now = container(row![stack![ring.view(), container(number).center(104)], words, switch].spacing(24).align_y(Center))
        .padding([18, 24])
        .width(Fill)
        .panel(k, 22.0);
    let mut out = column![heading(den, "Performance", "Frame rates and CPU tuning"), gap(22), arrive(k, a, now), gap(24)];

    // The curves.
    let (a, k) = den.arriving(3);
    let mut tabs =
        vec![tab(k, p.part.is_none(), "Everything", all.map_or("off".into(), |l| format!("{l:.0} %")), k.dim, Message::Part(None))];
    for (i, (_, name, _)) in PARTS.iter().enumerate() {
        let fps = shown(i);
        let calm = level(i) < 100.0;
        tabs.push(tab(
            k,
            p.part == Some(i),
            name,
            if fps <= 0.0 { "still".into() } else { format!("{fps:.0} fps") },
            if calm { k.second } else { k.dim },
            Message::Part(Some(i)),
        ));
    }
    let mode = p.part.map(|i| match &t.parts[i] {
        Follow::Shared => "shared",
        Follow::Own(_) => "own",
        Follow::Never => "never",
    });
    let locked = mode.is_some_and(|m| m != "own");
    let curve = match mode {
        Some("never") => vec![(0.0, 100.0)],
        Some("own") => points(&den.store, p.part),
        _ => t.shared.clone(),
    };
    let mut card = column![row(tabs).spacing(8).wrap().vertical_spacing(8)].spacing(14);
    if let (Some(i), Some(mode)) = (p.part, mode) {
        let pill = |how: &'static str, words: &str| {
            press(k, if mode == how { Tone::Main } else { Tone::Quiet }, "", words, Some(send(Message::Mode(i, how))))
        };
        let copy = (mode == "own").then(|| press(k, Tone::Quiet, "", "Copy shared", Some(send(Message::CopyShared))));
        card = card.push(row![pill("shared", "Shared"), pill("own", "Own curve"), pill("never", "Fixed FPS"), copy].spacing(4).wrap());
    }
    let chosen = p.chosen.min(curve.len() - 1);
    let (x, y) = curve[chosen];
    let many = curve.len();
    let same = PRESETS.iter().position(|(_, c)| *c == curve);
    card = card.push(
        Fan {
            points: curve,
            chosen,
            steps: t.steps,
            now: (t.on && p.alive).then_some((load, held)),
            locked,
            most: MOST_POINTS,
            skin: if t.on { k } else { k.faded(0.6) },
            names: (if t.watch == "heat" { "°C" } else { "CPU %" }, "Frame rate %"),
            on_edit: |e| send(Message::Edit(e)),
        }
        .view(250.0),
    );
    if locked {
        card = card.push(label(
            if mode == Some("never") {
                "Uses the fixed FPS limit below at every load."
            } else {
                "Follows the shared curve. Choose Own curve to set independent points."
            },
            11.0,
            k.dim,
        ));
    } else {
        let line = |name, v: f64, set: fn(Point, f64) -> Point| {
            let suffix = if name == "Temperature" { "°C" } else { "%" };
            row![
                container(label(name, 12.0, k.dim)).width(96),
                slide(k, (0.0, 100.0, 1.0), v, move |v| send(Message::Edit(Edit::Move(chosen, set((x, y), v))))),
                container(label(format!("{v:.0} {suffix}"), 12.0, k.fg)).width(52).align_x(iced::Right)
            ]
            .spacing(12)
            .align_y(Center)
        };
        let remove = press(k, Tone::Quiet, icon::TRASH, "Remove point", (many > 1).then(|| send(Message::Edit(Edit::Remove(chosen)))));
        card = card
            .push(
                row![
                    column![
                        line(if t.watch == "heat" { "Temperature" } else { "CPU load" }, x, |p, v| (v, p.1)),
                        line("Frame rate", y, |p, v| (p.0, v))
                    ]
                    .spacing(8)
                    .width(Fill),
                    remove
                ]
                .spacing(18)
                .align_y(Center),
            )
            .push(
                row(PRESETS.iter().enumerate().map(|(i, (name, _))| {
                    press(k, if same == Some(i) { Tone::Main } else { Tone::Quiet }, "", name, Some(send(Message::Preset(i))))
                }))
                .spacing(2)
                .wrap(),
            )
            .push(label(
                "Click to add a point, drag to move it or right-click to remove it. Use arrow keys for fine adjustments.",
                11.0,
                k.dim,
            ));
    }
    let title = row![
        caps("Response curve", k.second),
        space().width(Fill),
        label("Dashed line · current reading    Dot · smoothed reading", 10.0, k.dim)
    ]
    .align_y(Center);
    let curves = column![
        container(title).padding([0, 18]),
        gap(9),
        container(container(card).padding(18).width(Fill).panel(k, 22.0)).id("row-desktop:tunerCurve")
    ];
    out = out.push(arrive(k, a, curves)).push(gap(24));

    let vortex = den.store.plugins().get("vortex") == Some(&true);
    let rest = sections_where(den, "performance", 5, move |s| {
        s.section != "Curves" && s.id != "desktop:tuner" && (vortex || !s.id.starts_with("hypr:plugin:vortex"))
    });
    let note = "The tabs show target frame rates. Battery, game and visibility settings can reduce them further. Hyprland controls workspace transitions and window movement separately.";
    page(
        den,
        out.push(rest)
            .push(gap(14))
            .push(container(text(note).size(11).font(fur_ui::FONT).color(k.dim).line_height(1.4)).padding([0, 18])),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn points_come_and_go() {
        let all = || tuner::BALANCED.to_vec();
        let (c, i) = edited(all(), 0, Edit::Add((55.0, 90.0)));
        assert_eq!((c.len(), i, c[2]), (6, 2, (55.0, 90.0)));
        assert_eq!(edited(all(), 1, Edit::Add((40.0, 3.0))), (all(), 1), "there is one already");
        let (c, i) = edited(all(), 4, Edit::Remove(4));
        assert_eq!((c.len(), i), (4, 3));
        assert_eq!(edited(vec![(5.0, 5.0)], 0, Edit::Remove(0)).0.len(), 1, "the last one stays");
        let (c, _) = edited(all(), 0, Edit::Move(1, (99.0, 40.0)));
        assert_eq!(c[1], (69.0, 40.0), "none passes the next");
        assert_eq!(edited(all(), 0, Edit::Move(9, (1.0, 1.0))).0, all());
        let mut many = all();
        for x in 1..60 {
            many = edited(many, 0, Edit::Add((f64::from(x), 50.0))).0
        }
        assert_eq!(many.len(), MOST_POINTS);
        assert!(tuner::from_json(&tuner::to_json(&many)).is_ok());
    }
}
