//! Agents: what they may do and what they did. And reactions: what the
//! desktop does by itself.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, page};
use den_core::agents::{ACTS, Act, Entry, MODES, Mode, One, Policy, Say, seen};
use den_core::events::{KINDS, Reaction, Step};
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, input_style, label, press, rule, toggle};
use fur_ui::{FONT, Skin};
use iced::widget::{button, column, container, row, space, text, text_input};
use iced::{Center, Fill};
use std::process::Command;

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Seen(Vec<Entry>, Option<bool>),
    /// For everyone, or one agent.
    Mode(Option<String>, Option<Mode>),
    Act(Option<String>, Act, Option<Say>),
    Open(String),
    Connect(bool),
    Connected(Result<(), String>),
    // Reactions
    On(&'static str),
    About(String),
    Kind(usize),
    Words(String),
    Add,
    Switch(usize),
    Remove(usize),
}

#[derive(Default)]
pub struct State {
    pub log: Vec<Entry>,
    /// Whether Claude Code knows us; `None` while that is unclear.
    pub connected: Option<bool>,
    pub busy: bool,
    pub open: String,
    pub on: &'static str,
    pub about: String,
    pub kind: usize,
    pub words: String,
}

fn den() -> String {
    std::env::current_exe().map_or_else(|_| "den".into(), |p| p.display().to_string())
}

pub fn look() -> (Vec<Entry>, Option<bool>) {
    let known = Command::new("claude").args(["mcp", "get", "den"]).output().ok().map(|o| o.status.success());
    (seen(60), known)
}

pub fn connect(on: bool) -> Result<(), String> {
    let den = den();
    let args: Vec<&str> = if on { vec!["mcp", "add", "--scope", "user", "den", "--", &den, "mcp"] } else { vec!["mcp", "remove", "--scope", "user", "den"] };
    let out = Command::new("claude").args(args).output().map_err(|e| format!("claude: {e}"))?;
    if out.status.success() { Ok(()) } else { Err(String::from_utf8_lossy(&out.stderr).trim().to_owned()) }
}

/// The wishes after an edit, and a name for undoing.
pub fn edit(p: &Policy, m: &Message) -> Option<(String, Policy)> {
    let mut p = p.clone();
    let name = match m {
        Message::Mode(None, mode) => {
            p.mode = (*mode)?;
            "How far to trust agents".to_owned()
        }
        Message::Mode(Some(who), mode) => {
            p.each.entry(who.clone()).or_default().mode = *mode;
            format!("How far to trust {who}")
        }
        Message::Act(who, act, say) => {
            let acts = match who {
                Some(w) => &mut p.each.entry(w.clone()).or_default().acts,
                None => &mut p.acts,
            };
            match say {
                Some(s) => acts.insert(*act, *s),
                None => acts.remove(act),
            };
            format!("Agents: {}", ACTS.iter().find(|a| a.0 == *act)?.1.to_lowercase())
        }
        _ => return None,
    };
    p.each.retain(|_, o| *o != One::default());
    Some((name, p))
}

fn send(m: Message) -> M {
    M::Helpers(m)
}

fn acts<'a>(who: Option<&str>, p: &Policy, k: Skin) -> El<'a, M> {
    let given = who.map_or(Some(&p.acts), |w| p.each.get(w).map(|o| &o.acts));
    column(ACTS.iter().map(|(act, name, help)| {
        let chosen = given.and_then(|g| g.get(act)).copied();
        // What would hold without a wish of its own.
        let mut bare = p.clone();
        match who {
            Some(w) => { bare.each.entry(w.into()).or_default().acts.remove(act); }
            None => { bare.acts.remove(act); }
        }
        let auto = match bare.say(who.unwrap_or_default(), *act) { Say::Allow => "Auto: allow", Say::Ask => "Auto: ask", Say::Deny => "Auto: never" };
        let pills = row([(None, auto), (Some(Say::Allow), "Allow"), (Some(Say::Ask), "Ask"), (Some(Say::Deny), "Never")].map(|(s, n)| {
            let tone = if s != chosen { Tone::Quiet } else if s == Some(Say::Deny) { Tone::Danger } else { Tone::Main };
            press(k, tone, "", n, Some(send(Message::Act(who.map(str::to_owned), *act, s))))
        }));
        row![column![label(*name, 14.0, k.fg), label(*help, 11.0, k.dim)].spacing(3).width(Fill), pills].align_y(Center).padding([8, 0]).into()
    }))
    .into()
}

fn card<'a>(k: Skin, inside: impl Into<El<'a, M>>) -> El<'a, M> {
    container(inside).padding([18, 22]).width(Fill).panel(k, 22.0).into()
}

pub fn agents(den: &Den) -> El<'_, M> {
    let (h, p) = (&den.helpers, den.store.policy());
    let (a, k) = den.arriving(1);
    let modes = row(MODES.iter().map(|(m, name, _)| press(k, if *m == p.mode { Tone::Main } else { Tone::Quiet }, "", name, Some(send(Message::Mode(None, Some(*m)))))));
    let means = MODES.iter().find(|m| m.0 == p.mode).map_or("", |m| m.2);
    let trust = card(k, column![caps("How far you trust them", k.second), gap(10), modes, gap(8), label(means, 12.0, k.dim), gap(12), rule(k.line), gap(6), acts(None, p, k)]);
    let state = match h.connected { Some(true) => "Claude Code can use this desktop.", Some(false) => "Claude Code does not know this desktop yet.", None => "Looking for Claude Code…" };
    let link = match h.connected {
        Some(on) if !h.busy => press(k, if on { Tone::Quiet } else { Tone::Main }, "", if on { "Disconnect" } else { "Connect Claude Code" }, Some(send(Message::Connect(!on)))),
        _ => press(k, Tone::Quiet, "", "…", None),
    };
    let link = card(k, column![row![label(state, 14.0, k.fg), space().width(Fill), link].align_y(Center), gap(6), text("Other agents: let them start “den mcp”. Every one can also use the den command.").size(11).font(FONT).color(k.dim)]);
    let honest = text("This steers agents that come through Den, and writes down what they do. It is not a cage: an agent that may run commands on this computer can go around it.").size(11).font(FONT).color(k.dim);
    let mut out = column![heading(den, "Agents", "Helping paws"), gap(16), arrive(k, a, link), gap(14), arrive(k, a, trust), gap(12), honest, gap(20)];
    let mut names: Vec<&str> = h.log.iter().map(|e| e.agent.as_str()).chain(p.each.keys().map(String::as_str)).collect();
    names.sort_unstable();
    names.dedup();
    for (i, name) in names.into_iter().enumerate() {
        let (a, k) = den.arriving(2 + i);
        let (open, own) = (h.open == name, p.each.get(name));
        let mode = own.and_then(|o| o.mode);
        let brief = if own.is_none() { "as all" } else { "its own rules" };
        let head = button(row![label(name, 15.0, if open { k.accent } else { k.fg }), space().width(Fill), label(brief, 11.0, k.dim)].align_y(Center)).width(Fill).padding(0).on_press(send(Message::Open(name.into()))).style(|_, _| button::Style::default());
        let mut inside = column![head];
        if open {
            let all = std::iter::once((None, "As all")).chain(MODES.iter().map(|m| (Some(m.0), m.1)));
            let pills = row(all.map(|(m, n)| press(k, if m == mode { Tone::Main } else { Tone::Quiet }, "", n, Some(send(Message::Mode(Some(name.into()), m))))));
            inside = inside.push(gap(14)).push(pills).push(gap(8)).push(acts(Some(name), p, k));
        }
        out = out.push(arrive(k, a, card(k, inside))).push(gap(10));
    }
    if !h.log.is_empty() {
        let (a, k) = den.arriving(6);
        let lines = h.log.iter().rev().take(25).map(|e| {
            let bad = e.end != "done";
            row![container(label(e.agent.as_str(), 11.0, k.dim)).width(120).clip(true), container(label(e.what.as_str(), 12.0, k.fg)).width(Fill).height(18).clip(true), label(if e.end.starts_with("failed") { "failed" } else { &e.end }, 11.0, if bad { k.danger } else { k.dim })].spacing(12).padding([4, 0]).into()
        });
        out = out.push(gap(10)).push(arrive(k, a, card(k, column![caps("What they did", k.second), gap(8), column(lines)])));
    }
    page(den, out)
}

// ---- reactions ----

pub const DOES: [(&str, &str); 4] = [("Run a command", "notify-send hello"), ("Put on a theme", "ember"), ("Tell me", "Time to stretch"), ("Give Claude a task", "Tidy my Downloads folder")];

/// What the form says, as a reaction.
pub fn build(s: &State, id: String) -> Result<Reaction, String> {
    let w = s.words.trim().to_owned();
    if w.is_empty() {
        return Err("say what it shall do".into());
    }
    let step = match s.kind {
        0 => Step::Run { command: w },
        1 => Step::Theme { name: w },
        2 => Step::Notify { words: w },
        _ => Step::Agent { task: w, how: Default::default() },
    };
    let event = KINDS.iter().find(|k| k.0 == s.on).ok_or("choose when")?;
    let r = Reaction { id, name: format!("{} {}", event.1, s.about.trim()).trim().to_owned(), on: s.on.into(), about: s.about.trim().into(), steps: vec![step], off: false };
    r.check().map(|()| r)
}

fn words(s: &Step) -> String {
    match s {
        Step::Set { id, value } => format!("set {id} to {value}"),
        Step::Theme { name } => format!("put on {name}"),
        Step::Run { command } => format!("run {command}"),
        Step::Notify { words } => format!("say “{words}”"),
        Step::Agent { task, how } => format!("ask {}: {task}", how.engine.title()),
    }
}

pub fn reactions(den: &Den) -> El<'_, M> {
    let s = &den.helpers;
    let (a, k) = den.arriving(1);
    let input = |hint: &str, value: &str, wide: f32, on: fn(String) -> Message| text_input(hint, value).on_input(move |t| send(on(t))).on_submit(send(Message::Add)).size(13).font(FONT).padding([8, 12]).width(wide).style(input_style(k));
    let when = row(KINDS.iter().map(|(id, name, _)| press(k, if *id == s.on { Tone::Main } else { Tone::Quiet }, "", name, Some(send(Message::On(id)))))).wrap().vertical_spacing(2);
    let hint = KINDS.iter().find(|x| x.0 == s.on).map_or("", |x| x.2);
    let what = row(DOES.iter().enumerate().map(|(i, (name, _))| press(k, if i == s.kind { Tone::Main } else { Tone::Quiet }, "", name, Some(send(Message::Kind(i)))))).wrap().vertical_spacing(2);
    let ready = !s.on.is_empty() && !s.words.trim().is_empty();
    let mut form = column![caps("When", k.second), gap(8), when];
    if !s.on.is_empty() {
        form = form.push(gap(8)).push(input(hint, &s.about, 300.0, Message::About));
    }
    form = form.push(gap(18)).push(caps("Then", k.second)).push(gap(8)).push(what).push(gap(8));
    form = form.push(row![input(DOES[s.kind].1, &s.words, 460.0, Message::Words), press(k, Tone::Main, icon::PLUS, "Add", ready.then_some(send(Message::Add)))].spacing(10).align_y(Center));
    let mut out = column![heading(den, "Reactions", "If this, then that"), gap(20), arrive(k, a, card(k, form)), gap(16)];
    let all = den.store.reactions();
    for (i, r) in all.iter().enumerate().rev() {
        let (a, k) = den.arriving(2 + all.len() - i);
        let does: Vec<String> = r.steps.iter().map(words).collect();
        let line = row![column![label(r.name.as_str(), 14.0, if r.off { k.dim } else { k.fg }), text(does.join(", then ")).size(11).font(FONT).color(k.dim)].spacing(4).width(Fill), toggle(k, !r.off, Some(send(Message::Switch(i)))), press(k, Tone::Danger, icon::TRASH, "", Some(send(Message::Remove(i))))].spacing(12).align_y(Center);
        out = out.push(arrive(k, a, card(k, line))).push(gap(10));
    }
    page(den, out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wishes() {
        let p = Policy::default();
        let (_, p) = edit(&p, &Message::Act(Some("claude-code".into()), Act::Delete, Some(Say::Deny))).unwrap();
        assert_eq!(p.say("claude-code", Act::Delete), Say::Deny);
        let (_, p) = edit(&p, &Message::Act(Some("claude-code".into()), Act::Delete, None)).unwrap();
        assert!(p.each.is_empty(), "nothing special is left out");
    }

    #[test]
    fn forms() {
        let mut s = State { on: "time", words: " say hi ".into(), ..Default::default() };
        assert!(build(&s, "r1".into()).is_err(), "no time");
        s.about = "7:30".into();
        let r = build(&s, "r1".into()).unwrap();
        assert_eq!((r.name.as_str(), &r.steps[0]), ("It is this time 7:30", &Step::Run { command: "say hi".into() }));
    }
}
