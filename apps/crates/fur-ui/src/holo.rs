//! The hologram look: panels cut at two corners, with thin corners of light,
//! that unfold out of a bright line.

use crate::{Skin, fade, mix};
use iced::advanced::{Clipboard, Layout, Renderer as _, Shell, Widget, layout, mouse, overlay, renderer, widget};
use iced::widget::canvas::{self, Path, Stroke, gradient, path::Builder};
use iced::advanced::graphics::geometry::Renderer as _;
use iced::{Element, Event, Length, Point, Rectangle, Size, Vector, widget::Container};
use std::cell::Cell;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};

static ON: AtomicBool = AtomicBool::new(true);
static HEAVY: AtomicBool = AtomicBool::new(false);
static LINE: AtomicU32 = AtomicU32::new(1.0_f32.to_bits());

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Reveal {
    Unfold,
    Scan,
    Sweep,
    Fade,
}

impl From<&str> for Reveal {
    fn from(name: &str) -> Self {
        match name {
            "scan" => Self::Scan,
            "sweep" => Self::Sweep,
            "fade" => Self::Fade,
            _ => Self::Unfold,
        }
    }
}

// Keep these curves in step with shell/parts/Holo.qml so Den previews the
// same line, opening and content fade as the desktop.
fn ramp(start: f32, end: f32, a: f32) -> f32 {
    let t = ((a - start) / (end - start)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

impl Reveal {
    pub fn opacity(self, a: f32) -> f32 {
        match self {
            Self::Unfold => ramp(0.46, 0.78, a),
            Self::Scan | Self::Sweep => ramp(0.16, 0.45, a),
            Self::Fade => ramp(0.0, 1.0, a),
        }
    }
}

thread_local! {
    static REVEAL: Cell<Reveal> = const { Cell::new(Reveal::Unfold) };
    static GLOW: Cell<f32> = const { Cell::new(1.0) };
    static GRID: Cell<bool> = const { Cell::new(false) };
}

pub fn effects(reveal: Reveal, glow: f32, grid: bool) {
    GRID.set(grid);
    REVEAL.set(reveal);
    GLOW.set(glow.clamp(0.0, 2.0));
}

/// Apps without Den's settings editor read the same controls in one pass.
pub fn follow_desktop() {
    let h = den_core::style::Style::now();
    choose(h.hologram);
    frame(h.heavy, h.line);
    effects(h.reveal.as_str().into(), h.glow, h.grid > 0.0);
}

/// Emblem lighting travels with the scene, independent of the wallpaper.
pub(crate) fn icon_light() -> [f32; 4] {
    if !on() { return [0.0; 4] }
    let line = f32::from_bits(LINE.load(Relaxed)).clamp(0.2, 2.0);
    [line, GLOW.get(), f32::from(GRID.get()), if HEAVY.load(Relaxed) { 1.35 } else { 1.0 }]
}

/// Whether the hologram look is chosen; else panels are round and soft.
pub fn on() -> bool {
    ON.load(Relaxed)
}

/// Strong corners, or only fine lines; and how bright the lines are.
pub fn frame(heavy: bool, line: f32) {
    HEAVY.store(heavy, Relaxed);
    LINE.store(line.clamp(0.0, 3.0).to_bits(), Relaxed);
}

pub fn choose(on: bool) {
    ON.store(on, Relaxed);
}

/// How round something is: hardly, as a hologram.
pub fn round(radius: f32) -> f32 {
    if on() { radius.min(2.5) } else { radius }
}

/// `panel(k, radius)`: a container as a raised panel.
pub trait Panel<'a, M> {
    fn panel(self, k: Skin, radius: f32) -> Element<'a, M>;
}

impl<'a, M: 'a> Panel<'a, M> for Container<'a, M> {
    fn panel(self, k: Skin, radius: f32) -> Element<'a, M> {
        if !on() {
            return self.style(crate::widgets::surface(k, radius)).into();
        }
        Element::new(Frame { inside: self.into(), dress: Dress::Panel(k, if radius < 14.0 { 7.0 } else { 16.0 }) })
    }
}

/// Reveal the panel and its contents together, `a` from 0 to 1.
pub fn unfold<'a, M: 'a>(k: Skin, a: f32, inside: impl Into<Element<'a, M>>) -> Element<'a, M> {
    Element::new(Frame { inside: inside.into(), dress: Dress::Unfold(k, a, REVEAL.get()) })
}

enum Dress {
    Panel(Skin, f32),
    Unfold(Skin, f32, Reveal),
}

/// One rectangle drives the leading edge and the clip, in either direction.
/// The first part of the animation lights the edge before exposing controls.
fn aperture(b: Rectangle, a: f32, reveal: Reveal) -> Rectangle {
    let t = match reveal {
        Reveal::Unfold => 1.0 - (1.0 - ramp(0.42, 1.0, a)).powf(2.2),
        _ => ramp(0.15, 1.0, a),
    };
    match reveal {
        Reveal::Scan => Rectangle { height: b.height * t, ..b },
        Reveal::Sweep => Rectangle { width: b.width * t, ..b },
        Reveal::Unfold => Rectangle { x: b.x + b.width * (1.0 - t) / 2.0, width: b.width * t, ..b },
        Reveal::Fade => b,
    }
}

struct Frame<'a, M> {
    inside: Element<'a, M>,
    dress: Dress,
}

fn outline(s: Size, cut: f32) -> impl Fn(&mut Builder) {
    let (w, h) = (s.width - 0.5, s.height - 0.5);
    move |b| {
        b.move_to(Point::new(0.5, 0.5));
        for (x, y) in [(w - cut, 0.5), (w, cut), (w, h), (cut, h), (0.5, h - cut)] {
            b.line_to(Point::new(x, y));
        }
        b.close();
    }
}

fn draw(f: &mut canvas::Frame, k: Skin, cut: f32) {
    let s = f.size();
    let (heavy, light) = (HEAVY.load(Relaxed), f32::from_bits(LINE.load(Relaxed)));
    let cut = if heavy { cut } else { cut * 0.6 };
    let cut = cut.min(s.height * 0.35).min(s.width * 0.35);
    let body = Path::new(outline(s, cut));
    let fill = gradient::Linear::new(Point::ORIGIN, Point::new(0.0, s.height))
        .add_stop(0.0, fade(mix(k.bg, k.accent, 0.05), 0.80))
        .add_stop(1.0, fade(mix(k.bg, k.accent, 0.015), 0.80));
    f.fill(&body, fill);
    if GRID.get() && s.height >= 64.0 {
        let grid = Path::new(|b| {
            for x in (32..s.width as usize).step_by(32) {
                b.move_to(Point::new(x as f32 + 0.5, cut));
                b.line_to(Point::new(x as f32 + 0.5, s.height - cut));
            }
            for y in (32..s.height as usize).step_by(32) {
                b.move_to(Point::new(cut, y as f32 + 0.5));
                b.line_to(Point::new(s.width - cut, y as f32 + 0.5));
            }
        });
        f.stroke(&grid, Stroke::default().with_color(fade(k.accent, 0.035)).with_width(1.0));
    }
    f.stroke(&body, Stroke::default().with_color(fade(k.accent, (0.20 * light).min(1.0))).with_width(1.0));
    // The corners and the notches.
    let (w, h) = (s.width - 1.0, s.height - 1.0);
    if !heavy {
        let n = 9f32.min(h * 0.3);
        let fine = Path::new(|b| {
            for points in [[(0.5, n), (0.5, 0.5), (n, 0.5)], [(w - cut - n * 0.4, 0.5), (w + 0.5 - cut, 0.5), (w + 0.5, cut)], [(w + 0.5, h - n), (w + 0.5, h + 0.5), (w - n, h + 0.5)], [(cut + n * 0.4, h + 0.5), (cut, h + 0.5), (0.5, h - cut)]] {
                b.move_to(Point::new(points[0].0, points[0].1));
                points[1..].iter().for_each(|p| b.line_to(Point::new(p.0, p.1)));
            }
        });
        f.stroke(&fine, Stroke::default().with_color(fade(k.accent, 0.05 * light * GLOW.get())).with_width(4.0));
        f.stroke(&fine, Stroke::default().with_color(fade(k.accent, (0.62 * light).min(1.0))).with_width(1.0));
        return;
    }
    let n = 18f32.min(h * 0.3);
    let strong = Path::new(|b| {
        let mut line = |points: &[(f32, f32)]| {
            b.move_to(Point::new(points[0].0, points[0].1));
            points[1..].iter().for_each(|p| b.line_to(Point::new(p.0, p.1)));
        };
        line(&[(1.0, n), (1.0, 1.0), (n, 1.0)]);
        line(&[(w - cut - n * 0.6, 1.0), (w - cut, 1.0), (w, cut), (w, cut + n * 0.6)]);
        line(&[(w, h - n), (w, h), (w - n, h)]);
        line(&[(cut + n * 0.6, h), (cut, h), (1.0, h - cut), (1.0, h - cut - n * 0.6)]);
        if h > 90.0 {
            line(&[(1.0, h / 2.0 - 11.0), (1.0, h / 2.0 + 11.0)]);
            line(&[(w, h / 2.0 - 11.0), (w, h / 2.0 + 11.0)]);
        }
    });
    f.stroke(&strong, Stroke::default().with_color(fade(k.accent, 0.12 * light * GLOW.get())).with_width(6.0));
    f.stroke(&strong, Stroke::default().with_color(fade(k.accent, 0.85 * light)).with_width(2.0));
}

impl<M> Frame<'_, M> {
    fn visible_cursor(&self, b: Rectangle, cursor: mouse::Cursor) -> mouse::Cursor {
        if let Dress::Unfold(_, a, reveal) = self.dress
            && a < 1.0 && (reveal.opacity(a) <= 0.0 || !cursor.is_over(aperture(b, a, reveal))) {
            return mouse::Cursor::Unavailable;
        }
        cursor
    }
}

impl<M> Widget<M, iced::Theme, iced::Renderer> for Frame<'_, M> {
    fn tag(&self) -> widget::tree::Tag {
        self.inside.as_widget().tag()
    }
    fn state(&self) -> widget::tree::State {
        self.inside.as_widget().state()
    }
    fn children(&self) -> Vec<widget::Tree> {
        self.inside.as_widget().children()
    }
    fn diff(&self, tree: &mut widget::Tree) {
        self.inside.as_widget().diff(tree);
    }
    fn size(&self) -> Size<Length> {
        self.inside.as_widget().size()
    }
    fn size_hint(&self) -> Size<Length> {
        self.inside.as_widget().size_hint()
    }
    fn layout(&mut self, tree: &mut widget::Tree, renderer: &iced::Renderer, limits: &layout::Limits) -> layout::Node {
        self.inside.as_widget_mut().layout(tree, renderer, limits)
    }
    fn operate(&mut self, tree: &mut widget::Tree, layout: Layout<'_>, renderer: &iced::Renderer, operation: &mut dyn widget::Operation) {
        self.inside.as_widget_mut().operate(tree, layout, renderer, operation);
    }
    fn update(&mut self, tree: &mut widget::Tree, event: &Event, layout: Layout<'_>, cursor: mouse::Cursor, renderer: &iced::Renderer, clipboard: &mut dyn Clipboard, shell: &mut Shell<'_, M>, viewport: &Rectangle) {
        let cursor = self.visible_cursor(layout.bounds(), cursor);
        self.inside.as_widget_mut().update(tree, event, layout, cursor, renderer, clipboard, shell, viewport);
    }
    fn mouse_interaction(&self, tree: &widget::Tree, layout: Layout<'_>, cursor: mouse::Cursor, viewport: &Rectangle, renderer: &iced::Renderer) -> mouse::Interaction {
        self.inside.as_widget().mouse_interaction(tree, layout, self.visible_cursor(layout.bounds(), cursor), viewport, renderer)
    }
    fn draw(&self, tree: &widget::Tree, renderer: &mut iced::Renderer, theme: &iced::Theme, style: &renderer::Style, layout: Layout<'_>, cursor: mouse::Cursor, viewport: &Rectangle) {
        let b = layout.bounds();
        let Some(seen) = b.intersection(viewport) else { return };
        match self.dress {
            Dress::Panel(k, cut) => {
                if b.width > 2.0 && b.height > 2.0 {
                    renderer.with_translation(Vector::new(b.x, b.y), |r| {
                        let mut f = canvas::Frame::new(r, b.size());
                        draw(&mut f, k, cut);
                        r.draw_geometry(f.into_geometry());
                    });
                }
                self.inside.as_widget().draw(tree, renderer, theme, style, layout, cursor, viewport);
            }
            Dress::Unfold(_, a, _) if a <= 0.0 => {}
            Dress::Unfold(_, a, reveal) if a >= 1.0 || reveal == Reveal::Fade => self.inside.as_widget().draw(tree, renderer, theme, style, layout, cursor, viewport),
            Dress::Unfold(k, a, reveal) => {
                let open = aperture(b, a, reveal);
                if reveal.opacity(a) > 0.0 && let Some(clip) = open.intersection(&seen) {
                    renderer.with_layer(clip, |r| self.inside.as_widget().draw(tree, r, theme, style, layout, cursor, &clip));
                }
                let mut light = mix(k.accent, k.fg, 0.4);
                light.a = ((1.0 - a).sqrt() * f32::from_bits(LINE.load(Relaxed))).min(1.0);
                let reach = ramp(0.0, if reveal == Reveal::Unfold { 0.34 } else { 0.15 }, a);
                let line_box = if reveal == Reveal::Scan {
                    Rectangle { x: b.x + b.width * (1.0 - reach) / 2.0, width: b.width * reach, ..b }
                } else {
                    Rectangle { y: b.y + b.height * (1.0 - reach) / 2.0, height: b.height * reach, ..b }
                };
                renderer.with_layer(seen, |r| {
                    for (w, strength) in [(1.5, 1.0), (8.0, 0.18 * GLOW.get())] {
                        let mut line = |bounds| r.fill_quad(renderer::Quad { bounds, ..Default::default() }, fade(light, strength));
                        if reveal == Reveal::Scan {
                            line(Rectangle { y: open.y + open.height - w / 2.0, height: w, ..line_box });
                        } else {
                            if reveal == Reveal::Unfold && open.width > 0.0 {
                                line(Rectangle { x: open.x - w / 2.0, width: w, ..line_box });
                            }
                            line(Rectangle { x: open.x + open.width - w / 2.0, width: w, ..line_box });
                        }
                    }
                });
            }
        }
    }
    fn overlay<'b>(&'b mut self, tree: &'b mut widget::Tree, layout: Layout<'b>, renderer: &iced::Renderer, viewport: &Rectangle, translation: Vector) -> Option<overlay::Element<'b, M, iced::Theme, iced::Renderer>> {
        if matches!(self.dress, Dress::Unfold(_, a, _) if a < 1.0) {
            return None;
        }
        self.inside.as_widget_mut().overlay(tree, layout, renderer, viewport, translation)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn clips_grow_inside_the_panel_and_close_along_the_same_path() {
        let b = Rectangle::new(Point::new(3.0, 7.0), Size::new(220.0, 120.0));
        for style in [Reveal::Unfold, Reveal::Sweep, Reveal::Scan] {
            let mut before = 0.0;
            for i in 0..=100 {
                let c = aperture(b, i as f32 / 100.0, style);
                let area = c.width * c.height;
                assert!(area >= before);
                let lead = if style == Reveal::Unfold { 42 } else { 15 };
                if i <= lead { assert_eq!(area, 0.0); }
                if area == 0.0 { assert_eq!(style.opacity(i as f32 / 100.0), 0.0); }
                if i == 100 { assert_eq!(b, c); }
                if style == Reveal::Unfold { assert!((b.center_x() - c.center_x()).abs() < 0.001) }
                else { assert_eq!(c.position(), b.position()); }
                before = area;
            }
        }
        assert_eq!(Reveal::from("future"), Reveal::Unfold);
    }
}
