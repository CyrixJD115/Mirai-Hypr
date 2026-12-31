//! Saved looks: the whole desktop as it is, to come back to.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page};
use den_core::looks::{list, remove, save, wear};
use fur_ui::FONT;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press};
use iced::widget::{column, container, row, text_input};
use iced::{Center, Fill};

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Name(String),
    Save,
    Wear(String),
    Remove(String),
}

#[derive(Default)]
pub struct State {
    pub name: String,
}

fn send(m: Message) -> M {
    M::Looks(m)
}

pub fn view(den: &Den) -> El<'_, M> {
    let (a, k) = den.arriving(1);
    let name = den.looks.name.as_str();
    let form = row![
        text_input("name it, such as Cosy evening", name).on_input(|t| send(Message::Name(t))).on_submit(send(Message::Save)).size(14).font(FONT).padding([9, 14]).width(320).style(input_style(k)),
        press(k, Tone::Main, icon::PLUS, "Save this desktop", (!name.trim().is_empty()).then_some(send(Message::Save)))
    ]
    .spacing(10)
    .align_y(Center);
    let words = "Theme, wallpapers, windows, animations, panels, island, sidebars and widgets, all in one. Shortcuts, input and permissions stay as they are.";
    let mut out = column![heading(den, "Looks", "One desktop, many moods"), gap(20), arrive(k, a, container(column![form, gap(12), iced::widget::text(words).size(12).font(FONT).color(k.dim)]).padding([18, 22]).width(Fill).panel(k, 22.0)), gap(16)];
    let all = list();
    for (i, l) in all.into_iter().enumerate() {
        let (about, name) = (l.about(), l.name);
        let (a, k) = den.arriving(2 + i);
        let line = row![column![caps(&name, k.fg), label(about, 11.0, k.dim)].spacing(5).width(Fill), press(k, Tone::Main, icon::CHECK, "Put it on", Some(send(Message::Wear(name.clone())))), press(k, Tone::Danger, icon::TRASH, "", Some(send(Message::Remove(name))))].spacing(8).align_y(Center);
        out = out.push(arrive(k, a, container(line).padding([14, 20]).width(Fill).panel(k, 18.0))).push(gap(10));
    }
    page(den, out)
}

impl Den {
    pub fn looks(&mut self, m: Message) -> iced::Task<M> {
        match m {
            Message::Name(t) => self.looks.name = t.chars().take(60).collect(),
            Message::Save => {
                self.store.flush();
                let result = save(&self.store, &self.looks.name);
                if result.is_ok() {
                    let words = format!("Saved {}.", self.looks.name.trim());
                    self.looks.name.clear();
                    self.say(words, false, false);
                }
                self.changed(result);
            }
            Message::Wear(name) => {
                let result = wear(&mut self.store, &name);
                if result.is_ok() {
                    self.say(format!("Wearing {name}."), false, true);
                }
                self.changed(result);
                return self.refresh();
            }
            Message::Remove(name) => match remove(&name) {
                Ok(()) => self.say(format!("{name} is in the trash."), false, false),
                Err(e) => self.say(e, true, false),
            },
        }
        iced::Task::none()
    }
}
