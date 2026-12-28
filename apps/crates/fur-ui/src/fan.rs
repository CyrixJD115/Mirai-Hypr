//! A curve like that of a fan: points to drag, over what is happening now.

use crate::{Skin, fade, mix};
use iced::widget::canvas::{self, Action, Canvas, Frame, LineCap, LineDash, LineJoin, Path, Stroke, Text};
use iced::{Element, Event, Fill, Point, Rectangle, Renderer, Size, Theme, keyboard, mouse};

/// Both 0 to 100.
pub type At = (f64, f64);

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Edit {
    /// This one is meant from now on.
    Choose(usize),
    Move(usize, At),
    Add(At),
    Remove(usize),
}

pub struct Fan<M> {
    pub points: Vec<At>,
    pub chosen: usize,
    /// Straight lines between the points, or a jump at each.
    pub steps: bool,
    /// The load now, and as the curve sees it.
    pub now: Option<(f32, f32)>,
    /// A curve that can't be changed: only looked at.
    pub locked: bool,
    pub most: usize,
    pub skin: Skin,
    pub names: (&'static str, &'static str),
    pub on_edit: fn(Edit) -> M,
}

const LEFT: f32 = 44.0;
const RIGHT: f32 = 18.0;
const TOP: f32 = 16.0;
const BOTTOM: f32 = 30.0;
const REACH: f32 = 16.0;

fn place(b: Size, (x, y): At) -> Point {
    Point::new(LEFT + x as f32 / 100.0 * (b.width - LEFT - RIGHT), TOP + (1.0 - y as f32 / 100.0) * (b.height - TOP - BOTTOM))
}

fn read(b: Size, p: Point) -> At {
    let part = |v: f32| f64::from((v * 100.0).round().clamp(0.0, 100.0));
    (part((p.x - LEFT) / (b.width - LEFT - RIGHT)), part(1.0 - (p.y - TOP) / (b.height - TOP - BOTTOM)))
}

/// Points stay in order: none passes its neighbours.
pub fn within(points: &[At], i: usize, (x, y): At) -> At {
    let low = if i > 0 { points[i - 1].0 + 1.0 } else { 0.0 };
    let high = points.get(i + 1).map_or(100.0, |p| p.0 - 1.0);
    (x.clamp(low.min(high), high.max(low)), y.clamp(0.0, 100.0))
}

impl<M: Clone + 'static> Fan<M> {
    pub fn view<'a>(self, height: f32) -> Element<'a, M> {
        Canvas::new(self).width(Fill).height(height).into()
    }
}

impl<M> Fan<M> {
    fn under(&self, b: Size, p: Point) -> Option<usize> {
        let far = |i: &usize| place(b, self.points[*i]).distance(p);
        (0..self.points.len()).min_by(|a, b| far(a).total_cmp(&far(b))).filter(|i| far(i) <= REACH)
    }

    fn level(&self, x: f64) -> f64 {
        den_core::tuner::at(&self.points, self.steps, x)
    }
}

impl<M: Clone> canvas::Program<M> for Fan<M> {
    /// The point that is held.
    type State = Option<usize>;

    fn update(&self, held: &mut Option<usize>, event: &Event, bounds: Rectangle, cursor: mouse::Cursor) -> Option<Action<M>> {
        if self.locked {
            return None;
        }
        let b = bounds.size();
        let tell = |e: Edit| Some(Action::publish((self.on_edit)(e)).and_capture());
        match event {
            Event::Mouse(mouse::Event::ButtonPressed(mouse::Button::Left)) => {
                let p = cursor.position_in(bounds)?;
                if let Some(i) = self.under(b, p) {
                    *held = Some(i);
                    return tell(Edit::Choose(i));
                }
                let new = read(b, p);
                let free = p.x >= LEFT - 6.0 && p.y <= b.height - BOTTOM + 6.0 && self.points.iter().all(|q| q.0 != new.0);
                if !free || self.points.len() >= self.most {
                    return None;
                }
                // It can be dragged on at once.
                *held = Some(self.points.iter().filter(|q| q.0 < new.0).count());
                tell(Edit::Add(new))
            }
            Event::Mouse(mouse::Event::ButtonPressed(mouse::Button::Right)) => {
                let i = self.under(b, cursor.position_in(bounds)?)?;
                *held = None;
                if self.points.len() > 1 { tell(Edit::Remove(i)) } else { None }
            }
            Event::Mouse(mouse::Event::ButtonReleased(mouse::Button::Left)) => {
                *held = None;
                None
            }
            Event::Mouse(mouse::Event::CursorMoved { .. }) => {
                let i = (*held).filter(|i| *i < self.points.len())?;
                let to = within(&self.points, i, read(b, cursor.position_from(bounds.position())?));
                if to == self.points[i] { Some(Action::capture()) } else { tell(Edit::Move(i, to)) }
            }
            // With the pointer over it, the arrow keys do the fine work.
            Event::Keyboard(keyboard::Event::KeyPressed { key: keyboard::Key::Named(key), modifiers, .. }) => {
                use keyboard::key::Named;
                cursor.position_in(bounds)?;
                let i = self.chosen.min(self.points.len().checked_sub(1)?);
                let by = if modifiers.shift() { 5.0 } else { 1.0 };
                let (x, y) = self.points[i];
                let to = match key {
                    Named::ArrowLeft => (x - by, y),
                    Named::ArrowRight => (x + by, y),
                    Named::ArrowUp => (x, y + by),
                    Named::ArrowDown => (x, y - by),
                    Named::Delete if self.points.len() > 1 => return tell(Edit::Remove(i)),
                    _ => return None,
                };
                tell(Edit::Move(i, within(&self.points, i, to)))
            }
            _ => None,
        }
    }

    fn draw(
        &self,
        held: &Option<usize>,
        renderer: &Renderer,
        _: &Theme,
        bounds: Rectangle,
        cursor: mouse::Cursor,
    ) -> Vec<canvas::Geometry> {
        let mut f = Frame::new(renderer, bounds.size());
        let (b, k) = (bounds.size(), self.skin);
        let word = |f: &mut Frame, s: String, at: Point, size: f32, color, x: iced::advanced::text::Alignment| {
            f.fill_text(Text {
                content: s,
                position: at,
                size: size.into(),
                color,
                font: crate::FONT,
                align_x: x,
                align_y: iced::alignment::Vertical::Center,
                ..Text::default()
            });
        };
        use iced::advanced::text::Alignment::{Center, Left, Right};
        for v in [0.0, 25.0, 50.0, 75.0, 100.0] {
            let line = Stroke::default().with_width(1.0).with_color(fade(k.line, if v == 0.0 { 0.8 } else { 0.28 }));
            f.stroke(&Path::line(place(b, (0.0, v)), place(b, (100.0, v))), line);
            f.stroke(&Path::line(place(b, (v, 0.0)), place(b, (v, 100.0))), line);
            word(&mut f, format!("{v:.0}"), place(b, (0.0, v)) - iced::Vector::new(9.0, 0.0), 10.0, k.dim, Right);
            if v > 0.0 && v < 100.0 {
                word(&mut f, format!("{v:.0}"), place(b, (v, 0.0)) + iced::Vector::new(0.0, 14.0), 10.0, k.dim, Center);
            }
        }
        word(&mut f, self.names.0.into(), place(b, (100.0, 0.0)) + iced::Vector::new(0.0, 14.0), 10.0, k.dim, Right);
        word(&mut f, self.names.1.into(), place(b, (0.0, 100.0)) + iced::Vector::new(8.0, 9.0), 10.0, k.dim, Left);

        let tone = if self.locked { k.dim } else { k.accent };
        let mut way = vec![(0.0, self.level(0.0))];
        for (i, p) in self.points.iter().enumerate() {
            if self.steps && i > 0 {
                way.push((p.0, self.points[i - 1].1));
            }
            way.push(*p);
        }
        way.push((100.0, self.level(100.0)));
        let trace = |p: &mut canvas::path::Builder| {
            p.move_to(place(b, way[0]));
            way[1..].iter().for_each(|q| p.line_to(place(b, *q)));
        };
        f.fill(
            &Path::new(|p| {
                trace(p);
                p.line_to(place(b, (100.0, 0.0)));
                p.line_to(place(b, (0.0, 0.0)));
                p.close();
            }),
            fade(tone, 0.07),
        );
        for (width, a) in [(7.0, 0.13), (2.0, 1.0)] {
            f.stroke(
                &Path::new(trace),
                Stroke { line_join: LineJoin::Round, ..Stroke::default() }
                    .with_width(width)
                    .with_color(fade(tone, a))
                    .with_line_cap(LineCap::Round),
            );
        }

        if let Some((load, seen)) = self.now {
            // The load itself is a thin mark; the light is what counts.
            let mark = |v: f32| f64::from(v.clamp(0.0, 100.0));
            f.stroke(
                &Path::line(place(b, (mark(load), 0.0)), place(b, (mark(load), 100.0))),
                Stroke { line_dash: LineDash { segments: &[3.0, 5.0], offset: 0 }, ..Stroke::default() }
                    .with_width(1.0)
                    .with_color(fade(k.second, 0.75)),
            );
            let p = place(b, (mark(seen), self.level(mark(seen))));
            f.stroke(
                &Path::line(Point::new(p.x, place(b, (0.0, 0.0)).y), p),
                Stroke::default().with_width(1.0).with_color(fade(k.fg, 0.35)),
            );
            f.fill(&Path::circle(p, 11.0), fade(k.second, 0.22));
            f.fill(&Path::circle(p, 4.0), k.second);
        }

        if self.locked {
            return vec![f.into_geometry()];
        }
        let near = held.or_else(|| cursor.position_in(bounds).and_then(|p| self.under(b, p)));
        for (i, q) in self.points.iter().enumerate() {
            let (p, on) = (place(b, *q), i == self.chosen);
            let r = if near == Some(i) { 7.5 } else { 5.5 };
            if on {
                f.fill(&Path::circle(p, 13.0), fade(k.accent, 0.16));
            }
            f.fill(&Path::circle(p, r), if on { k.accent } else { mix(k.bg, k.accent, 0.25) });
            f.stroke(&Path::circle(p, r), Stroke::default().with_width(1.6).with_color(if on { k.fg } else { k.accent }));
        }
        if let Some(i) = near.filter(|i| *i < self.points.len()) {
            let (q, p) = (self.points[i], place(b, self.points[i]));
            let (up, right) = (p.y > TOP + 30.0, p.x < b.width - 90.0);
            word(
                &mut f,
                format!("{:.0} \u{2192} {:.0} %", q.0, q.1),
                p + iced::Vector::new(if right { 12.0 } else { -12.0 }, if up { -18.0 } else { 20.0 }),
                12.0,
                k.fg,
                if right { Left } else { Right },
            );
        }
        vec![f.into_geometry()]
    }

    fn mouse_interaction(&self, held: &Option<usize>, bounds: Rectangle, cursor: mouse::Cursor) -> mouse::Interaction {
        if self.locked {
            return mouse::Interaction::default();
        }
        match (held, cursor.position_in(bounds)) {
            (Some(_), _) => mouse::Interaction::Grabbing,
            (_, Some(p)) if self.under(bounds.size(), p).is_some() => mouse::Interaction::Grab,
            (_, Some(p)) if p.x > LEFT && self.points.len() < self.most => mouse::Interaction::Crosshair,
            _ => mouse::Interaction::default(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn points_are_where_they_look() {
        let b = Size::new(600.0, 260.0);
        for p in [(0.0, 0.0), (40.0, 100.0), (70.0, 50.0), (100.0, 10.0)] {
            assert_eq!(read(b, place(b, p)), p);
        }
        assert_eq!(read(b, Point::new(-50.0, 900.0)), (0.0, 0.0), "outside is the edge");
    }

    #[test]
    fn none_passes_its_neighbours() {
        let all = [(0.0, 100.0), (40.0, 90.0), (70.0, 50.0)];
        assert_eq!(within(&all, 1, (95.0, 120.0)), (69.0, 100.0));
        assert_eq!(within(&all, 1, (-5.0, -5.0)), (1.0, 0.0));
        assert_eq!(within(&all, 2, (100.0, 0.0)), (100.0, 0.0));
        assert_eq!(within(&all, 0, (80.0, 5.0)), (39.0, 5.0));
        // No room at all: it stays between them.
        assert_eq!(within(&[(3.0, 1.0), (4.0, 1.0), (5.0, 1.0)], 1, (50.0, 1.0)), (4.0, 1.0));
    }
}
