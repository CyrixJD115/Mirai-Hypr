//! The panels, from modern to futuristic: round and soft with a shadow, or cut at
//! two corners with thin corners of light, unfolding out of a bright line, and
//! everything between. Which it is comes from the desktop's style.

use crate::{Skin, fade, mix};
use iced::advanced::{Clipboard, Layout, Renderer as _, Shell, Widget, layout, mouse, overlay, renderer, widget};
use iced::widget::canvas::{self, Path, Stroke, gradient, path::Builder};
use iced::advanced::graphics::geometry::Renderer as _;
use iced::{Border, Color, Element, Event, Length, Point, Rectangle, Shadow, Size, Vector, widget::Container, widget::container};
use den_core::style::Style;
use std::sync::{PoisonError, RwLock};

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

/// What of the style is drawn, as the last [`wear`] said.
#[derive(Clone, Copy)]
pub(crate) struct Now {
    on: bool,
    radius: f32,
    cut: f32,
    line: f32,
    glow: f32,
    icon: f32,
    grid: f32,
    pub(crate) shade: f32,
    shadow: f32,
    heavy: bool,
    ticks: bool,
    pub(crate) caps: bool,
    reveal: Reveal,
}

static NOW: RwLock<Now> = RwLock::new(Now { on: true, radius: 0.0, cut: 14.0, line: 1.0, glow: 1.0, icon: 1.0, grid: 1.0, shade: 0.0, shadow: 0.0, heavy: false, ticks: false, caps: true, reveal: Reveal::Unfold });

pub(crate) fn now() -> Now {
    *NOW.read().unwrap_or_else(PoisonError::into_inner)
}

/// Everything that is drawn from here on is in this style.
pub fn wear(s: &Style) {
    crate::letters::wear(&s.fonts);
    let now = Now { on: s.hologram, radius: s.radius, cut: s.cut, line: s.line.clamp(0.0, 3.0), glow: s.glow.clamp(0.0, 2.0), icon: s.icon, grid: s.grid, shade: s.shade, shadow: s.shadow, heavy: s.heavy, ticks: s.ticks, caps: s.caps, reveal: s.reveal.as_str().into() };
    *NOW.write().unwrap_or_else(PoisonError::into_inner) = now;
}

/// For programs without Den's settings editor.
pub fn follow_desktop() {
    wear(&Style::now());
}

/// Emblem lighting travels with the scene, independent of the wallpaper.
pub(crate) fn icon_light() -> [f32; 4] {
    let n = now();
    if n.icon <= 0.0 { return [0.0; 4] }
    [n.line.clamp(0.2, 2.0) * n.icon, n.glow * n.icon, n.grid, if n.heavy { 1.35 } else { 1.0 }]
}

/// Whether it counts as the hologram; else panels are round and soft.
pub fn on() -> bool {
    now().on
}

/// What is on is filled where no light says so, else an outline that is lit.
pub(crate) fn filled() -> bool {
    now().icon < 0.16
}

/// How round something is that would be `radius` where all is round: hardly, as a hologram.
pub fn round(radius: f32) -> f32 {
    let most = now().radius;
    radius.min(most.max(2.5)).min((radius * (most / 24.0).sqrt()).max(2.5))
}

/// `panel(k, radius)`: a container as a raised panel.
pub trait Panel<'a, M> {
    fn panel(self, k: Skin, radius: f32) -> Element<'a, M>;
}

impl<'a, M: 'a> Panel<'a, M> for Container<'a, M> {
    fn panel(self, k: Skin, radius: f32) -> Element<'a, M> {
        Element::new(Frame { inside: self.into(), dress: Dress::Panel(k, radius) })
    }
}

/// Whether what arrives slides in softly, instead of unfolding.
pub(crate) fn slides() -> bool {
    let n = now();
    n.reveal == Reveal::Fade && n.shade > 0.0
}

/// Reveal the panel and its contents together, `a` from 0 to 1.
pub fn unfold<'a, M: 'a>(k: Skin, a: f32, inside: impl Into<Element<'a, M>>) -> Element<'a, M> {
    Element::new(Frame { inside: inside.into(), dress: Dress::Unfold(k, a, now().reveal) })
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

/// The corners of one panel, in proportion to those of a large one.
#[derive(Clone, Copy)]
struct Corners {
    cut: f32,
    round: f32,
}

impl Corners {
    fn of(n: &Now, radius: f32, s: Size) -> Self {
        if n.ticks {
            return Self { cut: 0.0, round: 0.0 };
        }
        let cut = if radius < 14.0 { 7.0 } else { 16.0 } * n.cut / 14.0 * if n.heavy { 1.0 } else { 0.6 };
        Self { cut: cut.min(s.height * 0.35).min(s.width * 0.35), round: (radius * n.radius / 24.0).min(s.height / 2.0).min(s.width / 2.0) }
    }

    /// Once the cut takes more of a corner than the rounding does, it is seen.
    fn sharp(self) -> bool {
        self.cut > self.round * 0.586
    }
}

fn outline(s: Size, c: Corners) -> impl Fn(&mut Builder) {
    let (w, h, cut, r) = (s.width - 0.5, s.height - 0.5, c.cut, c.round.max(0.01));
    move |b| {
        b.move_to(Point::new(r, 0.5));
        b.line_to(Point::new(w - cut, 0.5));
        b.line_to(Point::new(w, cut));
        b.line_to(Point::new(w, h - r));
        b.arc_to(Point::new(w, h), Point::new(w - r, h), r);
        b.line_to(Point::new(cut, h));
        b.line_to(Point::new(0.5, h - cut));
        b.line_to(Point::new(0.5, r));
        b.arc_to(Point::new(0.5, 0.5), Point::new(r, 0.5), r);
        b.close();
    }
}

/// The surface: light from above where it is raised, dark and flat as a hologram.
fn inside(k: Skin, n: &Now) -> [iced::Color; 2] {
    let part = |flat: f32, raised| fade(mix(mix(k.bg, k.accent, flat), raised, n.shade), 0.80 + 0.02 * n.shade);
    [part(0.05, mix(k.bg, k.line, 0.26)), part(0.015, k.bg)]
}

/// Round panels are what Iced draws by itself, with their shadow.
fn soft(k: Skin, n: &Now, radius: f32, sharp: bool) -> container::Style {
    let [top, bottom] = inside(k, n);
    let fill = iced::gradient::Linear::new(iced::Radians(std::f32::consts::PI)).add_stop(0.0, top).add_stop(1.0, bottom);
    container::Style {
        background: (!sharp).then(|| iced::Gradient::from(fill).into()),
        border: Border { color: if sharp { Color::TRANSPARENT } else { mix(fade(k.line, 0.55), fade(k.accent, 0.62), n.line.min(1.0)) }, width: 1.0, radius: radius.into() },
        shadow: Shadow { color: Color { a: 0.35 * n.shadow * k.bg.a, ..Color::BLACK }, offset: Vector::new(0.0, 10.0 * n.shadow), blur_radius: 30.0 * n.shadow },
        ..Default::default()
    }
}

fn grid(f: &mut canvas::Frame, k: Skin, n: &Now, edge: f32) {
    let s = f.size();
    if n.grid <= 0.0 || s.height < 64.0 {
        return;
    }
    let grid = Path::new(|b| {
        for x in (32..s.width as usize).step_by(32) {
            b.move_to(Point::new(x as f32 + 0.5, edge));
            b.line_to(Point::new(x as f32 + 0.5, s.height - edge));
        }
        for y in (32..s.height as usize).step_by(32) {
            b.move_to(Point::new(edge, y as f32 + 0.5));
            b.line_to(Point::new(s.width - edge, y as f32 + 0.5));
        }
    });
    f.stroke(&grid, Stroke::default().with_color(fade(k.accent, 0.035 * n.grid)).with_width(1.0));
}

fn draw(f: &mut canvas::Frame, k: Skin, n: &Now, c: Corners) {
    let s = f.size();
    let (heavy, light, glow) = (n.heavy, n.line, n.glow);
    if !c.sharp() && !n.ticks {
        grid(f, k, n, c.round.max(1.0));
        return;
    }
    let cut = c.cut;
    let body = Path::new(outline(s, c));
    let [top, bottom] = inside(k, n);
    f.fill(&body, gradient::Linear::new(Point::ORIGIN, Point::new(0.0, s.height)).add_stop(0.0, top).add_stop(1.0, bottom));
    grid(f, k, n, cut.max(c.round));
    // A plain line where there is less light.
    f.stroke(&body, Stroke::default().with_color(fade(k.line, 0.55 * (1.0 - light.min(1.0)))).with_width(1.0));
    f.stroke(&body, Stroke::default().with_color(fade(k.accent, (0.20 * light).min(1.0))).with_width(1.0));
    // The corners and the notches.
    let (w, h, r) = (s.width - 1.0, s.height - 1.0, c.round);
    let round = |b: &mut Builder, from: (f32, f32), corner: (f32, f32), to: (f32, f32)| {
        let at = |p: (f32, f32)| Point::new(p.0, p.1);
        // Towards the corner, around it, and on.
        let near = |p: (f32, f32)| (corner.0 + (p.0 - corner.0).clamp(-r, r), corner.1 + (p.1 - corner.1).clamp(-r, r));
        b.move_to(at(from));
        if r < 1.0 {
            b.line_to(at(corner));
        } else {
            b.line_to(at(near(from)));
            b.arc_to(at(corner), at(near(to)), r);
        }
        b.line_to(at(to));
    };
    if n.ticks {
        let long = 13f32.min(h * 0.4);
        let ticks = Path::new(|b| {
            for (x, y, dx, dy) in [(1.0, 1.0, 1.0, 1.0), (w, 1.0, -1.0, 1.0), (w, h, -1.0, -1.0), (1.0, h, 1.0, -1.0)] {
                b.move_to(Point::new(x, y + dy * long));
                b.line_to(Point::new(x, y));
                b.line_to(Point::new(x + dx * long, y));
            }
        });
        f.stroke(&ticks, Stroke::default().with_color(fade(k.accent, light.clamp(0.55, 1.0))).with_width(2.0));
        return;
    }
    if !heavy {
        let n = 9f32.min(h * 0.3) + r;
        let fine = Path::new(|b| {
            round(b, (0.5, n), (0.5, 0.5), (n, 0.5));
            round(b, (w + 0.5, h - n), (w + 0.5, h + 0.5), (w - n, h + 0.5));
            for points in [[(w - cut - n * 0.4, 0.5), (w + 0.5 - cut, 0.5), (w + 0.5, cut)], [(cut + n * 0.4, h + 0.5), (cut, h + 0.5), (0.5, h - cut)]] {
                b.move_to(Point::new(points[0].0, points[0].1));
                points[1..].iter().for_each(|p| b.line_to(Point::new(p.0, p.1)));
            }
        });
        f.stroke(&fine, Stroke::default().with_color(fade(k.accent, 0.05 * light * glow)).with_width(4.0));
        f.stroke(&fine, Stroke::default().with_color(fade(k.accent, (0.62 * light).min(1.0))).with_width(1.0));
        return;
    }
    let n = 18f32.min(h * 0.3) + r;
    let strong = Path::new(|b| {
        round(b, (1.0, n), (1.0, 1.0), (n, 1.0));
        round(b, (w, h - n), (w, h), (w - n, h));
        let mut line = |points: &[(f32, f32)]| {
            b.move_to(Point::new(points[0].0, points[0].1));
            points[1..].iter().for_each(|p| b.line_to(Point::new(p.0, p.1)));
        };
        line(&[(w - cut - n * 0.6, 1.0), (w - cut, 1.0), (w, cut), (w, cut + n * 0.6)]);
        line(&[(cut + n * 0.6, h), (cut, h), (1.0, h - cut), (1.0, h - cut - n * 0.6)]);
        if h > 90.0 {
            line(&[(1.0, h / 2.0 - 11.0), (1.0, h / 2.0 + 11.0)]);
            line(&[(w, h / 2.0 - 11.0), (w, h / 2.0 + 11.0)]);
        }
    });
    f.stroke(&strong, Stroke::default().with_color(fade(k.accent, 0.12 * light * glow)).with_width(6.0));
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
            Dress::Panel(k, radius) => {
                let (n, mut over) = (now(), false);
                if b.width > 2.0 && b.height > 2.0 {
                    let c = Corners::of(&n, radius, b.size());
                    over = c.sharp() || n.ticks;
                    if !over || n.shadow > 0.02 {
                        let s = soft(k, &n, c.round, over);
                        renderer.fill_quad(renderer::Quad { bounds: b, border: s.border, shadow: s.shadow, snap: false }, s.background.unwrap_or(Color::TRANSPARENT.into()));
                    }
                    renderer.with_translation(Vector::new(b.x, b.y), |r| {
                        let mut f = canvas::Frame::new(r, b.size());
                        draw(&mut f, k, &n, c);
                        r.draw_geometry(f.into_geometry());
                    });
                }
                // Iced draws shapes above everything that is plain in the same layer: controls would lie under the panel.
                if over {
                    renderer.with_layer(seen, |r| self.inside.as_widget().draw(tree, r, theme, style, layout, cursor, &seen));
                } else {
                    self.inside.as_widget().draw(tree, renderer, theme, style, layout, cursor, viewport);
                }
            }
            Dress::Unfold(_, a, _) if a <= 0.0 => {}
            Dress::Unfold(_, a, reveal) if a >= 1.0 || reveal == Reveal::Fade => self.inside.as_widget().draw(tree, renderer, theme, style, layout, cursor, viewport),
            Dress::Unfold(k, a, reveal) => {
                let open = aperture(b, a, reveal);
                if reveal.opacity(a) > 0.0 && let Some(clip) = open.intersection(&seen) {
                    renderer.with_layer(clip, |r| self.inside.as_widget().draw(tree, r, theme, style, layout, cursor, &clip));
                }
                let n = now();
                let mut light = mix(k.accent, k.fg, 0.4);
                light.a = ((1.0 - a).sqrt() * n.line).min(1.0);
                let reach = ramp(0.0, if reveal == Reveal::Unfold { 0.34 } else { 0.15 }, a);
                let line_box = if reveal == Reveal::Scan {
                    Rectangle { x: b.x + b.width * (1.0 - reach) / 2.0, width: b.width * reach, ..b }
                } else {
                    Rectangle { y: b.y + b.height * (1.0 - reach) / 2.0, height: b.height * reach, ..b }
                };
                renderer.with_layer(seen, |r| {
                    for (w, strength) in [(1.5, 1.0), (8.0, 0.18 * n.glow)] {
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

    #[test]
    fn every_place_has_corners_that_fit() {
        for (at, sharp) in [(0, false), (12, false), (25, false), (38, false), (50, true), (62, true), (75, true), (88, true), (100, true)] {
            let s = Style::read(serde_json::json!({ "holoStyle": at }).as_object().unwrap());
            let n = Now { radius: s.radius, cut: s.cut, ticks: false, heavy: false, ..now() };
            assert_eq!(Corners::of(&n, 22.0, Size::new(400.0, 200.0)).sharp(), sharp, "{at}");
            for (radius, h) in [(22.0, 200.0), (12.0, 24.0), (26.0, 3.0)] {
                let c = Corners::of(&n, radius, Size::new(300.0, h));
                assert!(c.round <= h / 2.0 && c.cut <= h * 0.35 && c.round >= 0.0, "{at}: {h}");
            }
        }
    }
}
