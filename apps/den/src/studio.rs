//! Making a theme. The whole window wears it while you work.

use fur_ui::holo::Panel;
use crate::app::{self, Den, hsv_of};
use crate::themes::{emblem, picture};
use den_core::packs::{Draft, Pack};
use fur_ui::picker::{Hsv, Picker};
use fur_ui::widgets::{El, Tone, arrive, caps, field, gap, icon, input_style, label, press, scroll, trace};
use fur_ui::{FONT, Skin, fade, hex, to_hex};
use iced::widget::{button, column, container, mouse_area, row, space, stack, text_input};
use iced::{Border, Center, Color, Fill, Padding};

const MAIN: [(&str, &str); 7] = [
    ("accent", "Accent"), ("blue", "Second"), ("background", "Background"), ("darker_background", "Deep background"),
    ("foreground", "Text"), ("dark_foreground", "Quiet text"), ("muted", "Lines"),
];
const TERMINAL: [(&str, &str); 5] = [("red", "Red"), ("green", "Green"), ("yellow", "Yellow"), ("orange", "Orange"), ("magenta", "Violet")];
const EFFECTS: [(&str, &str); 6] = [("strands", "Strands"), ("drift", "Specks"), ("embers", "Sparks"), ("aurora", "Aurora"), ("grid", "Neon grid"), ("none", "Still")];

#[derive(Clone, Debug)]
pub enum Message {
    /// A theme by name, or a copy of it.
    Open(String, bool),
    Fresh,
    Prompt,
    Paste,
    Import,
    Review(Result<Box<Draft>, String>),
    Export,
    Exported(Result<String, String>),
    PickLogo,
    AddPictures,
    Logo(String),
    Pictures(Vec<String>),
    Cover(String),
    Remove(String),
    Extract,
    Extracted(Result<den_core::packs::Colors, String>),
    Title(String),
    Choose(&'static str),
    Pick(Hsv),
    Code(String),
    Effect(&'static str),
    Save,
    Cancel,
}

pub struct Studio {
    pub draft: Draft,
    chosen: &'static str,
    at: Hsv,
    code: String,
    changed: bool,
}

fn light(c: Color) -> f32 {
    let f = |v: f32| if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) };
    0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b)
}

/// How well one colour reads on another, 1 to 21. Text needs about 4.5.
fn contrast(a: Color, b: Color) -> f32 {
    let (x, y) = (light(a), light(b));
    (x.max(y) + 0.05) / (x.min(y) + 0.05)
}

fn valid(code: &str) -> bool {
    code.len() == 7 && code.starts_with('#') && code[1..].bytes().all(|b| b.is_ascii_hexdigit())
}

impl Studio {
    pub fn new(p: &Pack, copy: bool) -> Self {
        let mut draft = Draft::from(p);
        if copy {
            draft.name.clear();
            draft.title = format!("{} copy", p.title);
        }
        Self::from_draft(draft)
    }

    pub fn from_draft(mut draft: Draft) -> Self {
        if !draft.wallpaper.is_empty() && !draft.wallpapers.contains(&draft.wallpaper) {
            draft.wallpapers.insert(0, draft.wallpaper.clone());
        }
        let mut s = Self { draft, chosen: "accent", at: Hsv::default(), code: String::new(), changed: false };
        s.edit(Message::Choose("accent"));
        s
    }

    pub fn ready(&self) -> bool {
        !self.draft.title.trim().is_empty() && valid(&self.code)
    }

    /// Only the colours chosen here; Den mixes the shades that belong to them.
    pub fn to_save(&self) -> Draft {
        let keep = |k: &str| MAIN.iter().chain(&TERMINAL).any(|(n, _)| *n == k);
        let mut d = self.draft.clone();
        if self.changed { d.colors.retain(|k, _| keep(k)); }
        d
    }

    pub fn edit(&mut self, message: Message) {
        match message {
            Message::Title(t) => self.draft.title = t.chars().take(80).collect(),
            Message::Logo(file) => self.draft.logo = file,
            Message::Pictures(paths) => {
                for path in paths {
                    if !self.draft.wallpapers.contains(&path) {
                        if self.draft.wallpaper.is_empty() { self.draft.wallpaper = path.clone() }
                        self.draft.wallpapers.push(path);
                    }
                }
            }
            Message::Cover(path) if self.draft.wallpapers.contains(&path) => {
                self.draft.wallpaper = path;
                self.draft.mark.clear();
            }
            Message::Remove(path) => {
                self.draft.wallpapers.retain(|p| p != &path);
                if self.draft.wallpaper == path {
                    self.draft.wallpaper = self.draft.wallpapers.first().cloned().unwrap_or_default();
                    self.draft.mark.clear();
                }
            }
            Message::Extracted(Ok(colors)) => {
                self.draft.colors = den_core::packs::complete(&colors);
                self.changed = false;
                self.edit(Message::Choose(self.chosen));
            }
            Message::Choose(k) => {
                self.chosen = k;
                self.at = hsv_of(&self.draft.colors, k);
                self.code = self.draft.colors.get(k).cloned().unwrap_or_default();
            }
            Message::Pick(at) => {
                self.changed = true;
                self.at = at;
                self.code = to_hex(at.into());
                self.draft.colors.insert(self.chosen.into(), self.code.clone());
            }
            Message::Code(c) => {
                self.code = c.trim().chars().take(7).collect();
                if valid(&self.code) {
                    self.changed = true;
                    self.at = hex(&self.code).into();
                    self.draft.colors.insert(self.chosen.into(), self.code.to_uppercase());
                }
            }
            Message::Effect(e) => self.draft.effect = e.into(),
            _ => {}
        }
    }

    fn color(&self, key: &str) -> Color {
        hex(self.draft.colors.get(key).map_or("", String::as_str))
    }

    fn hard_to_read(&self) -> Vec<&'static str> {
        let bg = self.color("background");
        [("foreground", "text", 4.5), ("dark_foreground", "quiet text", 3.0), ("accent", "accent", 3.0)]
            .into_iter()
            .filter(|(k, _, least)| contrast(self.color(k), bg) < *least)
            .map(|(_, n, _)| n)
            .collect()
    }
}

type M = app::Message;

fn swatch<'a>(s: &Studio, k: Skin, a: f32, key: &'static str, name: &'static str) -> El<'a, M> {
    let on = s.chosen == key;
    let c = fade(s.color(key), a);
    let ball = container(space()).width(22).height(22).style(move |_| container::Style {
        background: Some(c.into()),
        border: Border { color: if on { k.fg } else { fade(k.line, 0.9) }, width: 2.0, radius: fur_ui::round(99.0).into() },
        ..Default::default()
    });
    button(row![ball, label(name, 13.0, if on { k.accent } else { k.fg })].spacing(12).align_y(Center))
        .width(Fill)
        .padding([6, 9])
        .on_press(M::Studio(Message::Choose(key)))
        .style(move |_, status| button::Style {
            background: Some(fade(k.accent, if on { 0.12 } else if status == button::Status::Hovered { 0.06 } else { 0.0 }).into()),
            border: Border { radius: fur_ui::round(12.0).into(), ..Default::default() },
            ..Default::default()
        })
        .into()
}

/// A small desktop in the new colours.
fn preview<'a>(den: &Den, s: &Studio, k: Skin, a: f32) -> El<'a, M> {
    let c = |key: &str| fade(s.color(key), a);
    let words = |parts: Vec<(&'static str, Color)>| row(parts.into_iter().map(|(w, c)| label(w, 11.0, c))).spacing(6);
    let bar = container(row![emblem(&s.draft.logo, 18.0, a, k), label("Workspace 1", 10.0, c("accent")), space().width(Fill), label("10", 10.0, c("foreground")), label("42", 10.0, c("accent")), space().width(Fill), label("44°F", 10.0, c("blue"))].spacing(5).align_y(Center))
        .padding([5, 14])
        .style({ let b = fade(c("background"), 0.94); move |_| container::Style { background: Some(b.into()), border: Border { radius: iced::border::top(18.0), ..Default::default() }, ..Default::default() } });
    let terminal = container(
        column![
            words(vec![("mirai@den", c("green")), ("~", c("blue")), ("den theme next", c("foreground"))]),
            words(vec![("aurora ember synth", c("dark_foreground"))]),
            words(vec![("warning:", c("yellow")), ("far", c("orange")), ("too", c("magenta")), ("cosy", c("red"))]),
        ]
        .spacing(4),
    )
    .padding(13)
    .style({ let (b, e) = (fade(c("background"), 0.9), c("accent")); move |_| container::Style { background: Some(b.into()), border: Border { color: e, width: 1.0, radius: fur_ui::round(10.0).into() }, ..Default::default() } });
    let launcher = container(
        column![
            label("Search apps…", 11.0, c("dark_foreground")),
            trace(c("accent"), 1.0),
            container(label("Firefox", 11.0, c("accent"))).padding([4, 9]).width(Fill).style({ let b = fade(c("accent"), 0.14); move |_| container::Style { background: Some(b.into()), border: Border { radius: fur_ui::round(8.0).into(), ..Default::default() }, ..Default::default() } }),
            container(label("Files", 11.0, c("foreground"))).padding([4, 9]),
        ]
        .spacing(6),
    )
    .padding(13)
    .width(190)
    .panel(k, 16.0);
    let desk = column![
        bar,
        container(terminal).padding(Padding { top: 18.0, left: 20.0, ..Padding::ZERO }),
        container(launcher).align_right(Fill).align_bottom(Fill).padding(Padding { right: 20.0, bottom: 18.0, ..Padding::ZERO }),
    ];
    container(stack![picture(den, &s.draft.wallpaper, 296.0, 18.0, 1.0, a), desk])
        .height(296)
        .style(move |_| container::Style { background: Some(k.ink.into()), border: Border { color: fade(k.line, 0.6), width: 1.0, radius: fur_ui::round(18.0).into() }, ..Default::default() })
        .into()
}

pub fn view<'a>(den: &'a Den, s: &'a Studio) -> El<'a, M> {
    let (a0, k0) = den.arriving(0);
    let send = |m| M::Studio(m);
    let head = row![
        mouse_area(container(row![emblem(&s.draft.logo, 34.0, a0, k0), caps("Theme studio", k0.second)].spacing(12).align_y(Center)).width(Fill)).on_press(M::Drag),
        press(k0, Tone::Quiet, "", "Cancel", Some(send(Message::Cancel))),
        press(k0, Tone::Main, icon::CHECK, "Save and apply", s.ready().then_some(send(Message::Save))),
    ].spacing(8).align_y(Center);

    let (a, k) = den.arriving(1);
    let list = |all: &'static [(&str, &str)]| column(all.iter().map(|(key, name)| swatch(s, k, a, key, name)));
    let left = column![
        field(k, "Name", "call it something…", &s.draft.title, "title", false, move |t| send(Message::Title(t)), None),
        gap(24),
        caps("Colours", k.dim),
        gap(6),
        list(&MAIN),
        gap(16),
        caps("Terminal", k.dim),
        gap(6),
        list(&TERMINAL),
    ]
    .width(212);

    let (a2, k2) = den.arriving(4);
    let name = MAIN.iter().chain(&TERMINAL).find(|(key, _)| *key == s.chosen).map_or("", |(_, n)| n);
    let code = text_input("#00E0F0", &s.code)
        .on_input(move |c| send(Message::Code(c)))
        .width(98)
        .size(14)
        .padding([6, 9])
        .font(FONT)
        .style({ let mut t = k2; if !valid(&s.code) { t.fg = k2.danger } input_style(t) });
    let picker = container(column![
        row![caps(name, k2.accent), space().width(Fill), code].align_y(Center),
        gap(12),
        Picker { at: s.at, skin: k2, on_change: |at| M::Studio(Message::Pick(at)) }.view(214.0),
    ])
    .padding(18)
    .panel(k2, 20.0);

    let (a3, k3) = den.arriving(7);
    let effects = row(EFFECTS.map(|(key, name)| {
        let tone = if s.draft.effect == key { Tone::Main } else { Tone::Quiet };
        press(k3, tone, "", name, Some(send(Message::Effect(key))))
    }))
    .spacing(2)
    .wrap();
    let hard = s.hard_to_read();
    let warning = (!hard.is_empty()).then(|| container(label(format!("Hard to read on this background: {}.", hard.join(", ")), 12.0, k3.danger)).padding(Padding { top: 14.0, ..Padding::ZERO }));
    let tiles = row(s.draft.wallpapers.iter().map(|path| {
        let current = *path == s.draft.wallpaper;
        let line = if current { k.accent } else { k.line };
        let frame = container(picture(den, path, 63.0, 6.0, 1.0, a)).width(119).padding(2).style(move |_| container::Style {
            border: Border { color: line, width: 1.5, radius: 8.0.into() }, ..Default::default()
        });
        let choose = send(Message::Cover(path.clone()));
        column![
            mouse_area(frame).on_press(choose.clone()).interaction(iced::mouse::Interaction::Pointer),
            row![
                press(k, Tone::Quiet, "", if current { "Cover" } else { "Set cover" }, (!current).then_some(choose)),
                press(k, Tone::Danger, icon::CLOSE, "", Some(send(Message::Remove(path.clone())))),
            ].align_y(Center)
        ].into()
    })).spacing(10).wrap().vertical_spacing(8);
    let gallery = column![
        row![
            press(k, Tone::Quiet, icon::PENCIL, "Choose logo", Some(send(Message::PickLogo))),
            (!s.draft.logo.is_empty()).then(|| press(k, Tone::Quiet, icon::RESET, "Reset", Some(send(Message::Logo(String::new()))))),
            space().width(Fill),
            press(k, Tone::Quiet, icon::PLUS, "Add wallpapers", Some(send(Message::AddPictures))),
        ].spacing(4).align_y(Center),
        tiles,
    ].spacing(8);
    let tuning = column![
        caps("Wallpaper effect", k3.dim),
        gap(6), effects, gap(12),
        press(k3, Tone::Quiet, icon::PALETTE, "Use cover colours", (!s.draft.wallpaper.is_empty()).then_some(send(Message::Extract))),
    ];
    let controls: El<'_, M> = if den.size.width < 1050.0 {
        column![picker, tuning].spacing(16).into()
    } else {
        row![container(picker).width(Fill), container(tuning).width(Fill)].spacing(20).into()
    };
    let right = column![
        container(preview(den, s, k2, a2)).padding(Padding { top: (1.0 - a2) * 30.0, ..Padding::ZERO }),
        warning,
        gap(18),
        gallery,
        gap(18),
        controls,
    ];
    let body = column![head, gap(18), row![arrive(k, a, left), container(arrive(k, a3.max(a2), right)).width(Fill)].spacing(34)];
    scroll(den.skin(), container(body).padding(Padding { top: 38.0, bottom: 38.0, left: 46.0, right: 46.0 }))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn studio() -> Studio {
        let p = Pack {
            name: "x".into(), title: "X".into(), logo: String::new(), colors_file: Default::default(), colors: [("accent".into(), "#112233".into())].into(),
            wallpaper: String::new(), wallpapers: vec![], effect: "drift".into(), mark: vec![], mine: true, auto: false,
        };
        Studio::new(&p, true)
    }

    #[test]
    fn editing_colours() {
        let mut s = studio();
        assert_eq!((s.draft.title.as_str(), s.draft.name.as_str(), s.code.as_str()), ("X copy", "", "#112233"));
        s.edit(Message::Code("#ff88".into()));
        assert!(!s.ready() && s.draft.colors["accent"] == "#112233", "half a code changes nothing");
        s.edit(Message::Code("#ff8800".into()));
        assert!(s.ready() && s.draft.colors["accent"] == "#FF8800");
        s.edit(Message::Choose("red"));
        s.edit(Message::Pick(Hsv(0.0, 1.0, 1.0)));
        assert_eq!((s.draft.colors["red"].as_str(), s.draft.colors["accent"].as_str()), ("#FF0000", "#FF8800"));
        s.edit(Message::Title("  ".into()));
        assert!(!s.ready());
        assert_eq!(s.to_save().colors.len(), 12);
    }

    #[test]
    fn gallery_keeps_one_cover_and_clears_a_stale_halo() {
        let mut s = studio();
        s.edit(Message::Logo("leaf.png".into()));
        s.edit(Message::Pictures(vec!["dawn.webp".into(), "dusk.jpg".into(), "dawn.webp".into()]));
        assert_eq!(s.draft.wallpapers, ["dawn.webp", "dusk.jpg"]);
        assert_eq!(s.draft.wallpaper, "dawn.webp");
        s.draft.mark = vec![0.3, 0.4, 0.1];
        s.edit(Message::Cover("dusk.jpg".into()));
        assert!(s.draft.mark.is_empty());
        assert_eq!(s.to_save().wallpaper, "dusk.jpg");
        s.edit(Message::Remove("dusk.jpg".into()));
        assert_eq!(s.draft.wallpaper, "dawn.webp");
        s.edit(Message::Remove("dawn.webp".into()));
        assert!(s.to_save().wallpaper.is_empty());
        assert_eq!(s.to_save().logo, "leaf.png");
    }

    #[test]
    fn warns_about_contrast() {
        assert!(contrast(Color::WHITE, Color::BLACK) > 20.9);
        let mut s = studio();
        s.edit(Message::Choose("foreground"));
        s.edit(Message::Code("#0A1222".into()));
        assert!(s.hard_to_read().contains(&"text"));
    }
}
