//! How things move: whole styles, every animation on its own, and effects.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page, sections_where};
use crate::plugs;
use den_core::settings::desk::{ANIMS, Anim, Curve, styles};
use fur_ui::curve::{Editor, Film};
use fur_ui::effect::{COUNT, Preview, SURPRISE, Timing};
use fur_ui::widgets::{El, Tone, arrive, caps, gap, label, press, slide, toggle};
use fur_ui::{fade, mix};
use iced::widget::{button, column, container, mouse_area, row, space, text};
use iced::{Border, Center, Fill, Shadow, Vector, mouse};
use std::collections::BTreeMap;
use std::sync::LazyLock;
use std::time::Instant;

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Style(usize),
    Choose(&'static str),
    On(bool),
    Time(f64),
    Curve(Curve),
    How(&'static str),
    /// A window effect, for opening, closing or both.
    Effect(i32, bool, bool),
    Replay,
    Pause,
    /// Everything slower or faster.
    Scale(f32),
}

pub struct State {
    pub chosen: &'static str,
    started: Instant,
    paused: Option<Instant>,
}

impl Default for State {
    fn default() -> Self {
        Self { chosen: "windowsIn", started: Instant::now(), paused: None }
    }
}

impl State {
    pub fn restart(&mut self, now: Instant) {
        self.started = now;
        self.paused = None;
    }

    pub fn pause(&mut self, now: Instant) {
        if let Some(at) = self.paused.take() {
            self.started += now.saturating_duration_since(at);
        } else {
            self.paused = Some(now);
        }
    }

    fn time(&self, now: Instant, fps: f32) -> f32 {
        let elapsed = self.paused.unwrap_or(now).saturating_duration_since(self.started).as_secs_f32();
        (elapsed * fps).floor() / fps
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    #[test]
    fn pause_preserves_the_frame_and_replay_resets_it() {
        let mut s = State::default();
        let start = s.started;
        let at = |ms| start + Duration::from_millis(ms);
        assert_eq!(s.time(at(49), 20.0), 0.0);
        assert_eq!(s.time(at(76), 20.0), 0.05);
        s.pause(at(510));
        assert_eq!(s.time(at(2110), 20.0), 0.5);
        s.pause(at(2110));
        assert_eq!(s.time(at(2360), 20.0), 0.75);
        s.restart(at(2410));
        assert_eq!(s.time(at(2410), 20.0), 0.0);
    }
}

const CURVES: [(&str, Curve); 7] = [
    ("Glide", Curve::Bezier([0.23, 1.0, 0.32, 1.0])),
    ("Even", Curve::Bezier([0.65, 0.0, 0.35, 1.0])),
    ("Straight", Curve::Bezier([0.5, 0.5, 0.5, 0.5])),
    ("Overshoot", Curve::Bezier([0.34, 1.45, 0.64, 1.0])),
    ("Spring", Curve::Spring([238.0, 24.0])),
    ("Bouncy", Curve::Spring([220.0, 13.0])),
    ("Rubber", Curve::Spring([160.0, 7.0])),
];

type Style = (&'static str, &'static str, BTreeMap<String, Anim>);
static STYLES: LazyLock<Vec<Style>> = LazyLock::new(styles);

/// Until something is chosen Hyprland is close to "Smooth".
fn current(den: &Den) -> &BTreeMap<String, Anim> {
    let kept = den.store.animations();
    if kept.is_empty() { &STYLES[0].2 } else { kept }
}

/// The new set after an edit, and what to call it when undoing.
pub fn edit(den: &Den, m: &Message) -> Option<(String, BTreeMap<String, Anim>)> {
    if let Message::Style(i) = m {
        let (name, _, set) = STYLES.get(*i)?;
        return Some((format!("{name} animations"), set.clone()));
    }
    let mut all = current(den).clone();
    if let Message::Scale(by) = m {
        all.values_mut().for_each(|a| a.time = (a.time * by).clamp(0.3, 30.0));
        return Some(("Animation speed".into(), all));
    }
    let a = all.get_mut(den.anim.chosen)?;
    match m {
        Message::On(on) => a.on = *on,
        Message::Time(t) => a.time = *t as f32,
        Message::Curve(c) => a.curve = *c,
        Message::How(s) => a.style = (*s).into(),
        _ => return None,
    }
    let name = ANIMS.iter().find(|x| x.0 == den.anim.chosen)?.1;
    Some((name.into(), all))
}

fn send(m: Message) -> M {
    M::Anim(m)
}

/// What each window effect does, in the order they are shown.
const EFFECTS: [(i32, &str); COUNT as usize] = [
    (7, "A line opens into a frame"), (8, "Points of light gather"), (9, "A bar reads it into being"), (10, "Opens from the centre"), (11, "Unfolds like an accordion"),
    (12, "Along glowing traces"), (13, "A quiet diagonal wipe"), (0, "Swirls into the core"), (1, "Eaten by a glowing edge"), (2, "Falls apart into grains"),
    (3, "A signal that breaks up"), (4, "Switched off like a tube"), (5, "Turns over, tile by tile"), (SURPRISE, "Another one each time"),
];

/// Every window effect, playing: opening, a moment there, and closing, with
/// the times, glow and colour that windows get.
fn effects(den: &Den) -> El<'_, M> {
    let number = |key: &str, or: f64| den.store.get(&format!("hypr:plugin:vortex:{key}")).as_f64().unwrap_or(or);
    let timing = Timing { open_ms: number("open_ms", 640.0) as f32, close_ms: number("close_ms", 420.0) as f32 };
    let (twist, glow) = (number("twist", 7.0) as f32, number("glow", 1.0) as f32);
    let (opens, closes) = (number("open_style", 7.0) as i32, number("close_style", 7.0) as i32);
    let t = den_core::tuner::Tuner::read(&den.store);
    let full = den_core::tuner::full(&den.store, "hypr:plugin:vortex:fps", den.perf.refresh);
    let fps = t.fps(full, if t.on { den.perf.window_level } else { 100.0 }) as f32;
    let playing = den.motion.on && fps > 0.0;
    let time = den.anim.time(den.now, fps.max(1.0));
    let detail = den.perf.detail && number("budget_us", 1500.0) > 0.0;
    let custom = "hypr:plugin:vortex:accent";
    let accent = den.store.is_set(custom).then(|| den.store.get(custom)).and_then(|v| v.as_str().map(fur_ui::hex));
    let names = den.store.setting("hypr:plugin:vortex:open_style").map(|s| &s.kind);
    let name = |i: i32| match names {
        Some(den_core::settings::Kind::Choice { of }) => of.iter().find(|(v, _)| *v == i).map_or("", |(_, n)| n.as_str()),
        _ => "",
    };
    let film = |slot: usize, open: i32, close: i32, mut skin: fur_ui::Skin| {
        if let Some(accent) = accent { skin.accent = accent; }
        Preview {
            slot, open, close, timing, twist, glow, skin, detail, zoom: 2.6,
            time: if playing { time + slot as f32 * 0.41 } else { timing.still() },
        }
    };
    let across = (((den.size.width - app::NAV - 92.0) / 220.0) as usize).clamp(2, 5);
    let mut grid = column![].spacing(14);
    for (r, line) in EFFECTS.chunks(across).enumerate() {
        let mut cells = row![].spacing(14);
        for (c, (i, about)) in line.iter().enumerate() {
            let (i, n) = (*i, r * across + c);
            let (a, k) = den.arriving(3 + n);
            let on = i == opens || i == closes;
            let key = format!("effect-{i}");
            let hot = den.hover.get(&key).map_or(0.0, |s| s.value.clamp(0.0, 1.0));
            let pill = |words, on: bool, m| press(k, if on { Tone::Main } else { Tone::Quiet }, "", words, Some(send(m)));
            let words = container(column![caps(name(i), if on { k.accent } else { k.fg }), label(*about, 10.0, k.dim)].spacing(3)).padding([4, 8]);
            let picture = mouse_area(column![film(n, i, i, k).view(104.0), gap(6), words].width(Fill)).on_press(send(Message::Effect(i, true, true))).interaction(mouse::Interaction::Pointer);
            let body = container(column![picture, gap(4), row![pill("Opens", i == opens, Message::Effect(i, true, false)), pill("Closes", i == closes, Message::Effect(i, false, true))].spacing(2)]).padding(9).width(Fill).style(move |_| container::Style {
                background: Some(fade(mix(k.bg, k.ink, 0.4), 0.75).into()),
                border: Border { color: if on { k.accent } else { mix(fade(k.line, 0.5), k.accent, hot) }, width: if on { 2.0 } else { 1.0 }, radius: fur_ui::round(20.0).into() },
                shadow: Shadow { color: fade(k.accent, if on { 0.25 } else { 0.25 * hot }), offset: Vector::ZERO, blur_radius: 22.0 },
                ..Default::default()
            });
            let card = mouse_area(body).on_enter(M::Hover(key.clone(), true)).on_exit(M::Hover(key, false));
            cells = cells.push(container(arrive(k, a, card)).width(Fill));
        }
        for _ in line.len()..across {
            cells = cells.push(space().width(Fill));
        }
        grid = grid.push(cells);
    }
    // The pair as it is worn, larger.
    let (a, k) = den.arriving(2);
    let pair = |title: &str, i: i32, ms: f32| row![container(caps(title, k.second)).width(58), label(name(i).to_owned(), 14.0, k.fg), label(format!("{ms:.0} ms"), 11.0, k.dim)].spacing(8).align_y(Center);
    let paused = den.anim.paused.is_some();
    let buttons = row![
        press(k, Tone::Main, fur_ui::widgets::icon::REDO, "Replay", playing.then(|| send(Message::Replay))),
        press(k, Tone::Quiet, "", if paused { "Play" } else { "Pause" }, playing.then(|| send(Message::Pause))),
    ].spacing(6);
    let phase = if !playing { "Still" } else if paused { "Paused" } else { timing.phase(time) };
    let status = format!("{phase}  ·  {:.0} fps", if playing { fps.min(den.motion.fps) } else { 0.0 });
    let about = column![
        caps(&status, k.accent),
        pair("Opens", opens, timing.open_ms),
        pair("Closes", closes, timing.close_ms),
        buttons,
        text("Select a picture for both, or choose Opens and Closes separately.").font(fur_ui::FONT).size(11).color(k.dim)
    ].spacing(11).width(Fill);
    let worn = Preview { zoom: 2.2, time: if playing { time } else { timing.still() }, ..film(COUNT as usize, opens, closes, k) };
    let hero = container(row![container(worn.view(190.0)).width(iced::FillPortion(5)), container(about).width(iced::FillPortion(4))].spacing(22).align_y(Center)).padding(16).width(Fill).panel(k, 22.0);
    let title = |s| container(caps(s, k.second)).padding([0, 18]);
    column![
        container(arrive(k, a, column![title("Your windows"), gap(9), hero])).id("row-hypr:plugin:vortex:open_style"),
        gap(20),
        container(title("Effects")).id("row-hypr:plugin:vortex:close_style"),
        gap(9),
        grid
    ]
    .into()
}

pub fn view(den: &Den) -> El<'_, M> {
    let time = den.seconds();
    let now = current(den);
    let (a1, k1) = den.arriving(4);
    let sets = &*STYLES;
    let mut grid = column![].spacing(14);
    let across = (((den.size.width - app::NAV - 92.0) / 220.0) as usize).clamp(2, 5);
    for (r, line) in sets.chunks(across).enumerate() {
        let mut cells = row![].spacing(14);
        for (c, (name, about, set)) in line.iter().enumerate() {
            let i = r * across + c;
            let (a, k) = den.arriving(5 + i);
            let on = !den.store.animations().is_empty() && set == now;
            let key = format!("style-{name}");
            let hot = den.hover.get(&key).map_or(0.0, |s| s.value.clamp(0.0, 1.0));
            let film = Film { set, time: if den.motion.on { time + i as f32 * 0.37 } else { 1.0 }, skin: k };
            let body = container(column![film.view(96.0), gap(6), container(column![caps(name, if on { k.accent } else { k.fg }), label(*about, 10.0, k.dim)].spacing(3)).padding([4, 8])]).padding(9).width(Fill).style(move |_| container::Style {
                background: Some(fade(mix(k.bg, k.ink, 0.4), 0.75).into()),
                border: Border { color: if on { k.accent } else { mix(fade(k.line, 0.5), k.accent, hot) }, width: if on { 2.0 } else { 1.0 }, radius: fur_ui::round(20.0).into() },
                shadow: Shadow { color: fade(k.accent, if on { 0.25 } else { 0.25 * hot }), offset: Vector::ZERO, blur_radius: 22.0 },
                ..Default::default()
            });
            let card = mouse_area(body).on_enter(M::Hover(key.clone(), true)).on_exit(M::Hover(key, false)).on_press(send(Message::Style(i))).interaction(mouse::Interaction::Pointer);
            cells = cells.push(container(arrive(k, a, card)).width(Fill));
        }
        for _ in line.len()..across {
            cells = cells.push(space().width(Fill));
        }
        grid = grid.push(cells);
    }
    let speed = row![caps("Styles", k1.second), space().width(Fill), press(k1, Tone::Quiet, "", "Slower", Some(send(Message::Scale(1.25)))), press(k1, Tone::Quiet, "", "Faster", Some(send(Message::Scale(0.8))))].align_y(Center);

    // One by one.
    let (a3, k) = den.arriving(13);
    let list = column(ANIMS.iter().map(|(leaf, name, _)| {
        let chosen = den.anim.chosen == *leaf;
        let on = now.get(*leaf).is_some_and(|a| a.on);
        let tone = if chosen { k.accent } else if on { k.fg } else { fade(k.dim, 0.6) };
        button(row![label(*name, 13.0, tone), space().width(Fill), label(now.get(*leaf).filter(|a| a.on).map_or("off".into(), |a| format!("{:.0} ms", a.time * 100.0)), 11.0, k.dim)].align_y(Center))
            .width(Fill)
            .padding([9, 13])
            .on_press(send(Message::Choose(leaf)))
            .style(move |_, s| button::Style { background: Some(fade(k.accent, if chosen { 0.13 } else if s == button::Status::Hovered { 0.06 } else { 0.0 }).into()), border: Border { radius: fur_ui::round(12.0).into(), ..Default::default() }, ..Default::default() })
            .into()
    }))
    .width((den.size.width * 0.24).clamp(180.0, 290.0));
    let (_, name, hows) = ANIMS.iter().find(|a| a.0 == den.anim.chosen).unwrap_or(&ANIMS[0]);
    let mut editor = column![].spacing(14).width(Fill);
    if let Some(a) = now.get(den.anim.chosen) {
        editor = editor.push(row![caps(name, k.accent), space().width(Fill), toggle(k, a.on, Some(send(Message::On(!a.on))))].align_y(Center));
        editor = editor.push(row![label("Takes", 13.0, k.dim), slide(k, (0.5, 20.0, 0.1), a.time as f64, |t| send(Message::Time(t))), label(format!("{:.0} ms", a.time * 100.0), 13.0, k.fg)].spacing(14).align_y(Center));
        editor = editor.push(Editor { curve: a.curve, time, skin: k, on_change: |c| send(Message::Curve(c)) }.view(210.0));
        editor = editor.push(row(CURVES.iter().map(|(n, c)| press(k, if *c == a.curve { Tone::Main } else { Tone::Quiet }, "", n, Some(send(Message::Curve(*c)))))).spacing(2).wrap());
        if let Curve::Spring([stiff, damp]) = a.curve {
            let part = |n: &'static str, range, v: f32, make: fn(f64, f32) -> Curve, other: f32| row![container(label(n, 13.0, k.dim)).width(80), slide(k, range, v as f64, move |x| send(Message::Curve(make(x, other)))), container(label(format!("{v:.0}"), 13.0, k.fg)).width(40)].spacing(14).align_y(Center);
            editor = editor.push(part("Stiffness", (20.0, 600.0, 1.0), stiff, |x, d| Curve::Spring([x as f32, d]), damp)).push(part("Damping", (2.0, 60.0, 1.0), damp, |x, s| Curve::Spring([s, x as f32]), stiff));
        } else {
            editor = editor.push(label("Drag the two handles. Above the upper line it overshoots.", 11.0, k.dim));
        }
        if !hows.is_empty() {
            editor = editor.push(row(hows.iter().map(|(v, n)| press(k, if *v == a.style { Tone::Main } else { Tone::Quiet }, "", n, Some(send(Message::How(v)))))).spacing(2).wrap());
        }
    }
    let single = column![container(caps("One by one", k.second)).padding([0, 18]), gap(9), container(row![list, editor].spacing(26)).padding(16).panel(k, 22.0)];

    // The same build, stale-version and held-plugin checks as Plugins.
    let (a, ink) = den.arriving(1);
    let on = den.store.plugins().get("vortex") == Some(&true);
    let plugin = den.plugs.plugins.iter().find(|p| p.name == "vortex");
    let idle = den.plugs.busy.is_empty();
    let needs_build = plugin.is_some_and(|p| p.stale || !p.fits || p.held);
    let state = if den.plugs.busy == "vortex" {
        "Building Vortex for your version of Hyprland…"
    } else if plugin.is_some_and(|p| p.held) {
        "Vortex was paused after Hyprland exited. Rebuild it before using effects."
    } else if needs_build && on {
        "Build the current version of Vortex to use all the available effects."
    } else if on {
        "Choose separate opening and closing effects. Use Hologram for shell panels."
    } else {
        "Enable Vortex to choose opening and closing effects for your windows."
    };
    let rebuild = (needs_build && on).then(|| press(ink, Tone::Quiet, "", "Rebuild", idle.then(|| M::Plugs(plugs::Message::Rebuild("vortex".into())))));
    let preview = press(ink, Tone::Main, "\u{F040A}", "Preview", idle.then_some(M::Own(&["preview"])));
    let switch = toggle(ink, on, idle.then(|| M::Plugs(plugs::Message::Plugin("vortex".into(), !on))));
    let words = column![label("Window effects", 14.0, ink.fg), text(state).size(11).color(ink.dim).font(fur_ui::FONT)].spacing(4).width(Fill);
    let plugin = container(row![words, rebuild, preview, switch].spacing(14).align_y(Center)).padding([16, 22]).panel(ink, 22.0);
    let mut out = column![heading(den, "Animations", "Windows and workspaces"), gap(22), arrive(ink, a, plugin)];
    if on {
        out = out.push(gap(24)).push(effects(den)).push(gap(24)).push(sections_where(den, "animations", 4, |s| s.section == "Vortex" && !s.id.ends_with("_style")));
    }
    let other = sections_where(den, "animations", 14, |s| s.section != "Vortex");
    page(den, out.push(gap(24)).push(arrive(k1, a1, speed)).push(gap(12)).push(grid).push(gap(28)).push(arrive(k, a3, single)).push(gap(24)).push(other))
}
