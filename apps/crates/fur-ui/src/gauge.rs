//! Rings that fill in segments, and lines that show the last minute.

use crate::{Skin, fade, mix};
use iced::widget::canvas::{self, Canvas, Frame, LineCap, Path, Stroke, gradient, path};
use iced::{Element, Fill, Point, Radians, Rectangle, Renderer, Theme, Vector, mouse};
use std::f32::consts::TAU;

pub struct Ring {
    pub value: f32,
    pub size: f32,
    pub width: f32,
    pub segments: usize,
    pub skin: Skin,
    pub danger: bool,
}

impl Ring {
    pub fn view<'a, M: 'a>(self) -> Element<'a, M> {
        let size = self.size;
        Canvas::new(self).width(size).height(size).into()
    }
}

impl<M> canvas::Program<M> for Ring {
    type State = ();

    fn draw(&self, _: &(), renderer: &Renderer, _: &Theme, bounds: Rectangle, _: mouse::Cursor) -> Vec<canvas::Geometry> {
        let mut frame = Frame::new(renderer, bounds.size());
        let r = self.size / 2.0 - self.width * 2.2;
        let step = TAU / self.segments as f32;
        let tone = if self.danger { self.skin.danger } else { self.skin.accent };
        for i in 0..self.segments {
            let at = i as f32 * step - TAU / 4.0;
            let arc = Path::new(|b| {
                b.arc(path::Arc { center: frame.center(), radius: r, start_angle: Radians(at + step * 0.15), end_angle: Radians(at + step * 0.85) });
            });
            // The last one lights up gradually, so the ring moves smoothly.
            let lit = (self.value.clamp(0.0, 1.0) * self.segments as f32 - i as f32).clamp(0.0, 1.0);
            if lit > 0.0 {
                frame.stroke(&arc, Stroke::default().with_width(self.width * 3.4).with_color(fade(tone, 0.13 * lit)));
            }
            let color = mix(fade(self.skin.line, 0.55), tone, lit);
            frame.stroke(&arc, Stroke::default().with_width(self.width).with_color(color));
        }
        vec![frame.into_geometry()]
    }
}

/// The recent past of a value from 0 to 1, newest last.
pub struct Trace {
    pub past: Vec<f32>,
    /// How far the newest sample has slid in, 0 to 1.
    pub slide: f32,
    /// Samples that fit.
    pub room: usize,
    pub skin: Skin,
    pub second: bool,
}

impl Trace {
    pub fn view<'a, M: 'a>(self, height: f32) -> Element<'a, M> {
        Canvas::new(self).width(Fill).height(height).into()
    }
}

impl<M> canvas::Program<M> for Trace {
    type State = ();

    fn draw(&self, _: &(), renderer: &Renderer, _: &Theme, bounds: Rectangle, _: mouse::Cursor) -> Vec<canvas::Geometry> {
        let mut frame = Frame::new(renderer, bounds.size());
        let (w, h) = (bounds.width, bounds.height);
        let tone = if self.second { self.skin.second } else { self.skin.accent };
        for i in 1..4 {
            let y = h * i as f32 / 4.0;
            frame.stroke(&Path::line(Point::new(0.0, y), Point::new(w, y)), Stroke::default().with_width(1.0).with_color(fade(self.skin.line, 0.18)));
        }
        if self.past.len() > 1 {
            let gap = w / (self.room.max(3) - 2) as f32;
            let n = self.past.len();
            let at = |i: usize| Point::new(w - (n - 1 - i) as f32 * gap + (1.0 - self.slide) * gap, h - 2.0 - self.past[i].clamp(0.0, 1.0) * (h - 6.0));
            let curve = |b: &mut path::Builder| {
                for i in 1..n {
                    let (a, c) = (at(i - 1), at(i));
                    let half = Vector::new(gap / 2.0, 0.0);
                    b.bezier_curve_to(a + half, c - half, c);
                }
            };
            let area = Path::new(|b| {
                b.move_to(Point::new(at(0).x, h));
                b.line_to(at(0));
                curve(b);
                b.line_to(Point::new(at(n - 1).x, h));
                b.close();
            });
            let wash = gradient::Linear::new(Point::ORIGIN, Point::new(0.0, h)).add_stop(0.0, fade(tone, 0.34)).add_stop(1.0, fade(tone, 0.0));
            frame.fill(&area, wash);
            let line = Path::new(|b| {
                b.move_to(at(0));
                curve(b);
            });
            for (width, a) in [(5.0, 0.14), (1.6, 1.0)] {
                frame.stroke(&line, Stroke::default().with_width(width).with_color(fade(tone, a)).with_line_cap(LineCap::Round));
            }
        }
        vec![frame.into_geometry()]
    }
}
