//! Iced's widgets, dressed.

use crate::holo::Panel;
use crate::letters::sized;
use crate::{FONT, LABEL, LIGHT, MONO, Skin, fade};
use iced::widget::{button, column, container, mouse_area, row, scrollable, space, stack, text, text_input};
use iced::{Border, Center, Color, Element, Fill, Gradient, Length, Padding, Shadow, Vector, gradient, mouse};

pub type El<'a, M> = Element<'a, M>;

/// Symbols from the Nerd Font.
pub mod icon {
    pub const HOME: &str = "\u{F02DC}";
    pub const PALETTE: &str = "\u{F03D8}";
    pub const CLOSE: &str = "\u{F0156}";
    pub const UNDO: &str = "\u{F054C}";
    pub const PLUS: &str = "\u{F0415}";
    pub const PENCIL: &str = "\u{F03EB}";
    pub const COPY: &str = "\u{F018F}";
    pub const TRASH: &str = "\u{F0A7A}";
    pub const CHECK: &str = "\u{F012C}";
    pub const IMAGE: &str = "\u{F087C}";
    pub const REDO: &str = "\u{F044E}";
    pub const SEARCH: &str = "\u{F0349}";
    pub const RESET: &str = "\u{F0450}";
    pub const MORE: &str = "\u{F0140}";
    pub const LESS: &str = "\u{F0143}";
    pub const DOWN: &str = "\u{F0045}";
    pub const UP: &str = "\u{F005D}";
}

pub fn label<'a, M: 'a>(s: impl text::IntoFragment<'a>, size: f32, color: Color) -> El<'a, M> {
    text(s).size(sized(size, |f| &f.main)).color(color).font(FONT).into()
}

pub fn thin<'a, M: 'a>(s: impl text::IntoFragment<'a>, size: f32, color: Color) -> El<'a, M> {
    text(s).size(sized(size, |f| &f.title)).color(color).font(LIGHT).into()
}

/// Spaced capitals, as on the login screen, or simply words where the style is modern.
pub fn spaced(s: &str) -> String {
    if !crate::holo::now().caps {
        return s.to_owned();
    }
    let mut out = String::new();
    for (i, c) in s.to_uppercase().chars().enumerate() {
        if i > 0 {
            out.push('\u{200A}');
            out.push('\u{200A}');
        }
        out.push(c);
    }
    out
}

pub fn caps<'a, M: 'a>(s: &str, color: Color) -> El<'a, M> {
    sign(s, 11.0).color(color).into()
}

fn sign<'a>(s: &str, size: f32) -> text::Text<'a, iced::Theme, iced::Renderer> {
    let weight = if crate::holo::now().caps { iced::font::Weight::Normal } else { iced::font::Weight::Medium };
    text(spaced(s)).size(sized(size, |f| &f.label)).font(iced::Font { weight, ..LABEL })
}

/// The glowing line under a field.
pub fn trace<'a, M: 'a>(color: Color, strength: f32) -> El<'a, M> {
    let g = gradient::Linear::new(iced::Radians(std::f32::consts::FRAC_PI_2))
        .add_stop(0.0, fade(color, 0.0))
        .add_stop(0.25, fade(color, 0.45 * strength))
        .add_stop(0.72, fade(color, strength))
        .add_stop(1.0, fade(color, 0.0));
    container(space().width(Fill).height(1)).style(move |_| container::background(Gradient::from(g))).into()
}

pub fn rule<'a, M: 'a>(color: Color) -> El<'a, M> {
    container(space().width(Fill).height(1)).style(move |_| container::background(color)).into()
}

#[derive(Clone, Copy, PartialEq)]
pub enum Tone {
    Quiet,
    Main,
    Danger,
}

pub fn press_style(k: Skin, tone: Tone) -> impl Fn(&iced::Theme, button::Status) -> button::Style {
    move |_, status| {
        let color = if tone == Tone::Danger { k.danger } else { k.accent };
        let hot = matches!(status, button::Status::Hovered | button::Status::Pressed);
        let (fill, edge, words) = match (tone, status) {
            (Tone::Main, button::Status::Disabled) if crate::holo::filled() => (0.12, 0.0, fade(k.dim, 0.5)),
            (Tone::Main, _) if crate::holo::filled() => (if hot { 1.0 } else { 0.88 }, 0.0, k.ink),
            (Tone::Main, button::Status::Disabled) => (0.04, 0.15, fade(color, 0.4)),
            (_, button::Status::Disabled) => (0.0, 0.0, fade(k.dim, 0.4)),
            (Tone::Main, _) => (if hot { 0.24 } else { 0.11 }, if hot { 0.9 } else { 0.4 }, color),
            (Tone::Danger, _) => (if hot { 0.14 } else { 0.0 }, if hot { 0.5 } else { 0.0 }, color),
            (Tone::Quiet, _) => (if hot { 0.07 } else { 0.0 }, 0.0, if hot { color } else { k.dim }),
        };
        button::Style {
            background: Some(fade(color, fill).into()),
            text_color: words,
            border: Border { color: fade(color, edge), width: 1.0, radius: crate::holo::round(99.0).into() },
            shadow: Shadow { color: fade(color, if hot && tone == Tone::Main { 0.35 } else { 0.0 }), offset: Vector::ZERO, blur_radius: 18.0 },
            snap: false,
        }
    }
}

/// A pill with an optional symbol. Without a message it is switched off.
pub fn press<'a, M: Clone + 'a>(k: Skin, tone: Tone, symbol: &'a str, words: &str, message: Option<M>) -> El<'a, M> {
    let mut inside = row![].spacing(9).align_y(Center);
    if !symbol.is_empty() {
        inside = inside.push(text(symbol).size(15).line_height(1.0).font(MONO));
    }
    if !words.is_empty() {
        inside = inside.push(sign(words, 11.0));
    }
    let pad = if words.is_empty() { Padding::from([6, 9]) } else { Padding::from([9, 17]) };
    button(inside).padding(pad).on_press_maybe(message).style(press_style(k, tone)).into()
}

/// A labelled text field over a glowing line.
pub fn field<'a, M: Clone + 'a>(
    k: Skin,
    name: &str,
    hint: &str,
    value: &str,
    id: &'static str,
    secret: bool,
    on_input: impl Fn(String) -> M + 'a,
    on_submit: Option<M>,
) -> El<'a, M> {
    column![
        caps(name, k.dim),
        text_input(hint, value)
            .id(id)
            .secure(secret)
            .on_input(on_input)
            .on_submit_maybe(on_submit)
            .size(16)
            .font(FONT)
            .padding([9, 2])
            .style(input_style(k)),
        trace(k.accent, 0.8),
    ]
    .into()
}

pub fn input_style(k: Skin) -> impl Fn(&iced::Theme, text_input::Status) -> text_input::Style {
    move |_, status| text_input::Style {
        background: fade(k.accent, if matches!(status, text_input::Status::Focused { .. }) { 0.05 } else { 0.0 }).into(),
        border: Border { radius: crate::holo::round(8.0).into(), ..Default::default() },
        icon: k.dim,
        placeholder: fade(k.dim, 0.6),
        value: k.fg,
        selection: fade(k.accent, 0.35),
    }
}

/// The one scrolling part of a window.
pub const PAGE: &str = "page";

pub fn scroll<'a, M: 'a>(k: Skin, inside: impl Into<El<'a, M>>) -> El<'a, M> {
    let bar = scrollable::Scrollbar::new().width(6).scroller_width(6).margin(3);
    scrollable(inside)
        .id(PAGE)
        .direction(scrollable::Direction::Vertical(bar))
        .width(Fill)
        .height(Fill)
        .style(move |theme, status| {
            let hot = !matches!(status, scrollable::Status::Active { .. });
            let rail = scrollable::Rail {
                background: None,
                border: Border::default(),
                scroller: scrollable::Scroller {
                    background: fade(k.line, if hot { 0.9 } else { 0.35 }).into(),
                    border: Border { radius: 3.0.into(), ..Default::default() },
                },
            };
            scrollable::Style { container: container::Style::default(), vertical_rail: rail, horizontal_rail: rail, gap: None, ..scrollable::default(theme, status) }
        })
        .into()
}

/// A sliding control with a glowing handle.
pub fn slide<'a, M: Clone + 'a>(k: Skin, (min, max, step): (f64, f64, f64), value: f64, on: impl Fn(f64) -> M + 'a) -> El<'a, M> {
    use iced::widget::slider;
    slider(min..=max, value.clamp(min, max), on)
        .step(step)
        .shift_step(step)
        .height(20)
        .style(move |_, status| {
            let hot = !matches!(status, slider::Status::Active);
            slider::Style {
                rail: slider::Rail { backgrounds: (k.accent.into(), fade(k.line, 0.6).into()), width: 4.0, border: Border { radius: 2.0.into(), ..Default::default() } },
                handle: slider::Handle {
                    shape: slider::HandleShape::Circle { radius: if hot { 8.0 } else { 6.5 } },
                    background: k.fg.into(),
                    border_width: if hot { 3.0 } else { 2.0 },
                    border_color: k.accent,
                },
            }
        })
        .into()
}

pub fn toggle<'a, M: Clone + 'a>(k: Skin, on: bool, message: Option<M>) -> El<'a, M> {
    let full = on && crate::holo::filled();
    let knob = container(space()).width(14).height(14).style(move |_| container::Style {
        background: Some(if full { k.ink } else if on { k.accent } else { k.dim }.into()),
        border: Border { radius: crate::holo::round(9.0).into(), ..Default::default() },
        shadow: Shadow { color: fade(k.accent, if on && !full { 0.8 } else { 0.0 }), offset: Vector::ZERO, blur_radius: 9.0 },
        ..Default::default()
    });
    let track = container(knob).width(40).height(22).align_y(Center).align_x(if on { iced::Right } else { iced::Left }).padding([0, 4]).style(move |_| container::Style {
        background: Some(fade(k.accent, if full { 0.9 } else if on { 0.2 } else { 0.0 }).into()),
        border: Border { color: if on { k.accent } else { k.line }, width: 1.0, radius: crate::holo::round(11.0).into() },
        ..Default::default()
    });
    button(track).padding(0).on_press_maybe(message).style(|_, _| button::Style::default()).into()
}

/// Something that is still arriving, `a` from 0 to 1: it unfolds from its
/// middle, or slides in.
pub fn arrive<'a, M: 'a>(k: Skin, a: f32, inside: impl Into<El<'a, M>>) -> El<'a, M> {
    if !crate::holo::slides() {
        return crate::holo::unfold(k, a, inside);
    }
    container(inside).padding(Padding { left: (1.0 - a) * 34.0, ..Padding::ZERO }).into()
}

/// Something over everything else, on a darkened window.
pub fn modal<'a, M: Clone + 'a>(k: Skin, a: f32, under: El<'a, M>, over: El<'a, M>, dismiss: M) -> El<'a, M> {
    let shade = mouse_area(container(space()).width(Fill).height(Fill).style(move |_| container::background(fade(k.ink, 0.72 * a))))
        .on_press(dismiss)
        .interaction(mouse::Interaction::Idle);
    let panel = container(iced::widget::opaque(container(over).padding(28).max_width(440).panel(k.faded(a), 26.0)))
        .center(Fill)
        .padding(Padding { top: (1.0 - a) * 30.0, ..Padding::ZERO });
    stack![under, iced::widget::opaque(stack![shade, panel])].into()
}

pub fn gap<'a, M: 'a>(height: impl Into<Length>) -> El<'a, M> {
    space().height(height).into()
}
