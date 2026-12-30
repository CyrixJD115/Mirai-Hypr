//! Shortcuts: see them, press new ones, add your own.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page};
use den_core::hypr;
use den_core::settings::desk::{Act, Bind, conflicts, normal};
use fur_ui::widgets::{El, Tone, arrive, caps, field, gap, icon, input_style, label, press, rule};
use fur_ui::{FONT, Skin, fade};
use iced::keyboard::{self, Key, key::Named};
use iced::widget::{column, container, row, space, text, text_input};
use iced::{Border, Center, Fill};

type M = app::Message;

/// Things a new shortcut can do.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum What {
    Run,
    Panel,
    Workspace,
    Take,
    Window,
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
}

pub struct Draft {
    what: What,
    name: String,
    param: String,
    act: Act,
    keys: String,
}

const PANELS: [(&str, &str); 16] = [
    ("furarchy:island", "Island"), ("furarchy:panelKeys", "Panels by keyboard"), ("furarchy:panelEdit", "Edit panels"),
    ("furarchy:launcher", "Launcher"), ("furarchy:themes", "Themes"), ("furarchy:control", "Right sidebar"), ("quickshell:sidebarLeftToggle", "Left sidebar"),
    ("quickshell:overviewWorkspacesToggle", "Overview"), ("quickshell:mediaControlsToggle", "Music"), ("quickshell:overlayToggle", "Floating widgets"),
    ("quickshell:overviewClipboardToggle", "Clipboard"), ("furarchy:emoji", "Emoji"), ("quickshell:regionScreenshot", "Screenshot"),
    ("quickshell:regionRecord", "Record an area"), ("quickshell:sessionToggle", "Power menu"), ("quickshell:lock", "Lock"),
];
fn window_acts() -> Vec<(&'static str, Act)> {
    vec![
        ("Close", Act::Close), ("Float", Act::Float), ("Fullscreen", Act::Fullscreen), ("On every workspace", Act::Pin), ("Centre", Act::Center), ("Turn the split", Act::Split),
        ("Scratchpad", Act::Scratchpad), ("Send to scratchpad", Act::ToScratchpad), ("Wider", Act::Resize { x: 60, y: 0 }), ("Narrower", Act::Resize { x: -60, y: 0 }),
        ("Taller", Act::Resize { x: 0, y: 60 }), ("Shorter", Act::Resize { x: 0, y: -60 }), ("Next workspace", Act::Workspace { to: "r+1".into() }), ("Previous workspace", Act::Workspace { to: "r-1".into() }),
        ("Empty workspace", Act::Workspace { to: "emptym".into() }), ("Log out", Act::LogOut),
    ]
}

/// Give the keys to one shortcut and take them from any other.
pub fn assign(binds: &mut [Bind], i: usize, keys: &str) {
    for (j, b) in binds.iter_mut().enumerate() {
        if j == i {
            b.keys = keys.into();
        } else if normal(&b.keys) == normal(keys) {
            b.keys.clear();
        }
    }
}

/// While keys are recorded, Hyprland must not act on them. It goes back by
/// itself after a while, so a crash of ours can't take the shortcuts away.
pub fn hush(on: bool) {
    let lua = if on {
        "(function() hl.define_submap('den_record', function() end) hl.dispatch(hl.dsp.submap('den_record')) hl.timer(function() if hl.get_current_submap() == 'den_record' then hl.dispatch(hl.dsp.submap('reset')) end end, { timeout = 12000, type = 'oneshot' }) end)()"
    } else {
        "hl.dispatch(hl.dsp.submap('reset'))"
    };
    if let Err(e) = hypr::eval(lua) {
        eprintln!("den: {e}");
    }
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

pub fn draft() -> Draft {
    Draft { what: What::Run, name: String::new(), param: String::new(), act: Act::Close, keys: String::new() }
}

impl Draft {
    pub fn edit(&mut self, m: Message) {
        match m {
            Message::What(w) => (self.what, self.param) = (w, String::new()),
            Message::Name(n) => self.name = n.chars().take(40).collect(),
            Message::Param(p) => self.param = p,
            Message::Act(a) => self.act = a,
            _ => {}
        }
    }

    pub fn record(&mut self, keys: String) {
        self.keys = keys;
    }

    /// The finished shortcut, or what is missing.
    pub fn bind(&self) -> Result<Bind, &'static str> {
        let p = self.param.trim();
        let number = || p.parse::<u16>().ok().filter(|n| *n > 0).ok_or("Type the number of a workspace.");
        let (act, name, group) = match self.what {
            What::Run if p.is_empty() => return Err("Type a command or program to run."),
            What::Run => (Act::Run { command: p.into() }, p.split_whitespace().next().unwrap_or(p).to_owned(), "Apps"),
            What::Panel => {
                let (id, n) = PANELS.iter().find(|(id, _)| *id == p).ok_or("Choose a panel.")?;
                (Act::Panel { panel: (*id).into() }, (*n).to_owned(), "Panels")
            }
            What::Workspace => (Act::Workspace { to: number()?.to_string() }, format!("Go to {p}"), "Workspaces"),
            What::Take => (Act::Take { to: number()?.to_string() }, format!("Take the window to {p}"), "Workspaces"),
            What::Window => (self.act.clone(), window_acts().into_iter().find(|(_, a)| *a == self.act).map_or("Window".into(), |(n, _)| n.into()), "Windows"),
        };
        if self.keys.is_empty() {
            return Err("Record the keys first.");
        }
        let name = if self.name.trim().is_empty() { name } else { self.name.trim().to_owned() };
        Ok(Bind { keys: self.keys.clone(), name, group: group.into(), act, locked: false, repeat: false })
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
    row(keys.split('+').map(|p| {
        let p = p.trim();
        let shown = match p {
            "SUPER" => "Super", "SHIFT" => "⇧", "CTRL" => "Ctrl", "ALT" => "Alt", "Return" => "⏎", "left" => "←", "right" => "→", "up" => "↑", "down" => "↓", "comma" => ",", "period" => ".", "slash" => "/",
            "mouse:272" => "Left button", "mouse:273" => "Right button", p => p.trim_start_matches("XF86"),
        };
        container(text(shown.to_owned()).size(12).font(FONT).color(k.fg)).padding([4, 9]).style(move |_| container::Style { background: Some(fade(k.line, 0.35).into()), border: Border { color: fade(k.line, 0.9), width: 1.0, radius: fur_ui::round(7.0).into() }, ..Default::default() }).into()
    }))
    .spacing(5)
    .into()
}

pub fn view(den: &Den) -> El<'_, M> {
    let (a, k) = den.arriving(1);
    let binds = den.store.binds();
    let clash = conflicts(binds);
    let clashing = |i: usize| clash.iter().any(|(x, y)| *x == i || *y == i);
    let words = den.keys.filter.trim().to_lowercase();
    let pressed = normal(&words);
    let hit = |b: &Bind| words.is_empty() || format!("{} {}", b.name, b.group).to_lowercase().contains(&words) || normal(&b.keys).contains(&pressed);
    let mut groups: Vec<&str> = vec![];
    binds.iter().for_each(|b| if !groups.contains(&b.group.as_str()) { groups.push(&b.group) });

    let search = text_input("terminal, workspace, super + q…", &den.keys.filter).on_input(|t| send(Message::Filter(t))).size(14).font(FONT).padding([10, 14]).style(input_style(k));
    let bar = row![search, press(k, Tone::Main, icon::PLUS, "New", Some(send(Message::New)))].spacing(12).align_y(Center);
    let mut out = column![heading(den, "Shortcuts", "Under your fingers"), gap(22), arrive(k, a, bar), gap(20)];
    for (n, g) in groups.into_iter().enumerate() {
        let (a, k) = den.arriving(2 + n);
        let mine: Vec<_> = binds.iter().enumerate().filter(|(_, b)| b.group == g && hit(b)).collect();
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
pub fn recorder<'a>(den: &'a Den, k: Skin, target: Option<usize>, keys: &str) -> El<'a, M> {
    let name = target.and_then(|i| den.store.binds().get(i)).map_or("New shortcut", |b| b.name.as_str());
    let taken = den.store.binds().iter().enumerate().find(|(i, b)| Some(*i) != target && !keys.is_empty() && normal(&b.keys) == normal(keys)).map(|(_, b)| b.name.clone());
    let shown: El<M> = if keys.is_empty() { label("Press the keys…", 18.0, k.accent) } else { chips(k, keys) };
    let note = match (&taken, keys.is_empty()) {
        (Some(other), _) => label(format!("{other} has these keys now. It will lose them."), 12.0, k.danger),
        (None, true) => label("Escape alone cancels.", 12.0, k.dim),
        (None, false) => label("Free to use.", 12.0, k.dim),
    };
    column![
        caps(name, k.second),
        container(shown).center_x(Fill).padding([26, 0]),
        container(note).center_x(Fill),
        gap(22),
        row![press(k, Tone::Quiet, "", "Again", (!keys.is_empty()).then_some(send(Message::Record(target)))), space().width(Fill), press(k, Tone::Quiet, "", "Cancel", Some(send(Message::Cancel))), press(k, Tone::Main, icon::CHECK, if taken.is_some() { "Take them" } else { "Keep" }, (!keys.is_empty()).then_some(send(Message::Keep)))].spacing(8)
    ]
    .into()
}

pub fn maker<'a>(d: &'a Draft, k: Skin) -> El<'a, M> {
    let kinds = [(What::Run, "Run"), (What::Panel, "Panel"), (What::Window, "Window"), (What::Workspace, "Go to"), (What::Take, "Take to")];
    let pill = |on: bool, name: &str, m: Message| press(k, if on { Tone::Main } else { Tone::Quiet }, "", name, Some(send(m)));
    let details: El<M> = match d.what {
        What::Run => field(k, "Command", "firefox, or kitty btop", &d.param, "param", false, |t| send(Message::Param(t)), None),
        What::Workspace | What::Take => field(k, "Workspace", "a number", &d.param, "param", false, |t| send(Message::Param(t)), None),
        What::Panel => row(PANELS.iter().map(|(id, n)| pill(d.param == *id, n, Message::Param((*id).into())))).wrap().into(),
        What::Window => row(window_acts().into_iter().map(|(n, a)| pill(d.act == a, n, Message::Act(a.clone())))).wrap().into(),
    };
    let ready = d.bind();
    let missing = ready.as_ref().err().map_or("", |e| e);
    column![
        caps("New shortcut", k.second),
        row(kinds.map(|(w, n)| pill(d.what == w, n, Message::What(w)))).wrap(),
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

    #[test]
    fn keys_belong_to_one() {
        let mut all = den_core::settings::desk::default_binds();
        assign(&mut all, 1, "super+return");
        assert!(all[0].keys.is_empty() && all[1].keys == "super+return" && conflicts(&all).is_empty());
    }

    #[test]
    fn new_shortcuts_need_everything() {
        let mut d = draft();
        assert!(d.bind().is_err());
        d.edit(Message::Param("kitty btop".into()));
        assert!(d.bind().unwrap_err().contains("keys"));
        d.record("SUPER + B".into());
        let b = d.bind().unwrap();
        assert_eq!((b.name.as_str(), b.act), ("kitty", Act::Run { command: "kitty btop".into() }));
        d.edit(Message::What(What::Workspace));
        d.edit(Message::Param("zero".into()));
        assert!(d.bind().is_err());
    }
}
