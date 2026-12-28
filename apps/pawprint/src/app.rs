//! The window: the picture in the middle, tools above it.

use fur_ui::holo::Panel;
use crate::paint::{self, At, Frame, Ink, Mark, TOOLS, Tool};
use ab_glyph::FontVec;
use fur_ui::widgets::{El, Tone, caps, icon, input_style, label, press, slide, toggle};
use fur_ui::{FONT, Skin, fade, hex};
use iced::widget::canvas::{self, Action, Canvas, Path, Stroke};
use iced::widget::image::Handle;
use iced::widget::{button, column, container, mouse_area, row, space, stack, text_input};
use iced::{Border, Center, Color, Element, Event, Fill, Point, Rectangle, Renderer, Size, Task, Theme, Vector, keyboard, mouse, window};
use image::RgbaImage;
use std::path::PathBuf;
use std::sync::Arc;

#[derive(Clone, Debug)]
pub enum Message {
    Opened(window::Id),
    Tool(Tool),
    Ink(Ink),
    Width(f64),
    Made(Vec<At>),
    Words(String),
    /// Put the words that were typed on the picture.
    Set,
    Framed(bool),
    Undo,
    Redo,
    Copy,
    Save,
    Read,
    Done(Result<String, String>, bool),
    Key(keyboard::Key, keyboard::Modifiers),
    Drag,
    Close,
}

struct App {
    base: Arc<RgbaImage>,
    font: Option<Arc<FontVec>>,
    marks: Vec<Mark>,
    undone: Vec<Mark>,
    shown: Handle,
    size: Size,
    tool: Tool,
    ink: Ink,
    width: f32,
    frame: Frame,
    /// Where words are being typed, and what.
    typing: Option<(At, String)>,
    skin: Skin,
    said: Option<(String, bool)>,
    busy: bool,
    window: Option<window::Id>,
}

fn ink(c: Color) -> Ink {
    let [r, g, b, _] = c.into_rgba8();
    [r, g, b]
}

fn color(i: Ink) -> Color {
    Color::from_rgb8(i[0], i[1], i[2])
}

fn beside<T: Send + 'static>(work: impl FnOnce() -> T + Send + 'static, done: impl Fn(T) -> Message + Send + 'static) -> Task<Message> {
    Task::future(tokio::task::spawn_blocking(work)).then(move |r| r.map_or_else(|_| Task::none(), |v| Task::done(done(v))))
}

pub fn run(base: RgbaImage) -> iced::Result {
    fur_ui::prefer_low_power();
    let (w, h) = base.dimensions();
    let size = Size::new((w as f32 + 70.0).clamp(940.0, 1500.0), (h as f32 + 190.0).clamp(480.0, 900.0));
    let base = Arc::new(base);
    let font = paint::font().map(Arc::new);
    iced::application(move || (App::new(base.clone(), font.clone()), Task::none()), App::update, App::view)
        .title("Pawprint")
        .default_font(FONT)
        .antialiasing(true)
        .style(|a: &App, _| iced::theme::Style { background_color: a.skin.ink, text_color: a.skin.fg })
        .theme(|_: &App| Theme::Dark)
        .window(window::Settings {
            size,
            min_size: Some(Size::new(860.0, 420.0)),
            decorations: false,
            platform_specific: window::settings::PlatformSpecific { application_id: "pawprint".into(), ..Default::default() },
            ..Default::default()
        })
        .subscription(|_| {
            iced::event::listen_with(|e, status, id| match e {
                Event::Window(window::Event::Opened { .. }) => Some(Message::Opened(id)),
                Event::Keyboard(keyboard::Event::KeyPressed { key, modifiers, .. }) if status == iced::event::Status::Ignored || key == keyboard::Key::Named(keyboard::key::Named::Escape) => Some(Message::Key(key, modifiers)),
                _ => None,
            })
        })
        .run()
}

impl App {
    fn new(base: Arc<RgbaImage>, font: Option<Arc<FontVec>>) -> Self {
        fur_ui::holo::choose(den_core::theme::hologram()); { let (h, l) = den_core::theme::frames(); fur_ui::holo::frame(h, l) }
        let p = den_core::theme::palette();
        let skin = Skin::from(&p);
        let (w, h) = base.dimensions();
        Self {
            shown: Handle::from_rgba(w, h, base.as_raw().clone()), size: Size::new(w as f32, h as f32), base, font, marks: vec![], undone: vec![],
            tool: Tool::Arrow, ink: ink(skin.accent), width: 5.0, frame: Frame { on: false, from: ink(hex(&p.accent)), to: ink(hex(&p.bg)) },
            typing: None, skin, said: None, busy: false, window: None,
        }
    }

    fn draw(&mut self) {
        let im = paint::all(&self.base, &self.marks, self.font.as_deref());
        self.shown = Handle::from_rgba(im.width(), im.height(), im.into_raw());
    }

    fn add(&mut self, at: Vec<At>, words: String) {
        if self.tool == Tool::Crop {
            self.marks.retain(|m| m.tool != Tool::Crop);
        }
        self.marks.push(Mark { tool: self.tool, at, ink: self.ink, width: self.width, words });
        self.undone.clear();
        self.draw();
    }

    /// Do something with the finished picture; `true` closes the window after.
    fn finish(&mut self, close: bool, act: impl FnOnce(&RgbaImage) -> Result<String, String> + Send + 'static) -> Task<Message> {
        if self.busy {
            return Task::none();
        }
        self.busy = true;
        let (base, marks, font, frame) = (self.base.clone(), self.marks.clone(), self.font.clone(), self.frame);
        beside(move || act(&paint::finish(&base, &marks, font.as_deref(), frame)), move |r| Message::Done(r, close))
    }

    fn update(&mut self, message: Message) -> Task<Message> {
        match message {
            Message::Opened(id) => self.window = Some(id),
            Message::Tool(t) => (self.tool, self.typing) = (t, None),
            Message::Ink(i) => self.ink = i,
            Message::Width(w) => self.width = w as f32,
            Message::Made(at) => {
                if self.tool == Tool::Text {
                    self.typing = Some((at[0], String::new()));
                    return iced::widget::operation::focus("words");
                }
                self.add(at, String::new());
            }
            Message::Words(t) => {
                if let Some(now) = &mut self.typing {
                    now.1 = t;
                }
            }
            Message::Set => {
                if let Some((at, words)) = self.typing.take().filter(|t| !t.1.trim().is_empty()) {
                    self.add(vec![at], words);
                }
            }
            Message::Framed(on) => self.frame.on = on,
            Message::Undo => {
                if let Some(m) = self.marks.pop() {
                    self.undone.push(m);
                    self.draw();
                }
            }
            Message::Redo => {
                if let Some(m) = self.undone.pop() {
                    self.marks.push(m);
                    self.draw();
                }
            }
            Message::Copy => return self.finish(true, |i| crate::copy(i).map(|()| "Copied".into())),
            Message::Save => return self.finish(false, |i| crate::save(i).map(|f: PathBuf| format!("Saved as {}", f.display()))),
            Message::Read => return self.finish(false, |i| crate::words(i).map(|t| format!("Copied {} words", t.split_whitespace().count()))),
            Message::Done(r, close) => {
                self.busy = false;
                if close && r.is_ok() {
                    return iced::exit();
                }
                self.said = Some(match r { Ok(t) => (t, false), Err(e) => (e, true) });
            }
            Message::Key(key, mods) => {
                use keyboard::key::Named;
                let m = match key.as_ref() {
                    keyboard::Key::Named(Named::Escape) if self.typing.is_some() => {
                        self.typing = None;
                        return Task::none();
                    }
                    keyboard::Key::Named(Named::Escape) => Message::Close,
                    keyboard::Key::Named(Named::Enter) => Message::Copy,
                    keyboard::Key::Character("z") if mods.control() && mods.shift() => Message::Redo,
                    keyboard::Key::Character("z") if mods.control() => Message::Undo,
                    keyboard::Key::Character("y") if mods.control() => Message::Redo,
                    keyboard::Key::Character("c") if mods.control() => Message::Copy,
                    keyboard::Key::Character("s") if mods.control() => Message::Save,
                    keyboard::Key::Character(c) if !mods.control() => match c.parse::<usize>().ok().and_then(|n| TOOLS.get(n.checked_sub(1)?)) {
                        Some(t) => Message::Tool(t.0),
                        None => return Task::none(),
                    },
                    _ => return Task::none(),
                };
                return self.update(m);
            }
            Message::Drag => return self.window.map_or_else(Task::none, window::drag),
            Message::Close => return iced::exit(),
        }
        Task::none()
    }

    fn view(&self) -> Element<'_, Message> {
        let k = self.skin;
        let tools = row(TOOLS.iter().map(|(t, symbol, name)| press(k, if *t == self.tool { Tone::Main } else { Tone::Quiet }, symbol, name, Some(Message::Tool(*t))))).spacing(1);
        let top = row![tools, mouse_area(container(space()).width(Fill).height(32)).on_press(Message::Drag), press(k, Tone::Quiet, icon::CLOSE, "", Some(Message::Close))].align_y(Center);
        let inks = [k.accent, k.second, k.danger, k.good, Color::from_rgb8(255, 196, 64), Color::WHITE, Color::BLACK].map(|c| {
            let mine = ink(c) == self.ink;
            button(space()).width(22).height(22).on_press(Message::Ink(ink(c))).style(move |_, _| button::Style { background: Some(c.into()), border: Border { color: if mine { k.fg } else { fade(k.dim, 0.5) }, width: if mine { 2.5 } else { 1.0 }, radius: fur_ui::round(99.0).into() }, ..Default::default() }).into()
        });
        let mut middle = row![row(inks).spacing(7), container(slide(k, (2.0, 16.0, 1.0), f64::from(self.width), Message::Width)).width(130), space().width(Fill)].spacing(20).align_y(Center);
        if let Some((_, words)) = &self.typing {
            middle = middle.push(text_input("type, then Enter", words).id("words").on_input(Message::Words).on_submit(Message::Set).size(13).font(FONT).padding([6, 12]).width(260).style(input_style(k)));
        }
        middle = middle.push(row![label("Frame", 12.0, k.dim), toggle(k, self.frame.on, Some(Message::Framed(!self.frame.on)))].spacing(10).align_y(Center));
        // Two sheets: within one, pictures are always drawn above shapes.
        let sheet = |top| Canvas::new(Sheet { app: self, top }).width(Fill).height(Fill);
        let picture = stack![sheet(false), sheet(true)];
        let said: El<'_, Message> = self.said.as_ref().map_or_else(|| caps(&format!("{} × {}", self.size.width, self.size.height), k.dim), |(t, bad)| label(t.clone(), 11.0, if *bad { k.danger } else { k.accent }));
        let go = |m| (!self.busy).then_some(m);
        let foot = row![
            press(k, Tone::Quiet, icon::UNDO, "", (!self.marks.is_empty()).then_some(Message::Undo)), press(k, Tone::Quiet, icon::REDO, "", (!self.undone.is_empty()).then_some(Message::Redo)),
            container(said).width(Fill).padding([0, 12]),
            press(k, Tone::Quiet, "\u{F0284}", "Copy the words", go(Message::Read)), press(k, Tone::Quiet, icon::DOWN, "Save", go(Message::Save)), press(k, Tone::Main, icon::COPY, "Copy", go(Message::Copy)),
        ]
        .spacing(4)
        .align_y(Center);
        column![container(column![top, middle].spacing(8)).padding([10, 14]).panel(k, 18.0), picture, foot].spacing(10).padding(12).into()
    }
}

struct Sheet<'a> {
    app: &'a App,
    /// The upper sheet has the lines being drawn, and takes the mouse.
    top: bool,
}

impl Sheet<'_> {
    /// Where the picture is, and how much smaller.
    fn fit(&self, room: Size) -> (Rectangle, f32) {
        let s = self.app.size;
        let edge = if self.app.frame.on { s.width.max(s.height) / 18.0 } else { 0.0 };
        let z = (room.width / (s.width + edge * 2.0)).min(room.height / (s.height + edge * 2.0)).min(1.0);
        let (w, h) = (s.width * z, s.height * z);
        (Rectangle { x: (room.width - w) / 2.0, y: (room.height - h) / 2.0, width: w, height: h }, z)
    }
}

impl canvas::Program<Message> for Sheet<'_> {
    type State = Vec<At>;

    fn update(&self, drawn: &mut Vec<At>, event: &Event, bounds: Rectangle, cursor: mouse::Cursor) -> Option<Action<Message>> {
        if !self.top {
            return None;
        }
        let (r, z) = self.fit(bounds.size());
        let to = |p: Point| ((p.x - r.x) / z, (p.y - r.y) / z);
        match event {
            Event::Mouse(mouse::Event::ButtonPressed(mouse::Button::Left)) => {
                let p = cursor.position_in(bounds).filter(|p| r.contains(*p))?;
                if matches!(self.app.tool, Tool::Text | Tool::Number) {
                    return Some(Action::publish(Message::Made(vec![to(p)])).and_capture());
                }
                *drawn = vec![to(p)];
                Some(Action::capture())
            }
            Event::Mouse(mouse::Event::CursorMoved { .. }) if !drawn.is_empty() => {
                let p = to(cursor.position_from(bounds.position())?);
                if self.app.tool != Tool::Pen {
                    drawn.truncate(1);
                }
                drawn.push(p);
                Some(Action::request_redraw().and_capture())
            }
            Event::Mouse(mouse::Event::ButtonReleased(mouse::Button::Left)) if !drawn.is_empty() => {
                let at = std::mem::take(drawn);
                let far = at.last().map_or(0.0, |b| (b.0 - at[0].0).hypot(b.1 - at[0].1));
                Some(if far < 3.0 && self.app.tool != Tool::Pen { Action::request_redraw() } else { Action::publish(Message::Made(at)).and_capture() })
            }
            _ => None,
        }
    }

    fn draw(&self, drawn: &Vec<At>, renderer: &Renderer, _: &Theme, bounds: Rectangle, _: mouse::Cursor) -> Vec<canvas::Geometry> {
        let (a, k) = (self.app, self.app.skin);
        let (r, z) = self.fit(bounds.size());
        let mut over = canvas::Frame::new(renderer, bounds.size());
        if !self.top && a.frame.on {
            let e = a.size.width.max(a.size.height) / 18.0 * z;
            let around = Rectangle { x: r.x - e, y: r.y - e, width: r.width + e * 2.0, height: r.height + e * 2.0 };
            let shades = canvas::gradient::Linear::new(around.position(), Point::new(around.x + around.width, around.y + around.height)).add_stop(0.0, color(a.frame.from)).add_stop(1.0, color(a.frame.to));
            over.fill(&Path::rectangle(around.position(), around.size()), shades);
        }
        if !self.top {
            over.draw_image(r, &a.shown);
            return vec![over.into_geometry()];
        }
        let at = |p: At| Point::new(p.0 * z + r.x, p.1 * z + r.y);
        let mut show = |tool: Tool, pts: &[At], c: Color, width: f32| {
            let (Some(&s), Some(&e)) = (pts.first(), pts.last()) else { return };
            let line = Stroke::default().with_color(c).with_width((width * z).max(1.0)).with_line_cap(canvas::LineCap::Round).with_line_join(canvas::LineJoin::Round);
            let (p, q) = (at(s), at(e));
            let corner = Point::new(p.x.min(q.x), p.y.min(q.y));
            let size = Size::new((p.x - q.x).abs(), (p.y - q.y).abs());
            match tool {
                Tool::Arrow => paint::arrow(s, e, width).iter().for_each(|l| over.stroke(&Path::line(at(l.0), at(l.1)), line)),
                Tool::Pen => {
                    let path = Path::new(|b| {
                        b.move_to(p);
                        pts.iter().for_each(|x| b.line_to(at(*x)));
                    });
                    over.stroke(&path, line);
                }
                Tool::Marker => over.stroke(&Path::line(p, q), line.with_width(width * 3.6 * z).with_color(fade(c, 0.38))),
                Tool::Hide => over.fill_rectangle(corner, size, Color { r: c.r / 4.0, g: c.g / 4.0, b: c.b / 4.0, a: 1.0 }),
                Tool::Crop => {
                    let dark = fade(k.ink, 0.72);
                    let (right, low) = (corner.x + size.width, corner.y + size.height);
                    over.fill_rectangle(r.position(), Size::new(r.width, (corner.y - r.y).max(0.0)), dark);
                    over.fill_rectangle(Point::new(r.x, low), Size::new(r.width, (r.y + r.height - low).max(0.0)), dark);
                    over.fill_rectangle(Point::new(r.x, corner.y), Size::new((corner.x - r.x).max(0.0), size.height), dark);
                    over.fill_rectangle(Point::new(right, corner.y), Size::new((r.x + r.width - right).max(0.0), size.height), dark);
                    over.stroke(&Path::rectangle(corner, size), Stroke::default().with_color(k.accent).with_width(1.5));
                }
                _ => over.stroke(&Path::rectangle(corner, size), line),
            }
        };
        if drawn.is_empty() || a.tool != Tool::Crop {
            a.marks.iter().filter(|m| m.tool == Tool::Crop).for_each(|m| show(Tool::Crop, &m.at, k.accent, 1.0));
        }
        show(a.tool, drawn, color(a.ink), a.width);
        if let Some((p, words)) = &a.typing {
            over.fill_text(canvas::Text { content: format!("{words}|"), position: at(*p) + Vector::ZERO, color: color(a.ink), size: ((12.0 + a.width * 3.0) * z).into(), font: FONT, ..Default::default() });
        }
        vec![over.into_geometry()]
    }

    fn mouse_interaction(&self, _: &Vec<At>, bounds: Rectangle, cursor: mouse::Cursor) -> mouse::Interaction {
        if cursor.position_in(bounds).is_some_and(|p| self.fit(bounds.size()).0.contains(p)) { mouse::Interaction::Crosshair } else { mouse::Interaction::default() }
    }
}
