//! Shortcuts: see them, press new ones, add your own.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page};
use den_core::keys::{self, Draft};
use den_core::settings::desk::{Act, conflicts};
use fur_ui::widgets::{El, Tone, arrive, caps, field, gap, icon, input_style, label, press, rule};
use fur_ui::{FONT, Skin, fade};
use iced::keyboard::{self, Key, key::Named};
use iced::widget::{column, container, row, space, text, text_input};
use iced::{Border, Center, Fill};

type M = app::Message;

/// Things a new shortcut can do: with words of your own, or one of a group.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum What {
    Own(keys::What),
    Group(&'static str),
}

#[derive(Clone, Debug)]
pub enum Message {
    Filter(String),
    /// Record keys for a shortcut, or for the one being made.
    Record(Option<usize>),
    Keep,
    Cancel,
    Remove(usize),
    New,
    What(What),
    Name(String),
    Param(String),
    Act(Act),
    Add,
}

#[derive(Default)]
pub struct State {
    pub filter: String,
    /// Which one is waiting for keys, and what was pressed.
    pub recording: Option<(Option<usize>, String)>,
    /// Since when keys are being listened to; Hyprland waits only so long.
    pub listening: Option<std::time::Instant>,
    pub new: Option<Draft>,
    /// Which of the ready-made ones are shown.
    pub group: &'static str,
}

/// A pressed key as Hyprland calls it. `None` for a modifier alone.
pub fn spelled(key: &Key, mods: keyboard::Modifiers) -> Option<String> {
    let name = match key.as_ref() {
        Key::Character(c) => match c {
            " " => "Space".into(), "," => "comma".into(), "." => "period".into(), "/" => "slash".into(), "\\" => "backslash".into(), ";" => "semicolon".into(),
            "'" => "apostrophe".into(), "[" => "bracketleft".into(), "]" => "bracketright".into(), "-" => "minus".into(), "=" => "equal".into(), "`" => "grave".into(),
            c => c.to_uppercase(),
        },
        Key::Named(n) => match n {
            Named::Shift | Named::Control | Named::Alt | Named::Super | Named::Meta | Named::AltGraph | Named::CapsLock | Named::Fn => return None,
            Named::Enter => "Return".into(),
            Named::ArrowLeft => "left".into(),
            Named::ArrowRight => "right".into(),
            Named::ArrowUp => "up".into(),
            Named::ArrowDown => "down".into(),
            Named::PageUp => "Prior".into(),
            Named::PageDown => "Next".into(),
            Named::PrintScreen => "Print".into(),
            Named::Backspace => "BackSpace".into(),
            n => format!("{n:?}"), // Tab, Escape, Space, Home, F5: the same names
        },
        Key::Unidentified => return None,
    };
    let mut out = String::new();
    for (on, m) in [(mods.logo(), "SUPER + "), (mods.control(), "CTRL + "), (mods.alt(), "ALT + "), (mods.shift(), "SHIFT + ")] {
        if on {
            out += m;
        }
    }
    Some(out + &name)
}

/// Change a shortcut that is being made.
pub fn edit(s: &mut State, m: Message) {
    let Some(d) = &mut s.new else { return };
    match m {
        Message::What(What::Own(w)) => (d.what, d.words, s.group) = (w, String::new(), ""),
        Message::What(What::Group(g)) => (d.what, d.act, s.group) = (keys::What::Ready, None, g),
        Message::Name(n) => d.name = n.chars().take(40).collect(),
        Message::Param(p) => d.words = p,
        Message::Act(a) => d.act = Some(a),
        _ => {}
    }
}

fn send(m: Message) -> M {
    M::Keys(m)
}

/// Keys as little caps.
fn chips<'a>(k: Skin, keys: &str) -> El<'a, M> {
    if keys.is_empty() {
        return label("not set", 12.0, fade(k.dim, 0.7));
    }
    row(keys::caps(keys).into_iter().map(|shown| {
        container(text(shown).size(12).font(FONT).color(k.fg)).padding([4, 9]).style(move |_| container::Style { background: Some(fade(k.line, 0.35).into()), border: Border { color: fade(k.line, 0.9), width: 1.0, radius: fur_ui::round(7.0).into() }, ..Default::default() }).into()
    }))
    .spacing(5)
    .into()
}

pub fn view(den: &Den) -> El<'_, M> {
    let (a, k) = den.arriving(1);
    let binds = den.store.binds();
    let clash = conflicts(binds);
    let clashing = |i: usize| clash.iter().any(|(x, y)| *x == i || *y == i);
    let mut groups: Vec<&str> = vec![];
    binds.iter().for_each(|b| if !groups.contains(&b.group.as_str()) { groups.push(&b.group) });

    let search = text_input("terminal, workspace, super + q…", &den.keys.filter).on_input(|t| send(Message::Filter(t))).size(14).font(FONT).padding([10, 14]).style(input_style(k));
    let bar = row![search, press(k, Tone::Main, icon::PLUS, "New", Some(send(Message::New)))].spacing(12).align_y(Center);
    let mut out = column![heading(den, "Shortcuts", "Under your fingers"), gap(22), arrive(k, a, bar), gap(20)];
    for (n, g) in groups.into_iter().enumerate() {
        let (a, k) = den.arriving(2 + n);
        let mine: Vec<_> = binds.iter().enumerate().filter(|(_, b)| b.group == g && keys::fits(b, &den.keys.filter)).collect();
        if mine.is_empty() {
            continue;
        }
        let rows = column(mine.into_iter().map(|(i, b)| {
            let name = label(b.name.as_str(), 14.0, if clashing(i) { k.danger } else { k.fg });
            let note = clashing(i).then(|| label("used twice", 11.0, k.danger));
            let mouse = b.keys.contains("mouse:");
            let edit = press(k, Tone::Quiet, icon::PENCIL, "", (!mouse).then_some(send(Message::Record(Some(i)))));
            row![name, note, space().width(Fill), chips(k, &b.keys), edit, press(k, Tone::Danger, icon::TRASH, "", Some(send(Message::Remove(i))))].spacing(10).align_y(Center).padding([3, 8]).into()
        }));
        out = out.push(arrive(k, a, column![container(caps(g, k.second)).padding([0, 18]), gap(8), container(rows).padding(9).width(Fill).panel(k, 20.0), gap(18)]));
    }
    page(den, out)
}

/// Waiting for keys.
pub fn recorder<'a>(den: &'a Den, k: Skin, target: Option<usize>, pressed: &str) -> El<'a, M> {
    let name = target.and_then(|i| den.store.binds().get(i)).map_or("New shortcut", |b| b.name.as_str());
    let taken = keys::owner(den.store.binds(), target, pressed).map(|i| den.store.binds()[i].name.clone());
    let shown: El<M> = if pressed.is_empty() { label("Press the keys…", 18.0, k.accent) } else { chips(k, pressed) };
    let note = match (&taken, pressed.is_empty()) {
        (Some(other), _) => label(format!("{other} has these keys now. It will lose them."), 12.0, k.danger),
        (None, true) => label("Escape alone cancels.", 12.0, k.dim),
        (None, false) => label("Free to use.", 12.0, k.dim),
    };
    column![
        caps(name, k.second),
        container(shown).center_x(Fill).padding([26, 0]),
        container(note).center_x(Fill),
        gap(22),
        row![press(k, Tone::Quiet, "", "Again", (!pressed.is_empty()).then_some(send(Message::Record(target)))), space().width(Fill), press(k, Tone::Quiet, "", "Cancel", Some(send(Message::Cancel))), press(k, Tone::Main, icon::CHECK, if taken.is_some() { "Take them" } else { "Keep" }, (!pressed.is_empty()).then_some(send(Message::Keep)))].spacing(8)
    ]
    .into()
}

pub fn maker<'a>(d: &'a Draft, group: &'static str, k: Skin) -> El<'a, M> {
    use keys::What as Own;
    let kinds = [(What::Own(Own::Run), "Run"), (What::Group("Panels"), "Panel"), (What::Group("Tools"), "Tool"), (What::Group("Windows"), "Window"), (What::Group("Session"), "Session"), (What::Group("Media"), "Media"), (What::Own(Own::Go), "Go to"), (What::Own(Own::Take), "Take to")];
    let now = if d.what == Own::Ready { What::Group(group) } else { What::Own(d.what) };
    let pill = |on: bool, name: &str, m: Message| press(k, if on { Tone::Main } else { Tone::Quiet }, "", name, Some(send(m)));
    let details: El<M> = match d.what {
        Own::Run => field(k, "Command", "firefox, or kitty btop", &d.words, "param", false, |t| send(Message::Param(t)), None),
        Own::Go | Own::Take => field(k, "Workspace", "a number", &d.words, "param", false, |t| send(Message::Param(t)), None),
        Own::Ready => row(keys::ready().into_iter().filter(|b| b.group == group).map(|b| pill(d.act.as_ref() == Some(&b.act), &b.name, Message::Act(b.act.clone())))).wrap().into(),
    };
    let ready = d.bind();
    let missing = ready.as_ref().err().map_or("", |e| e);
    column![
        caps("New shortcut", k.second),
        row(kinds.map(|(w, n)| pill(now == w, n, Message::What(w)))).wrap(),
        details,
        field(k, "Name", "optional", &d.name, "name", false, |t| send(Message::Name(t)), None),
        rule(fade(k.line, 0.4)),
        row![chips(k, &d.keys), space().width(Fill), press(k, if d.keys.is_empty() { Tone::Main } else { Tone::Quiet }, "", "Record keys", Some(send(Message::Record(None))))].align_y(Center),
        label(missing, 12.0, k.dim),
        row![space().width(Fill), press(k, Tone::Quiet, "", "Cancel", Some(send(Message::Cancel))), press(k, Tone::Main, icon::PLUS, "Add", ready.is_ok().then_some(send(Message::Add)))].spacing(8)
    ]
    .spacing(16)
    .into()
}

#[cfg(test)]
mod tests {
    use super::*;
    use iced::keyboard::Modifiers as Mods;

    #[test]
    fn spells_keys_as_hyprland_does() {
        let c = |s: &str| Key::Character(s.into());
        assert_eq!(spelled(&c("q"), Mods::LOGO | Mods::SHIFT).unwrap(), "SUPER + SHIFT + Q");
        assert_eq!(spelled(&c(","), Mods::LOGO).unwrap(), "SUPER + comma");
        assert_eq!(spelled(&Key::Named(Named::F5), Mods::empty()).unwrap(), "F5");
        assert_eq!(spelled(&Key::Named(Named::ArrowLeft), Mods::CTRL | Mods::ALT).unwrap(), "CTRL + ALT + left");
        assert_eq!(spelled(&Key::Named(Named::Shift), Mods::SHIFT), None);
    }
}
