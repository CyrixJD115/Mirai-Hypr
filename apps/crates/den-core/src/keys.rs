//! Shortcuts as people make them: what a new one can do, whose keys they are,
//! and what a key that was pressed is called.

mod names;
pub use names::{Layout, Pressed};

use crate::hypr;
use crate::settings::desk::{Act, Bind, media, normal};
use serde::{Deserialize, Serialize};

/// What a new shortcut can do without being told more, by group. One more is one line here.
/// `locked` and `repeat` go with it.
pub fn ready() -> Vec<Bind> {
    let one = |group: &str, name: &str, act: Act| Bind { keys: String::new(), name: name.into(), group: group.into(), act, locked: false, repeat: false };
    let panel = |group: &str, name: &str, id: &str| one(group, name, Act::Panel { panel: id.into() });
    let run = |group: &str, name: &str, command: &str| one(group, name, Act::Run { command: command.into() });
    let window = |name: &str, act: Act| one("Windows", name, act);
    let mut all = vec![
        panel("Panels", "Island", "furarchy:island"),
        panel("Panels", "Panels by keyboard", "furarchy:panelKeys"),
        panel("Panels", "Edit panels", "furarchy:panelEdit"),
        panel("Panels", "Launcher", "furarchy:launcher"),
        panel("Panels", "Themes", "furarchy:themes"),
        panel("Panels", "Right sidebar", "furarchy:control"),
        panel("Panels", "Left sidebar", "quickshell:sidebarLeftToggle"),
        panel("Panels", "Overview", "quickshell:overviewWorkspacesToggle"),
        panel("Panels", "Music", "quickshell:mediaControlsToggle"),
        panel("Panels", "Floating widgets", "quickshell:overlayToggle"),
        panel("Panels", "Arrange widgets", "furarchy:widgets"),
        panel("Panels", "All shortcuts", "quickshell:cheatsheetToggle"),
        panel("Tools", "Clipboard", "quickshell:overviewClipboardToggle"),
        panel("Tools", "Emoji", "furarchy:emoji"),
        panel("Tools", "Screenshot", "quickshell:regionScreenshot"),
        window("Close", Act::Close),
        window("Float", Act::Float),
        window("Fullscreen", Act::Fullscreen),
        window("On every workspace", Act::Pin),
        window("Centre", Act::Center),
        window("Turn the split", Act::Split),
        window("Scratchpad", Act::Scratchpad),
        window("Send to scratchpad", Act::ToScratchpad),
        window("Wider", Act::Resize { x: 60, y: 0 }),
        window("Narrower", Act::Resize { x: -60, y: 0 }),
        window("Taller", Act::Resize { x: 0, y: 60 }),
        window("Shorter", Act::Resize { x: 0, y: -60 }),
        window("Next workspace", Act::Workspace { to: "r+1".into() }),
        window("Previous workspace", Act::Workspace { to: "r-1".into() }),
        window("Empty workspace", Act::Workspace { to: "emptym".into() }),
    ];
    for to in ["left", "right", "up", "down"] {
        all.push(window(&format!("Focus {to}"), Act::Focus { to: to.into() }));
        all.push(window(&format!("Move {to}"), Act::Move { to: to.into() }));
    }
    all.extend([
        panel("Session", "Power menu", "quickshell:sessionToggle"),
        panel("Session", "Lock", "quickshell:lock"),
        run("Session", "Restart the shell", "den shell restart"),
        one("Session", "Log out", Act::LogOut),
    ]);
    all.extend(crate::paw::WAYS.iter().map(|w| run("Pawprint", w.name, w.command)));
    all.extend(media().map(|b| Bind { keys: String::new(), ..b }));
    all
}

/// The kinds of new shortcuts.
#[derive(Clone, Copy, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum What {
    /// A command.
    #[default]
    Run,
    /// To a workspace, alone or with the window.
    Go,
    Take,
    /// One of [`ready`].
    Ready,
}

/// A shortcut that is being made.
#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Draft {
    pub what: What,
    /// The command, or the number of a workspace.
    pub words: String,
    pub act: Option<Act>,
    pub name: String,
    pub keys: String,
}

impl Draft {
    /// The finished shortcut, or what is missing.
    pub fn bind(&self) -> Result<Bind, &'static str> {
        let p = self.words.trim();
        let number = || p.parse::<u16>().ok().filter(|n| *n > 0).ok_or("Type the number of a workspace.").map(|n| n.to_string());
        let made = |name: String, group: &str, act| Bind { keys: String::new(), name, group: group.into(), act, locked: false, repeat: false };
        let b = match self.what {
            What::Run if p.is_empty() => return Err("Type a command or program to run."),
            What::Run => made(p.split_whitespace().next().unwrap_or(p).to_owned(), "Apps", Act::Run { command: p.into() }),
            What::Go => made(format!("Go to {p}"), "Workspaces", Act::Workspace { to: number()? }),
            What::Take => made(format!("Take the window to {p}"), "Workspaces", Act::Take { to: number()? }),
            What::Ready => ready().into_iter().find(|b| self.act.as_ref() == Some(&b.act)).ok_or("Choose what it does.")?,
        };
        if self.keys.is_empty() {
            return Err("Record the keys first.");
        }
        let name = if self.name.trim().is_empty() { b.name } else { self.name.trim().chars().take(40).collect() };
        Ok(Bind { keys: self.keys.clone(), name, ..b })
    }
}

/// Who has these keys now, besides the one that wants them.
pub fn owner(binds: &[Bind], wants: Option<usize>, keys: &str) -> Option<usize> {
    let keys = normal(keys);
    (0..binds.len()).find(|&i| Some(i) != wants && !keys.is_empty() && normal(&binds[i].keys) == keys)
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

/// Is it one of those that somebody looks for: by its name, group, command or keys?
pub fn fits(b: &Bind, words: &str) -> bool {
    let words = words.trim().to_lowercase();
    let command = if let Act::Run { command } = &b.act { command.as_str() } else { "" };
    let said = format!("{} {} {command} {}", b.name, b.group, caps(&b.keys).join(" ")).to_lowercase();
    words.is_empty() || said.contains(&words) || normal(&b.keys).contains(&normal(&words))
}

/// While keys are recorded, Hyprland must not act on them. It goes back by
/// itself after a while, so a crash of ours can't take the shortcuts away. A
/// submap needs a shortcut in it, or Hyprland does not know it.
pub fn hush(on: bool) -> Result<(), String> {
    hypr::eval(if on {
        "(function() DEN_RECORD = (DEN_RECORD or 0) + 1 local me = DEN_RECORD \
          hl.define_submap('den_record', function() hl.bind('SUPER + CTRL + ALT + SHIFT + F35', function() end) end) \
          hl.dispatch(hl.dsp.submap('den_record')) \
          hl.timer(function() if DEN_RECORD == me and hl.get_current_submap() == 'den_record' then hl.dispatch(hl.dsp.submap('reset')) end end, { timeout = 12000, type = 'oneshot' }) end)()"
    } else {
        "hl.dispatch(hl.dsp.submap('reset'))"
    })
}

/// Keys as they stand on their caps: `SUPER + SHIFT + comma` is Super, ⇧ and a comma.
pub fn caps(keys: &str) -> Vec<String> {
    let sign = |p: &str| match p {
        "Return" => "⏎", "BackSpace" => "⌫", "Escape" => "Esc", "Prior" => "Page up", "Next" => "Page down",
        "left" => "←", "right" => "→", "up" => "↑", "down" => "↓",
        "comma" => ",", "period" => ".", "slash" => "/", "backslash" => "\\", "semicolon" => ";", "apostrophe" => "'", "grave" => "`",
        "bracketleft" => "[", "bracketright" => "]", "minus" => "-", "equal" => "=", "plus" => "Plus",
        "mouse:272" => "Left button", "mouse:273" => "Right button", "mouse:274" => "Middle button", "mouse_up" => "Wheel up", "mouse_down" => "Wheel down",
        "XF86AudioRaiseVolume" => "Volume up", "XF86AudioLowerVolume" => "Volume down", "XF86AudioMute" => "Mute", "XF86AudioMicMute" => "Microphone",
        "XF86AudioPlay" => "Play", "XF86AudioNext" => "Next track", "XF86AudioPrev" => "Previous track", "XF86AudioStop" => "Stop",
        "XF86MonBrightnessUp" => "Brighter", "XF86MonBrightnessDown" => "Darker",
        p if p.len() == 1 => return p.to_uppercase(),
        p => return names::keypad(p).or_else(|| names::sign_of(p)).unwrap_or_else(|| p.trim_start_matches("XF86").to_owned()),
    }.to_owned();
    // Somebody may have written them in another way.
    keys.split('+').map(str::trim).filter(|p| !p.is_empty()).map(|p| match p.to_uppercase().as_str() {
        "SUPER" | "MOD4" | "WIN" => "Super".into(),
        "SHIFT" => "⇧".into(),
        "CTRL" | "CONTROL" => "Ctrl".into(),
        "ALT" | "MOD1" => "Alt".into(),
        _ => sign(p),
    }).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::settings::desk::{conflicts, default_binds};

    #[test]
    fn keys_belong_to_one() {
        let mut all = default_binds();
        assert_eq!((owner(&all, Some(1), "super+return"), owner(&all, Some(0), "super+return"), owner(&all, None, "")), (Some(0), None, None));
        assign(&mut all, 1, "super+return");
        assert!(all[0].keys.is_empty() && all[1].keys == "super+return" && conflicts(&all).is_empty());
    }

    #[test]
    fn new_shortcuts_need_everything() {
        let mut d = Draft::default();
        assert!(d.bind().unwrap_err().contains("command"));
        d.words = "kitty btop".into();
        assert!(d.bind().unwrap_err().contains("keys"));
        d.keys = "SUPER + B".into();
        let b = d.bind().unwrap();
        assert_eq!((b.name.as_str(), b.act), ("kitty", Act::Run { command: "kitty btop".into() }));
        for words in ["zero", "0", ""] {
            assert!(Draft { what: What::Go, words: words.into(), ..d.clone() }.bind().unwrap_err().contains("number"));
        }
        let go = Draft { what: What::Take, words: " 7 ".into(), name: "  Over there ".into(), ..d.clone() }.bind().unwrap();
        assert_eq!((go.name.as_str(), go.act), ("Over there", Act::Take { to: "7".into() }));
        assert!(Draft { what: What::Ready, ..d.clone() }.bind().is_err());
        let louder = ready().into_iter().find(|b| b.name == "Louder").unwrap();
        let made = Draft { what: What::Ready, act: Some(louder.act), ..d }.bind().unwrap();
        assert!(made.locked && made.repeat && made.keys == "SUPER + B" && made.group == "Media", "as the one that comes with the desktop");
    }

    #[test]
    fn what_can_be_chosen_is_there_once() {
        let all = ready();
        for (i, b) in all.iter().enumerate() {
            assert!(b.keys.is_empty() && !all[..i].iter().any(|o| o.act == b.act || (&o.group, &o.name) == (&b.group, &b.name)), "{}", b.name);
        }
        // Whoever removed one of the first ones finds it here again.
        let acts = default_binds();
        let gone: Vec<&str> = acts.iter().filter(|b| matches!(b.act, Act::Panel { .. } | Act::Close | Act::Float | Act::Split | Act::LogOut | Act::Focus { .. } | Act::Move { .. }) && !all.iter().any(|r| r.act == b.act)).map(|b| b.name.as_str()).collect();
        assert_eq!(gone, Vec::<&str>::new());
    }

    #[test]
    fn finding_and_showing() {
        let all = default_binds();
        let found = |w: &str| all.iter().filter(|b| fits(b, w)).map(|b| b.name.as_str()).collect::<Vec<_>>();
        assert_eq!(found("kitty"), ["Terminal"]);
        assert_eq!(found("super + q"), ["Close"]);
        assert_eq!(found("shift+super+v"), ["Clipboard history"]);
        assert_eq!(found("volume down"), ["Softer"]);
        assert_eq!((found("  ").len(), found("nobody has this").len()), (all.len(), 0));
        assert_eq!(caps("SUPER + SHIFT + comma"), ["Super", "⇧", ","]);
        assert_eq!(caps("shift+Mod4 + q"), ["⇧", "Super", "Q"]);
        assert_eq!(caps("XF86Calculator"), ["Calculator"]);
        assert_eq!(caps("CTRL + KP_End"), ["Ctrl", "Num 1"]);
        assert!(caps("").is_empty());
    }
}
