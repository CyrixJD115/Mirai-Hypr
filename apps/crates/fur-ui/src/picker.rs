//! A colour picker: a square for strength and brightness, a bar for the hue.

use crate::{Skin, fade};
use iced::widget::canvas::{self, Action, Canvas, Frame, Path, Stroke, gradient};
use iced::{Color, Element, Event, Fill, Point, Rectangle, Renderer, Size, Theme, mouse};

const BAR: f32 = 18.0;
const GAP: f32 = 14.0;

/// Hue, saturation and value from 0 to 1.
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub struct Hsv(pub f32, pub f32, pub f32);

impl From<Color> for Hsv {
    fn from(c: Color) -> Self {
        let hi = c.r.max(c.g).max(c.b);
        let d = hi - c.r.min(c.g).min(c.b);
        let h = if d <= f32::EPSILON {
            0.0
        } else if hi == c.r {
            ((c.g - c.b) / d).rem_euclid(6.0)
        } else if hi == c.g {
            (c.b - c.r) / d + 2.0
        } else {
            (c.r - c.g) / d + 4.0
        };
        Self(h / 6.0, if hi > 0.0 { d / hi } else { 0.0 }, hi)
    }
}

impl From<Hsv> for Color {
    fn from(Hsv(h, s, v): Hsv) -> Self {
        let f = |n: f32| {
            let k = (n + h * 6.0) % 6.0;
            (v - v * s * k.min(4.0 - k).clamp(0.0, 1.0)).clamp(0.0, 1.0)
        };
        Color::from_rgb(f(5.0), f(3.0), f(1.0))
    }
}

pub struct Picker<M> {
    /// Kept as HSV: grey has no hue, and the bar must not jump because of it.
    pub at: Hsv,
    pub skin: Skin,
    pub on_change: fn(Hsv) -> M,
}

impl<M: Clone + 'static> Picker<M> {
    pub fn view<'a>(self, height: f32) -> Element<'a, M> {
        Canvas::new(self).width(Fill).height(height).into()
    }
}

#[derive(Default, Clone, Copy, PartialEq)]
pub enum Held {
    #[default]
    Nothing,
    Square,
    Bar,
}

fn parts(size: Size) -> (Rectangle, Rectangle) {
    let square = Rectangle::new(Point::ORIGIN, Size::new(size.width, size.height - BAR - GAP));
    (square, Rectangle::new(Point::new(0.0, size.height - BAR), Size::new(size.width, BAR)))
}

impl<M: Clone> canvas::Program<M> for Picker<M> {
    type State = Held;

    fn update(&self, held: &mut Held, event: &Event, bounds: Rectangle, cursor: mouse::Cursor) -> Option<Action<M>> {
        let Event::Mouse(event) = event else { return None };
        let (square, bar) = parts(bounds.size());
        match event {
            mouse::Event::ButtonPressed(mouse::Button::Left) => {
                let p = cursor.position_in(bounds)?;
                *held = if square.contains(p) { Held::Square } else if bar.contains(p) { Held::Bar } else { Held::Nothing };
            }
            mouse::Event::ButtonReleased(mouse::Button::Left) => *held = Held::Nothing,
            mouse::Event::CursorMoved { .. } => {}
            _ => return None,
        }
        // Dragging goes on outside, up to the edge.
        let p = cursor.position_from(bounds.position())?;
        let x = (p.x / bounds.width).clamp(0.0, 1.0);
        let Hsv(h, s, v) = self.at;
        let to = match held {
            Held::Nothing => return None,
            Held::Square => Hsv(h, x, 1.0 - (p.y / square.height).clamp(0.0, 1.0)),
            Held::Bar => Hsv(x.min(0.9999), s, v),
        };
        Some(Action::publish((self.on_change)(to)).and_capture())
    }

    fn draw(&self, _: &Held, renderer: &Renderer, _: &Theme, bounds: Rectangle, _: mouse::Cursor) -> Vec<canvas::Geometry> {
        let mut frame = Frame::new(renderer, bounds.size());
        let (square, bar) = parts(bounds.size());
        let Hsv(h, s, v) = self.at;
        let shape = Path::rounded_rectangle(square.position(), square.size(), 14.0.into());
        let end = Point::new(square.width, 0.0);
        frame.fill(&shape, gradient::Linear::new(Point::ORIGIN, end).add_stop(0.0, Color::WHITE).add_stop(1.0, Hsv(h, 1.0, 1.0).into()));
        let down = Point::new(0.0, square.height);
        frame.fill(&shape, gradient::Linear::new(Point::ORIGIN, down).add_stop(0.0, Color::TRANSPARENT).add_stop(1.0, Color::BLACK));
        let hues = (0..=6).fold(gradient::Linear::new(bar.position(), Point::new(bar.width, bar.y)), |g, i| {
            g.add_stop(i as f32 / 6.0, Hsv(i as f32 / 6.0 % 1.0, 1.0, 1.0).into())
        });
        frame.fill(&Path::rounded_rectangle(bar.position(), bar.size(), (BAR / 2.0).into()), hues);
        let mut knob = |at: Point, inside: Color| {
            let c = Path::circle(at, 7.0);
            frame.fill(&c, inside);
            frame.stroke(&c, Stroke::default().with_width(4.0).with_color(fade(self.skin.ink, 0.6)));
            frame.stroke(&c, Stroke::default().with_width(2.0).with_color(Color::WHITE));
        };
        knob(Point::new(s * square.width, (1.0 - v) * square.height), self.at.into());
        knob(Point::new((h * bar.width).clamp(8.0, bar.width - 8.0), bar.y + BAR / 2.0), Hsv(h, 1.0, 1.0).into());
        vec![frame.into_geometry()]
    }

    fn mouse_interaction(&self, held: &Held, bounds: Rectangle, cursor: mouse::Cursor) -> mouse::Interaction {
        if *held != Held::Nothing || cursor.is_over(bounds) { mouse::Interaction::Crosshair } else { mouse::Interaction::default() }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn colours_survive_the_picker() {
        for c in ["#00E0F0", "#F06A98", "#081020", "#FFFFFF", "#000000", "#FF8A3C"] {
            assert_eq!(crate::to_hex(Hsv::from(crate::hex(c)).into()), c);
        }
    }
}
