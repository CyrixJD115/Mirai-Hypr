//! Animation curves: how they run, small films of them, and an editor.

use crate::{Skin, fade, mix};
use den_core::settings::desk::{Anim, Curve};
use iced::widget::canvas::{self, Action, Canvas, Frame, LineCap, Path, Stroke};
use iced::{Element, Event, Fill, Point, Rectangle, Renderer, Size, Theme, Vector, mouse};
use std::collections::BTreeMap;

/// Where a curve is at `t` of its time, both 0 to 1. May overshoot.
pub fn at(curve: &Curve, t: f32) -> f32 {
    let t = t.clamp(0.0, 1.0);
    match *curve {
        Curve::Bezier([x1, y1, x2, y2]) => {
            let part = |a: f32, b: f32, s: f32| 3.0 * (1.0 - s) * (1.0 - s) * s * a + 3.0 * (1.0 - s) * s * s * b + s * s * s;
            let (mut lo, mut hi) = (0.0, 1.0);
            for _ in 0..18 {
                let mid = (lo + hi) / 2.0;
                if part(x1, x2, mid) < t { lo = mid } else { hi = mid }
            }
            part(y1, y2, (lo + hi) / 2.0)
        }
        Curve::Spring([k, d]) => {
            if t >= 1.0 {
                return 1.0;
            }
            let w = k.max(1.0).sqrt();
            let z = d / (2.0 * w);
            // Until it has calmed down to a hundredth.
            let s = t * (4.6 / (z.clamp(0.08, 1.0) * w));
            if z < 1.0 {
                let q = w * (1.0 - z * z).sqrt();
                1.0 - (-z * w * s).exp() * ((q * s).cos() + z * w / q * (q * s).sin())
            } else {
                1.0 - (1.0 + w * s) * (-w * s).exp()
            }
        }
    }
}

/// A little desktop where a window comes, a workspace slides, and it leaves.
pub struct Film<'a> {
    pub set: &'a BTreeMap<String, Anim>,
    /// Seconds, any start.
    pub time: f32,
    pub skin: Skin,
}

impl Film<'_> {
    /// Drawn now: the film does not keep the animations.
    pub fn view<'b, M: 'b>(self, height: f32) -> Element<'b, M> {
        let t = self.time % 3.2;
        let run = |leaf: &str, from: f32| {
            let a = &self.set.get(leaf)?;
            let length = if a.on { (a.time / 10.0 * 1.6).clamp(0.05, 1.3) } else { 0.001 };
            Some((at(&a.curve, (t - from) / length), a.style.clone()))
        };
        let (open, how) = run("windowsIn", 0.25).unwrap_or((1.0, String::new()));
        let (close, out) = run("windowsOut", 2.2).unwrap_or((1.0, String::new()));
        let (space, slide) = run("workspaces", 1.25).unwrap_or((1.0, String::new()));
        let closing = t > 2.2;
        Canvas::new(Shot { shown: if t < 0.25 { 0.0 } else if closing { 1.0 - close } else { open }, how: if closing { out } else { how }, space: if t < 1.25 { 0.0 } else { space }, slide, skin: self.skin })
            .width(Fill)
            .height(height)
            .into()
    }
}

struct Shot {
    shown: f32,
    how: String,
    space: f32,
    slide: String,
    skin: Skin,
}

impl<M> canvas::Program<M> for Shot {
    type State = ();

    fn draw(&self, _: &(), renderer: &Renderer, _: &Theme, bounds: Rectangle, _: mouse::Cursor) -> Vec<canvas::Geometry> {
        let mut f = Frame::new(renderer, bounds.size());
        let (w, h, k) = (bounds.width, bounds.height, self.skin);
        let window = |f: &mut Frame, r: Rectangle, a: f32, focused: bool| {
            if a < 0.02 || r.width < 1.0 || r.height < 1.0 {
                return;
            }
            let shape = Path::rounded_rectangle(r.position(), r.size(), 5.0.into());
            f.fill(&shape, fade(mix(k.bg, k.line, 0.35), a));
            f.stroke(&shape, Stroke::default().with_width(1.4).with_color(fade(if focused { k.accent } else { k.line }, a)));
            f.fill_rectangle(r.position() + Vector::new(6.0, 6.0), Size::new((r.width - 12.0).max(0.0) * 0.5, 2.0), fade(k.dim, a * 0.8));
        };
        // Two workspaces; the second follows the first.
        let (gone, coming) = if self.slide.starts_with("fade") {
            ((0.0, 0.0, 1.0 - self.space), (0.0, 0.0, self.space))
        } else {
            let far = if self.slide.starts_with("slidefade") { 0.2 } else { 1.0 };
            let fading = if far < 1.0 { (1.0 - self.space, self.space) } else { (1.0, 1.0) };
            let (dx, dy) = if self.slide.starts_with("slidevert") { (0.0, h) } else { (w, 0.0) };
            let s = self.space;
            ((-dx * s * far, -dy * s * far, fading.0), (dx * (1.0 - s) * far, dy * (1.0 - s) * far, fading.1))
        };
        let pane = |x: f32, y: f32, pw: f32, ph: f32| Rectangle::new(Point::new(w * x, h * y), Size::new(w * pw, h * ph));
        if self.space < 0.999 {
            let (x, y, a) = gone;
            window(&mut f, pane(0.08, 0.14, 0.38, 0.72) + Vector::new(x, y), a.clamp(0.0, 1.0), false);
            let r = pane(0.50, 0.14, 0.42, 0.72);
            grown(&mut f, &window, r + Vector::new(x, y), self.shown, &self.how, a.clamp(0.0, 1.0), h);
        }
        if self.space > 0.001 {
            let (x, y, a) = coming;
            let r = pane(0.18, 0.16, 0.64, 0.68);
            grown(&mut f, &window, r + Vector::new(x, y), if self.space < 0.999 { 1.0 } else { self.shown }, &self.how, a.clamp(0.0, 1.0), h);
        }
        vec![f.into_geometry()]
    }
}

fn grown(f: &mut Frame, window: &dyn Fn(&mut Frame, Rectangle, f32, bool), r: Rectangle, s: f32, how: &str, a: f32, h: f32) {
    let small = how.strip_prefix("popin ").and_then(|p| p.trim_end_matches('%').parse::<f32>().ok()).map(|p| p / 100.0);
    let shaped = |sx: f32, sy: f32| Rectangle::new(Point::new(r.center_x() - r.width * sx / 2.0, r.center_y() - r.height * sy / 2.0), Size::new(r.width * sx.max(0.0), r.height * sy.max(0.0)));
    match (small, how) {
        (Some(p), _) => window(f, { let z = p + (1.0 - p) * s; shaped(z, z) }, a * s.clamp(0.0, 1.0), true),
        (_, "gnomed") => window(f, shaped(1.0, s), a, true),
        (_, "slide") => window(f, r + Vector::new(0.0, (1.0 - s) * h), a, true),
        _ => window(f, r, a * s.clamp(0.0, 1.0), true),
    }
}

/// The curve itself. Its handles can be dragged.
pub struct Editor<M> {
    pub curve: Curve,
    pub time: f32,
    pub skin: Skin,
    pub on_change: fn(Curve) -> M,
}

/// The part of the drawing that means 0 to 1; there is room to overshoot.
const LOW: f32 = -0.35;
const HIGH: f32 = 1.55;

impl<M: Clone + 'static> Editor<M> {
    pub fn view<'a>(self, height: f32) -> Element<'a, M> {
        Canvas::new(self).width(Fill).height(height).into()
    }
}

fn place(b: Size, x: f32, y: f32) -> Point {
    Point::new(14.0 + x * (b.width - 28.0), b.height * (1.0 - (y - LOW) / (HIGH - LOW)))
}

impl<M: Clone> canvas::Program<M> for Editor<M> {
    type State = Option<usize>;

    fn update(&self, held: &mut Option<usize>, event: &Event, bounds: Rectangle, cursor: mouse::Cursor) -> Option<Action<M>> {
        let (Event::Mouse(event), Curve::Bezier(mut c)) = (event, self.curve) else { return None };
        match event {
            mouse::Event::ButtonPressed(mouse::Button::Left) => {
                let p = cursor.position_in(bounds)?;
                let far = |i: usize| place(bounds.size(), c[i * 2], c[i * 2 + 1]).distance(p);
                let near = if far(0) < far(1) { 0 } else { 1 };
                *held = (far(near) < 60.0).then_some(near);
            }
            mouse::Event::ButtonReleased(mouse::Button::Left) => *held = None,
            mouse::Event::CursorMoved { .. } => {}
            _ => return None,
        }
        let i = (*held)?;
        let p = cursor.position_from(bounds.position())?;
        let round = |v: f32| (v * 100.0).round() / 100.0;
        c[i * 2] = round(((p.x - 14.0) / (bounds.width - 28.0)).clamp(0.0, 1.0));
        c[i * 2 + 1] = round((LOW + (1.0 - p.y / bounds.height) * (HIGH - LOW)).clamp(LOW + 0.05, HIGH - 0.05));
        Some(Action::publish((self.on_change)(Curve::Bezier(c))).and_capture())
    }

    fn draw(&self, held: &Option<usize>, renderer: &Renderer, _: &Theme, bounds: Rectangle, _: mouse::Cursor) -> Vec<canvas::Geometry> {
        let mut f = Frame::new(renderer, bounds.size());
        let (b, k) = (bounds.size(), self.skin);
        for y in [0.0, 1.0] {
            f.stroke(&Path::line(place(b, 0.0, y), place(b, 1.0, y)), Stroke::default().with_width(1.0).with_color(fade(k.line, 0.6)));
        }
        let line = Path::new(|p| {
            p.move_to(place(b, 0.0, 0.0));
            (1..=90).for_each(|i| p.line_to(place(b, i as f32 / 90.0, at(&self.curve, i as f32 / 90.0))));
        });
        for (width, a) in [(7.0, 0.14), (2.2, 1.0)] {
            f.stroke(&line, Stroke::default().with_width(width).with_color(fade(k.accent, a)).with_line_cap(LineCap::Round));
        }
        // A light runs along it, and stops for a moment at the end.
        let t = (self.time % 1.9 / 1.3).min(1.0);
        let p = place(b, t, at(&self.curve, t));
        f.fill(&Path::circle(p, 9.0), fade(k.accent, 0.25));
        f.fill(&Path::circle(p, 4.0), k.fg);
        if let Curve::Bezier(c) = self.curve {
            for i in 0..2 {
                let (from, to) = (place(b, i as f32, i as f32), place(b, c[i * 2], c[i * 2 + 1]));
                f.stroke(&Path::line(from, to), Stroke::default().with_width(1.2).with_color(fade(k.second, 0.8)));
                let r = if *held == Some(i) { 9.0 } else { 7.0 };
                f.fill(&Path::circle(to, r), k.second);
                f.stroke(&Path::circle(to, r), Stroke::default().with_width(2.0).with_color(k.fg));
            }
        }
        vec![f.into_geometry()]
    }

    fn mouse_interaction(&self, held: &Option<usize>, bounds: Rectangle, cursor: mouse::Cursor) -> mouse::Interaction {
        match (self.curve, held) {
            (Curve::Bezier(_), Some(_)) => mouse::Interaction::Grabbing,
            (Curve::Bezier(_), None) if cursor.is_over(bounds) => mouse::Interaction::Grab,
            _ => mouse::Interaction::default(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn curves_begin_and_end_right() {
        for c in [Curve::Bezier([0.23, 1.0, 0.32, 1.0]), Curve::Bezier([0.5, 0.5, 0.5, 0.5]), Curve::Spring([238.0, 24.0]), Curve::Spring([160.0, 7.0]), Curve::Spring([100.0, 60.0])] {
            assert!(at(&c, 0.0).abs() < 0.01 && (at(&c, 1.0) - 1.0).abs() < 0.01, "{c:?}");
        }
        assert!((at(&Curve::Bezier([0.5, 0.5, 0.5, 0.5]), 0.3) - 0.3).abs() < 0.02, "a straight line");
        assert!((0..100).any(|i| at(&Curve::Spring([160.0, 7.0]), i as f32 / 100.0) > 1.2), "bounces");
    }
}
