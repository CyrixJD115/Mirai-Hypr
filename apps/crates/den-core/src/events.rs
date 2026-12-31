//! What happens on the desktop, and things to do when it does.

use crate::when::{self, When};
use crate::{hypr, runner};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::HashMap;
use std::io::{ErrorKind, Read};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

/// Kinds of events, what they are called, and what their word is.
pub const KINDS: [(&str, &str, &str); 10] = [
    ("window-open", "A window opens", "app or title"),
    ("window-close", "A window closes", "app"),
    ("window-focus", "A window gets the focus", "app or title"),
    ("fullscreen", "Fullscreen starts or ends", "on or off"),
    ("workspace", "Another workspace", "its number"),
    ("monitor-add", "A screen is connected", "its name"),
    ("monitor-remove", "A screen goes away", "its name"),
    ("power", "The charger goes in or out", "in or out"),
    ("battery", "The battery falls to", "percent, such as 20"),
    ("time", "It is this time", "14:30, mon-fri 9:00, every 2h or 2026-12-30 9:00"),
];

/// How each reads after "When": what happens, what leads to its word, what is
/// said for any, and the words there are where they are only a few.
pub const SAID: [(&str, &str, &str, &str, &[(&str, &str)]); 10] = [
    ("window-open", "a window opens", "from", "any app", &[]),
    ("window-close", "a window closes", "from", "any app", &[]),
    ("window-focus", "the focus goes to", "", "any window", &[]),
    ("fullscreen", "fullscreen", "", "starts or ends", &[("", "starts or ends"), ("on", "starts"), ("off", "ends")]),
    ("workspace", "you go to", "workspace", "any", &[]),
    ("monitor-add", "a screen is connected", "called", "anything", &[]),
    ("monitor-remove", "a screen goes away", "called", "anything", &[]),
    ("power", "the charger goes", "", "in or out", &[("", "in or out"), ("in", "in"), ("out", "out")]),
    ("battery", "the battery falls to", "", "20 %", &[]),
    ("time", "it is", "", "mon-fri 9:00", &[]),
];

/// "a window opens from kitty", "fullscreen starts".
pub fn said(on: &str, about: &str) -> String {
    let Some((_, what, link, any, words)) = SAID.iter().find(|s| s.0 == on) else { return format!("{on} {about}").trim().to_owned() };
    let about = about.trim();
    let word = words.iter().find(|w| w.0 == about).map_or(about, |w| w.1);
    match (word.is_empty(), words.is_empty() && !link.is_empty()) {
        (true, true) => (*what).to_owned(),
        (true, false) => format!("{what} {any}"),
        _ => [what, link, word].iter().filter(|w| !w.is_empty()).copied().collect::<Vec<_>>().join(" "),
    }
}

#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Event {
    pub kind: &'static str,
    /// An app's class, a workspace, a screen, a time…
    pub what: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub title: String,
}

impl Event {
    /// Whether it is about this. Empty is about anything.
    pub fn is(&self, word: &str) -> bool {
        let w = word.trim().to_lowercase();
        let has = |s: &str| s.to_lowercase().contains(&w);
        match self.kind {
            _ if w.is_empty() => true,
            "window-open" | "window-close" | "window-focus" => has(&self.what) || has(&self.title),
            "battery" => w.trim_end_matches('%').trim_end() == self.what,
            "time" => format!("{w:0>5}") == self.what,
            _ => self.what.to_lowercase() == w,
        }
    }
}

pub struct Events {
    socket: UnixStream,
    rest: Vec<u8>,
    waiting: std::collections::VecDeque<Event>,
    /// Classes of windows by address: closing only tells the address.
    apps: HashMap<String, String>,
    power: Option<bool>,
    charge: Option<u32>,
    minute: String,
    checked: Instant,
}

fn supply(name: &str) -> Option<String> {
    let all = std::fs::read_dir("/sys/class/power_supply").ok()?;
    let want = if name == "online" { "Mains" } else { "Battery" };
    let of = |p: &Path, f: &str| std::fs::read_to_string(p.join(f)).ok().map(|t| t.trim().to_owned());
    all.flatten().map(|e| e.path()).find(|p| of(p, "type").as_deref() == Some(want) && of(p, "scope").as_deref() != Some("Device")).and_then(|p| of(&p, name))
}

fn clock() -> String {
    // The C library knows the time zone; `date` asks it.
    std::process::Command::new("date").arg("+%H:%M").output().map(|o| String::from_utf8_lossy(&o.stdout).trim().to_owned()).unwrap_or_default()
}

impl Events {
    pub fn listen() -> Result<Self, String> {
        let var = |k| std::env::var_os(k).ok_or("Hyprland is not running");
        let path = PathBuf::from(var("XDG_RUNTIME_DIR")?).join("hypr").join(var("HYPRLAND_INSTANCE_SIGNATURE")?).join(".socket2.sock");
        let socket = UnixStream::connect(path).map_err(|e| format!("Hyprland tells nothing: {e}"))?;
        let mut apps = HashMap::new();
        for c in hypr::json("clients").ok().and_then(|v| v.as_array().cloned()).unwrap_or_default() {
            if let (Some(a), Some(c)) = (c["address"].as_str(), c["class"].as_str()) {
                apps.insert(a.trim_start_matches("0x").to_owned(), c.to_owned());
            }
        }
        let mut e = Self { socket, rest: vec![], waiting: Default::default(), apps, power: None, charge: None, minute: clock(), checked: Instant::now() };
        e.check(); // where things stand is no event
        e.waiting.clear();
        Ok(e)
    }

    /// Take in one line from Hyprland.
    fn hear(&mut self, line: &str) {
        let Some((name, data)) = line.split_once(">>") else { return };
        let mut say = |kind, what: &str, title: &str| self.waiting.push_back(Event { kind, what: what.into(), title: title.into() });
        match name {
            "openwindow" => {
                let mut p = data.splitn(4, ',');
                if let (Some(a), _, Some(class), title) = (p.next(), p.next(), p.next(), p.next()) {
                    self.apps.insert(a.into(), class.into());
                    say("window-open", class, title.unwrap_or_default());
                }
            }
            "closewindow" => {
                let class = self.apps.remove(data).unwrap_or_default();
                say("window-close", &class, "");
            }
            "activewindow" if data != "," => {
                let (class, title) = data.split_once(',').unwrap_or((data, ""));
                say("window-focus", class, title);
            }
            // Watcher housekeeping, not user-facing reaction kinds.
            "configreloaded" | "focusedmon" | "activespecial" => say("display-change", name, ""),
            "fullscreen" => say("fullscreen", if data == "1" { "on" } else { "off" }, ""),
            "workspace" => say("workspace", data, ""),
            "monitoradded" => say("monitor-add", data, ""),
            "monitorremoved" => say("monitor-remove", data, ""),
            _ => {}
        }
    }

    fn check(&mut self) {
        self.checked = Instant::now();
        let mut say = |kind, what: String| self.waiting.push_back(Event { kind, what, title: String::new() });
        let power = supply("online").map(|v| v == "1");
        if power != self.power {
            self.power = power;
            if let Some(p) = power {
                say("power", if p { "in" } else { "out" }.into());
            }
        }
        let charge = supply("capacity").and_then(|c| c.parse::<u32>().ok());
        if let (Some(now), Some(was)) = (charge, self.charge) {
            // Every step, in case several percent went at once.
            (now..was).rev().for_each(|c| say("battery", c.to_string()));
        }
        self.charge = charge;
        let minute = clock();
        if minute != self.minute {
            self.minute.clone_from(&minute);
            say("time", minute);
        }
    }

    /// The next event; `None` after that long without one.
    pub fn next(&mut self, wait: Duration) -> Result<Option<Event>, String> {
        const LOOK: Duration = Duration::from_secs(10);
        let end = Instant::now() + wait;
        loop {
            if let Some(e) = self.waiting.pop_front() {
                return Ok(Some(e));
            }
            let now = Instant::now();
            if now >= end {
                return Ok(None);
            }
            if now.duration_since(self.checked) >= LOOK {
                self.check();
                continue;
            }
            let pause = (end - now).min(LOOK.saturating_sub(now.duration_since(self.checked))).max(Duration::from_millis(1));
            self.socket.set_read_timeout(Some(pause)).map_err(|e| e.to_string())?;
            let mut buf = [0; 4096];
            match self.socket.read(&mut buf) {
                Ok(0) => return Err("Hyprland is gone".into()),
                Ok(n) => {
                    self.rest.extend(&buf[..n]);
                    while let Some(i) = self.rest.iter().position(|b| *b == b'\n') {
                        let line: Vec<u8> = self.rest.drain(..=i).collect();
                        self.hear(String::from_utf8_lossy(&line).trim_end());
                    }
                }
                Err(e) if matches!(e.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut | ErrorKind::Interrupted) => {}
                Err(e) => return Err(format!("Hyprland tells nothing: {e}")),
            }
        }
    }
}

// ---- reactions ----

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(tag = "do", rename_all = "snake_case")]
pub enum Step {
    /// A setting, by id. `null` is back to the default.
    Set { id: String, value: Value },
    Theme { name: String },
    Run { command: String },
    Notify { words: String },
    /// Give an agent a task. `runner` starts it.
    Agent {
        task: String,
        #[serde(flatten)]
        how: runner::How,
    },
}

impl Step {
    /// What it does, for people.
    pub fn words(&self) -> String {
        match self {
            Self::Set { id, value } => format!("set {id} to {value}"),
            Self::Theme { name } => format!("put on {name}"),
            Self::Run { command } => format!("run {command}"),
            Self::Notify { words } => format!("say \u{201C}{words}\u{201D}"),
            Self::Agent { task, how } => format!("ask {}: {task}", how.engine.title()),
        }
    }

    fn is_blank(&self) -> bool {
        match self {
            Self::Set { id: w, .. } | Self::Theme { name: w } | Self::Run { command: w } | Self::Notify { words: w } | Self::Agent { task: w, .. } => w.trim().is_empty(),
        }
    }
}

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Reaction {
    pub id: String,
    pub name: String,
    pub on: String,
    /// Only when it is about this.
    pub about: String,
    pub steps: Vec<Step>,
    pub off: bool,
}

impl Reaction {
    pub fn fresh_id(all: &[Self]) -> String {
        (1..).map(|n| format!("r{n}")).find(|id| !all.iter().any(|r| r.id == *id)).expect("endless")
    }

    /// One with a single step, named after what sets it off.
    pub fn new(id: String, on: &str, about: &str, step: Step) -> Result<Self, String> {
        if step.is_blank() {
            return Err("say what it shall do".into());
        }
        let event = KINDS.iter().find(|k| k.0 == on).ok_or("choose when")?;
        let about = about.trim();
        let r = Self { id, name: format!("{} {about}", event.1).trim().to_owned(), on: on.into(), about: about.into(), steps: vec![step], off: false };
        r.check()?;
        r.still_to_come()?;
        Ok(r)
    }

    /// For a new one: a day that is over will not come again.
    pub fn still_to_come(&self) -> Result<(), String> {
        let over = self.on == "time" && When::read(&self.about)?.next(when::now()).is_none();
        if over { Err(format!("{} is over already", self.about.trim())) } else { Ok(()) }
    }

    pub fn check(&self) -> Result<(), String> {
        if !KINDS.iter().any(|k| k.0 == self.on) {
            return Err(format!("there is no event '{}'; there are: {}", self.on, KINDS.map(|k| k.0).join(", ")));
        }
        if matches!(self.on.as_str(), "time" | "battery") && self.about.trim().is_empty() {
            return Err(format!("{} needs to know when", self.on));
        }
        if self.on == "time" {
            When::read(&self.about)?;
        }
        if self.steps.is_empty() { Err("it has nothing to do".into()) } else { Ok(()) }
    }
}

/// Stops a reaction that sets itself off: no more than `MOST` in `SPAN`.
#[derive(Default)]
pub struct Brake(HashMap<String, Vec<Instant>>);

impl Brake {
    const MOST: usize = 6;
    const SPAN: Duration = Duration::from_secs(20);

    pub fn may(&mut self, id: &str, now: Instant) -> bool {
        let times = self.0.entry(id.into()).or_default();
        times.retain(|t| now.duration_since(*t) < Self::SPAN);
        times.push(now);
        times.len() <= Self::MOST
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn events() -> Events {
        let (socket, _other) = UnixStream::pair().unwrap();
        Events { socket, rest: vec![], waiting: Default::default(), apps: HashMap::new(), power: None, charge: None, minute: String::new(), checked: Instant::now() }
    }

    #[test]
    fn hears_hyprland() {
        let mut e = events();
        for l in ["openwindow>>5f,1,kitty,a, b", "activewindow>>,", "workspace>>3", "closewindow>>5f", "nonsense"] {
            e.hear(l);
        }
        let got: Vec<(&str, &str, &str)> = e.waiting.iter().map(|e| (e.kind, e.what.as_str(), e.title.as_str())).collect();
        assert_eq!(got, [("window-open", "kitty", "a, b"), ("workspace", "3", ""), ("window-close", "kitty", "")]);
    }

    #[test]
    fn matches_words() {
        let e = |kind, what: &str| Event { kind, what: what.into(), title: String::new() };
        assert!(e("window-open", "org.kde.dolphin").is("Dolphin") && e("window-open", "x").is(""));
        assert!(e("workspace", "1").is("1") && !e("workspace", "10").is("1"));
        assert!(e("time", "07:30").is("7:30") && e("battery", "20").is("20%"));
    }

    #[test]
    fn a_sentence_becomes_one() {
        let run = |c: &str| Step::Run { command: c.into() };
        assert!(Reaction::new("r1".into(), "time", "", run("say hi")).is_err(), "no time");
        assert!(Reaction::new("r1".into(), "time", "2020-01-01 9:00", run("say hi")).is_err(), "over");
        assert!(Reaction::new("r1".into(), "time", "7:30", run(" ")).is_err(), "nothing to do");
        assert!(Reaction::new("r1".into(), "", "", run("x")).is_err());
        let r = Reaction::new("r1".into(), "time", " 7:30 ", run("say hi")).unwrap();
        assert_eq!((r.name.as_str(), r.about.as_str(), r.steps[0].words().as_str()), ("It is this time 7:30", "7:30", "run say hi"));
        assert!(Event { kind: "battery", what: "20".into(), title: String::new() }.is("20 %"));
        assert!(KINDS.iter().zip(&SAID).all(|(k, s)| k.0 == s.0));
        assert_eq!([said("window-open", "kitty"), said("window-open", ""), said("fullscreen", "on"), said("power", ""), said("workspace", "3"), said("window-focus", "")], ["a window opens from kitty", "a window opens", "fullscreen starts", "the charger goes in or out", "you go to workspace 3", "the focus goes to any window"]);
    }

    #[test]
    fn a_circle_is_stopped() {
        let (mut b, t) = (Brake::default(), Instant::now());
        assert_eq!((0..9).filter(|_| b.may("a", t)).count(), 6);
        assert!(b.may("b", t) && b.may("a", t + Duration::from_secs(60)));
    }
}
