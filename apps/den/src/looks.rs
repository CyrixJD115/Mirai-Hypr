//! Saved looks: the whole desktop as it is, to come back to.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page};
use den_core::settings::Store;
use fur_ui::FONT;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press};
use iced::widget::{column, container, row, text_input};
use iced::{Center, Fill};
use serde_json::{Value, json};
use std::path::PathBuf;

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

fn folder() -> PathBuf {
    den_core::config_dir().join("furarchy/looks")
}

fn file(name: &str) -> Result<PathBuf, String> {
    let name = name.trim();
    if name.is_empty() || name.starts_with('.') || name.contains(['/', '\0']) || name.len() > 80 {
        return Err("give the look a plain name".into());
    }
    Ok(folder().join(format!("{name}.json")))
}

/// Names, and what theme is in them. The newest first.
pub fn list() -> Vec<(String, String)> {
    let mut all: Vec<_> = std::fs::read_dir(folder())
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| {
            let v: Value = serde_json::from_slice(&std::fs::read(e.path()).ok()?).ok()?;
            let name = e.path().file_stem()?.to_str()?.to_owned();
            let widgets = v["widgets"].as_array().map_or(0, Vec::len);
            let theme = den_core::packs::short_name(v["look"]["theme"].as_str().unwrap_or("?")).to_owned();
            let theme = if theme.starts_with("wall-") { "colours from its wallpaper".into() } else { theme };
            Some((e.metadata().ok()?.modified().ok()?, (name, format!("{theme}, {} settings, {widgets} widgets", v["settings"].as_object().map_or(0, serde_json::Map::len)))))
        })
        .collect();
    all.sort_by(|a, b| b.0.cmp(&a.0));
    all.into_iter().map(|a| a.1).collect()
}

pub fn save(s: &Store, name: &str) -> Result<(), String> {
    let f = file(name)?;
    let mut v = s.whole();
    v["made_by"] = json!(format!("den {}", env!("CARGO_PKG_VERSION")));
    den_core::desktop::write(&f, &serde_json::to_vec_pretty(&v).expect("plain data")).map_err(|e| format!("{}: {e}", f.display()))
}

pub fn wear(s: &mut Store, name: &str) -> Result<(), String> {
    let v = std::fs::read(file(name)?).map_err(|_| format!("there is no look '{name}'"))?;
    s.set_whole(&format!("Look {name}"), &serde_json::from_slice(&v).map_err(|e| format!("{name}: {e}"))?)
}

/// To the trash, not away for good.
pub fn remove(name: &str) -> Result<(), String> {
    let out = std::process::Command::new("gio").arg("trash").arg(file(name)?).status().map_err(|e| format!("gio: {e}"))?;
    if out.success() { Ok(()) } else { Err("it could not be moved to the trash".into()) }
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
    let words = "Theme, wallpapers, windows, animations, bar, dock, island, sidebars and widgets, all in one. Shortcuts, input and permissions stay as they are.";
    let mut out = column![heading(den, "Looks", "One desktop, many moods"), gap(20), arrive(k, a, container(column![form, gap(12), iced::widget::text(words).size(12).font(FONT).color(k.dim)]).padding([18, 22]).width(Fill).panel(k, 22.0)), gap(16)];
    let all = list();
    for (i, (name, about)) in all.into_iter().enumerate() {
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
