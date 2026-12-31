//! What agents may do, and what they did.
//!
//! This guides agents that come through Den. It is not a sandbox: a program
//! that can run commands as the user can go around it, and Den says so.

use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::io::{BufRead, Write};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Act {
    Look,
    See,
    Change,
    Windows,
    Close,
    Run,
    Build,
    Delete,
}

pub const ACTS: [(Act, &str, &str); 8] = [
    (Act::Look, "Look", "Windows, settings, widgets and events, as text"),
    (Act::See, "See private things", "Pictures, notifications, the clipboard, file names and connections"),
    (Act::Change, "Change settings", "Anything Den can set; all of it can be undone"),
    (Act::Windows, "Move windows", "Focus, move, resize, switch workspaces"),
    (Act::Close, "Close windows", "Something unsaved could be lost"),
    (Act::Run, "Run and type", "Start programs, press keys, commands in shortcuts"),
    (Act::Build, "Build", "Write widgets and themes, switch plugins"),
    (Act::Delete, "Delete", "Widgets, themes, shortcuts, rules"),
];

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Mode {
    Trust,
    #[default]
    Safe,
    Ask,
}

impl Act {
    pub fn title(self) -> &'static str {
        ACTS.iter().find(|a| a.0 == self).map_or("", |a| a.1)
    }
}

pub const MODES: [(Mode, &str, &str); 3] = [
    (Mode::Trust, "Full trust", "Agents just do it"),
    (Mode::Safe, "Safe things freely", "Looking, settings and windows; it asks for the rest"),
    (Mode::Ask, "Ask each time", "Only looking is free"),
];

#[derive(Clone, Copy, PartialEq, Eq, Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Say {
    Allow,
    Ask,
    Deny,
}

impl Mode {
    pub fn say(self, act: Act) -> Say {
        match (self, act) {
            (Self::Trust, _) | (_, Act::Look) | (Self::Safe, Act::Change | Act::Windows) => Say::Allow,
            _ => Say::Ask,
        }
    }
}

/// Wishes for one agent.
#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct One {
    /// Without one, what holds for all.
    pub mode: Option<Mode>,
    pub acts: BTreeMap<Act, Say>,
}

#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Policy {
    pub mode: Mode,
    pub acts: BTreeMap<Act, Say>,
    pub each: BTreeMap<String, One>,
}

impl Policy {
    /// The most particular wish counts, but "never" for all holds for an
    /// agent with a mode of its own, too.
    pub fn say(&self, agent: &str, act: Act) -> Say {
        self.say_in(agent, act, None)
    }

    /// The same for a run that was started with a trust of its own. It stands
    /// in for the modes, but "never" is still never.
    pub fn say_in(&self, agent: &str, act: Act, run: Option<Mode>) -> Say {
        let one = self.each.get(agent);
        let all = self.acts.get(&act).copied();
        if let Some(s) = one.and_then(|o| o.acts.get(&act)) {
            return *s;
        }
        if all == Some(Say::Deny) {
            return Say::Deny;
        }
        run.or(one.and_then(|o| o.mode)).map(|m| m.say(act)).or(all).unwrap_or_else(|| self.mode.say(act))
    }

    /// How far to trust all, or one, who without a mode is as all. A name for undoing.
    pub fn set_mode(&mut self, who: Option<&str>, mode: Option<Mode>) -> String {
        let name = match who {
            Some(w) => {
                self.each.entry(w.into()).or_default().mode = mode;
                format!("How far to trust {w}")
            }
            None => {
                self.mode = mode.unwrap_or_default();
                "How far to trust agents".into()
            }
        };
        self.tidy();
        name
    }

    /// An answer for one act; without one it goes by the trust again.
    pub fn set_act(&mut self, who: Option<&str>, act: Act, say: Option<Say>) -> String {
        let acts = match who {
            Some(w) => &mut self.each.entry(w.into()).or_default().acts,
            None => &mut self.acts,
        };
        match say {
            Some(s) => acts.insert(act, s),
            None => acts.remove(&act),
        };
        self.tidy();
        format!("Agents: {}", act.title().to_lowercase())
    }

    fn tidy(&mut self) {
        self.each.retain(|_, o| *o != One::default());
    }

    /// What was chosen for an act, and what would hold without it.
    pub fn chosen(&self, who: Option<&str>, act: Act) -> (Option<Say>, Say) {
        let given = who.map_or(Some(&self.acts), |w| self.each.get(w).map(|o| &o.acts)).and_then(|a| a.get(&act)).copied();
        let mut bare = self.clone();
        bare.set_act(who, act, None);
        (given, bare.say(who.unwrap_or_default(), act))
    }

    /// What nobody would be asked about any more: for all, named by nothing,
    /// and for those with rules of their own.
    pub fn freed(&self, next: &Self) -> Vec<(String, Vec<Act>)> {
        let new = |who: &str| ACTS.iter().map(|a| a.0).filter(|a| next.say(who, *a) == Say::Allow && self.say(who, *a) != Say::Allow).collect::<Vec<_>>();
        let all = new("");
        let each: std::collections::BTreeSet<&String> = self.each.keys().chain(next.each.keys()).collect();
        let own: Vec<_> = each.into_iter().map(|w| (w.clone(), new(w).into_iter().filter(|a| !all.contains(a)).collect())).collect();
        std::iter::once((String::new(), all)).chain(own).filter(|(_, a)| !a.is_empty()).collect()
    }
}

// ---- asking ----

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Answer {
    Yes,
    /// And do not ask this agent for this again.
    Always,
    No,
    /// Nobody was there.
    Nobody,
}

fn escape(s: &str) -> String {
    s.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;")
}

/// Show a message; with buttons, wait for one. `None` when nobody chose.
pub fn notify(title: &str, words: &str, buttons: &[(&str, &str)], urgent: bool, wait: Duration) -> Result<Option<String>, String> {
    notify_or(title, words, buttons, urgent, wait, &mut || None)
}

/// The same, but the answer can also come from `other`.
fn notify_or(title: &str, words: &str, buttons: &[(&str, &str)], urgent: bool, wait: Duration, other: &mut dyn FnMut() -> Option<String>) -> Result<Option<String>, String> {
    let mut c = Command::new("notify-send");
    c.args(["-a", "Den", "-i", "den", "-u", if urgent { "critical" } else { "normal" }]);
    if !buttons.is_empty() {
        c.arg("--wait").args(["-t", &wait.as_millis().to_string()]);
        c.args(buttons.iter().map(|(id, name)| format!("--action={id}={name}")));
    }
    // What is cut off is said, so that nothing hides at the end.
    let long = words.chars().count().saturating_sub(700);
    let mut short: String = words.chars().take(700).collect();
    if long > 0 {
        short += &format!("… and {long} more characters");
    }
    c.args(["--", title, &escape(&short)]).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null());
    let mut child = c.spawn().map_err(|e| format!("cannot show a message: {e}"))?;
    let end = Instant::now() + wait.max(Duration::from_secs(5));
    while child.try_wait().map_err(|e| e.to_string())?.is_none() {
        if let Some(said) = other() {
            // Interrupted, it takes its message away.
            // SAFETY: a signal to a child that has not been waited for yet.
            unsafe { libc::kill(child.id().cast_signed(), libc::SIGINT) };
            let end = Instant::now() + Duration::from_millis(500);
            while Instant::now() < end && child.try_wait().is_ok_and(|s| s.is_none()) {
                std::thread::sleep(Duration::from_millis(10));
            }
            let _ = child.kill();
            let _ = child.wait();
            return Ok(Some(said));
        }
        if Instant::now() > end {
            let _ = child.kill();
            let _ = child.wait();
            return Ok(None);
        }
        std::thread::sleep(Duration::from_millis(60));
    }
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    let chosen = String::from_utf8_lossy(&out.stdout).trim().to_owned();
    Ok(buttons.iter().any(|(id, _)| *id == chosen).then_some(chosen))
}

pub fn ask(agent: &str, act: Act, what: &str) -> Answer {
    let title = format!("{agent} asks: {}", act.title().to_lowercase());
    let card = crate::board::question(agent, act, what);
    match notify_or(&title, what, &[("yes", "Allow"), ("always", "Always"), ("no", "No")], true, Duration::from_secs(90), &mut || card.word()) {
        Ok(Some(a)) if a == "yes" => Answer::Yes,
        Ok(Some(a)) if a == "always" => Answer::Always,
        Ok(Some(_)) => Answer::No,
        _ => Answer::Nobody,
    }
}

// ---- the log ----

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Entry {
    pub at: u64,
    pub agent: String,
    pub act: Act,
    pub what: String,
    /// `done`, `refused` or `failed: why`.
    pub end: String,
}

pub fn log_file() -> PathBuf {
    crate::state_dir().join("agents.jsonl")
}

pub fn note(agent: &str, act: Act, what: &str, end: &str) {
    let at = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
    let clip = |s: &str| s.chars().take(300).collect::<String>();
    let e = Entry { at, agent: agent.into(), act, what: clip(what), end: clip(end) };
    let file = log_file();
    let _ = file.parent().map(std::fs::create_dir_all);
    // Half of it goes when it gets long.
    if file.metadata().is_ok_and(|m| m.len() > 1 << 20) {
        let keep = seen(usize::MAX);
        let text: String = keep[keep.len() / 2..].iter().map(|e| serde_json::to_string(e).expect("plain data") + "\n").collect();
        let _ = crate::desktop::write(&file, text.as_bytes());
    }
    let line = serde_json::to_string(&e).expect("plain data") + "\n";
    let _ = std::fs::OpenOptions::new().create(true).append(true).open(file).and_then(|mut f| f.write_all(line.as_bytes()));
}

/// The last ones, oldest first.
pub fn seen(most: usize) -> Vec<Entry> {
    let Ok(f) = std::fs::File::open(log_file()) else { return vec![] };
    let all: Vec<Entry> = std::io::BufReader::new(f).lines().map_while(Result::ok).filter_map(|l| serde_json::from_str(&l).ok()).collect();
    all[all.len().saturating_sub(most)..].to_vec()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn who_may_do_what() {
        let mut p = Policy::default();
        assert_eq!((p.say("a", Act::Look), p.say("a", Act::Change), p.say("a", Act::Delete)), (Say::Allow, Say::Allow, Say::Ask));
        p.acts.insert(Act::Delete, Say::Deny);
        p.each.insert("a".into(), One { mode: Some(Mode::Trust), ..Default::default() });
        assert_eq!((p.say("a", Act::Run), p.say("b", Act::Run)), (Say::Allow, Say::Ask));
        assert_eq!(p.say("a", Act::Delete), Say::Deny, "never means never");
        p.each.get_mut("a").unwrap().acts.insert(Act::Delete, Say::Ask);
        assert_eq!(p.say("a", Act::Delete), Say::Ask, "unless said for this one");
        p.mode = Mode::Ask;
        assert_eq!((p.say("b", Act::Look), p.say("b", Act::Windows)), (Say::Allow, Say::Ask));
    }

    #[test]
    fn a_run_has_its_own_trust() {
        let mut p = Policy::default();
        assert_eq!(p.say_in("t", Act::Run, Some(Mode::Trust)), Say::Allow);
        assert_eq!(p.say_in("t", Act::Change, Some(Mode::Ask)), Say::Ask);
        // What all may do does not loosen a careful run.
        p.acts.insert(Act::Run, Say::Allow);
        assert_eq!(p.say_in("t", Act::Run, Some(Mode::Safe)), Say::Ask);
        p.acts.insert(Act::Delete, Say::Deny);
        assert_eq!(p.say_in("t", Act::Delete, Some(Mode::Trust)), Say::Deny);
    }

    #[test]
    fn wishes() {
        let mut p = Policy::default();
        p.set_act(Some("a"), Act::Delete, Some(Say::Deny));
        assert_eq!((p.say("a", Act::Delete), p.chosen(Some("a"), Act::Delete)), (Say::Deny, (Some(Say::Deny), Say::Ask)));
        assert_eq!(p.set_act(Some("a"), Act::Delete, None), "Agents: delete");
        assert!(p.each.is_empty(), "nothing special is left out");
        p.set_mode(Some("a"), Some(Mode::Ask));
        assert_eq!(p.chosen(Some("a"), Act::Change), (None, Say::Ask));
        p.set_mode(Some("a"), None);
        assert_eq!(p, Policy::default());
    }

    #[test]
    fn says_what_becomes_free() {
        let p = Policy { mode: Mode::Ask, ..Default::default() };
        let mut next = p.clone();
        next.set_mode(None, Some(Mode::Safe));
        assert_eq!((p.freed(&next), next.freed(&p)), (vec![(String::new(), vec![Act::Change, Act::Windows])], vec![]));
        // "Never" for all held back one that is trusted.
        let mut p = Policy::default();
        p.set_mode(Some("a"), Some(Mode::Trust));
        p.set_act(None, Act::Delete, Some(Say::Deny));
        let mut next = p.clone();
        next.set_act(None, Act::Delete, None);
        assert_eq!(p.freed(&next), vec![("a".to_owned(), vec![Act::Delete])]);
        // One that has a say of its own already is not named again.
        let mut next = p.clone();
        next.set_mode(None, Some(Mode::Trust));
        assert_eq!(p.freed(&next).len(), 1);
    }

    #[test]
    fn reads_what_it_writes() {
        let mut p = Policy::default();
        p.acts.insert(Act::Close, Say::Deny);
        p.each.insert("claude-code".into(), One { mode: Some(Mode::Trust), acts: [(Act::See, Say::Ask)].into() });
        let text = serde_json::to_string(&p).unwrap();
        assert_eq!(serde_json::from_str::<Policy>(&text).unwrap(), p, "{text}");
    }
}
