//! How it looks.

use fur_ui::holo::Panel;
use crate::app::{App, Change, Dialog, Input, Message};
use crate::session::{Row, State};
use fur_ui::gauge::Ring;
use fur_ui::motion::{ease_out, progress};
use fur_ui::widgets::{El, Tone, arrive, caps, field, gap, icon, input_style, label, modal, press, rule, scroll, spaced, thin, trace};
use fur_ui::{FONT, Skin, fade};
use iced::widget::{button, column, container, mouse_area, row, space, stack, text, text_input};
use iced::{Border, Center, Fill, Padding, Right};
use std::time::Duration;

const LOCK: &str = "\u{F033E}";
const GEAR: &str = "\u{F0493}";
const BACK: &str = "\u{F004D}";
const MORE: &str = "\u{F01D9}";
const SEARCH: &str = "\u{F0349}";
const LINK: &str = "\u{F0337}";
const DICE: &str = "\u{F076E}";
const MINUS: &str = "\u{F0374}";

type E<'a> = El<'a, Message>;

fn quiet<'a>(k: Skin, symbol: &'static str, m: Message) -> E<'a> {
    press(k, Tone::Quiet, symbol, "", Some(m))
}

fn wrap<'a>(words: impl text::IntoFragment<'a>, size: f32, color: iced::Color) -> E<'a> {
    text(words).size(size).color(color).font(FONT).line_height(1.5).width(Fill).into()
}

/// A field that sends its text and hands on to the next one.
fn ask<'a>(a: &App, k: Skin, name: &str, hint: &str, to: Input, secret: bool, next: Option<Input>) -> E<'a> {
    let value = match to {
        Input::First => a.first.as_str(),
        Input::Second => a.second.as_str(),
        Input::Third => a.third.as_str(),
        Input::Search => a.search.as_str(),
    };
    let form = a.form;
    let enter = next.map_or(Message::Submit(form), |n| Message::Next(form, n));
    field(k, name, hint, value, to.id(), secret, move |t| Message::Type(form, to, t), Some(enter))
}

pub fn view(a: &App) -> E<'_> {
    let k = a.skin();
    let open = a.state == State::Open;
    let mut head = row![].spacing(2).align_y(Center);
    let words = if a.settings { "Settings" } else { "Lupus Guard" };
    let title = container(label(spaced(words), 11.0, k.second)).width(Fill).height(40).align_y(Center).padding(Padding { left: if matches!(a.state, State::Locked | State::Moved) { 8.0 } else { 58.0 }, ..Padding::ZERO });
    head = head.push(mouse_area(title).on_press(Message::Drag));
    if open {
        head = head.push(if a.settings { quiet(k, BACK, Message::Settings(false)) } else { quiet(k, GEAR, Message::Settings(true)) }).push(quiet(k, LOCK, Message::Lock));
    }
    head = head.push(quiet(k, icon::CLOSE, Message::Close));

    let page = match &a.state {
        State::Setup => setup(a),
        State::Locked | State::Moved => gate(a),
        State::Open if a.settings => settings(a),
        State::Open => codes(a),
        State::Broken(why) => container(wrap(why.clone(), 13.0, k.danger)).padding(32).into(),
    };
    let mut layers = stack![a.scene().view(), column![container(head).padding([15, 14]), trace(k.accent, 0.45), page]];
    if let Some(t) = &a.toast {
        let s = a.toast_a.value.clamp(0.0, 1.0);
        let f = k.faded(s);
        let card = mouse_area(container(wrap(t.words.clone(), 12.0, if t.bad { f.danger } else { f.fg })).padding([12, 18]).panel(f, 18.0)).on_press(Message::Hide);
        layers = layers.push(container(card).align_bottom(Fill).padding(Padding { left: 18.0, right: 18.0, bottom: 18.0 - (1.0 - s) * 22.0, top: 0.0 }));
    }
    match &a.dialog {
        Some((d, since)) => {
            let s = ease_out(progress(*since, a.now, Duration::from_millis(320)));
            modal(k, s, layers.into(), dialog(a, d, k.faded(s)), Message::Dismiss)
        }
        None => layers.into(),
    }
}

fn gate(a: &App) -> E<'_> {
    let (s, k) = a.arriving(2);
    let ready = !a.busy && !a.first.is_empty();
    let go = press(k, Tone::Main, "", if a.busy { "Opening" } else { "Pounce ›" }, ready.then_some(Message::Submit(a.form)));
    let mut form = column![].spacing(20);
    if a.recovering() {
        let moved = if a.state == State::Moved { "This vault was set up on another device. " } else { "" };
        form = form
            .push(wrap(format!("{moved}Enter your master key, then choose the personal password to use on this device from now on."), 12.0, k.dim))
            .push(ask(a, k, "Master key", "", Input::First, true, Some(Input::Second)))
            .push(ask(a, k, "New personal password", "", Input::Second, true, Some(Input::Third)))
            .push(ask(a, k, "Once more", "", Input::Third, true, None));
    } else {
        form = form.push(ask(a, k, "Personal password", "whisper the password…", Input::First, true, None));
    }
    let forgot = (a.state == State::Locked).then(|| press(k, Tone::Quiet, "", if a.forgot { "I remember" } else { "Forgot it?" }, Some(Message::Forgot)));
    form = form.push(row![forgot, space().width(Fill), go].align_y(Center));
    // The scene's fox and ring fill the space above.
    container(container(form).max_width(330).padding(Padding { top: (1.0 - s) * 26.0, ..Padding::ZERO })).align_bottom(Fill).center_x(Fill).padding(Padding { bottom: if a.recovering() { 48.0 } else { 88.0 }, left: 30.0, right: 30.0, top: 0.0 }).into()
}

fn setup(a: &App) -> E<'_> {
    let step = a.second_step();
    let (s0, k0) = a.arriving(0);
    let (s1, k1) = a.arriving(2);
    let (title, words) = if step {
        ("Your personal password", "You type this one every day. It only works on this device.")
    } else {
        ("Your master key", "It recovers your codes on a new device, or if you forget your personal password. Write it down and keep it somewhere safe. Nobody can recover it for you.")
    };
    let head = column![caps(if step { "Step 2 of 2" } else { "Step 1 of 2" }, k0.accent), gap(12), thin(title, 26.0, k0.fg), gap(12), wrap(words, 12.0, k0.dim)];
    let mut form = column![].spacing(20);
    if step {
        form = form.push(ask(a, k1, "Personal password", "", Input::First, true, Some(Input::Second))).push(ask(a, k1, "Once more", "", Input::Second, true, None));
    } else if a.generated.is_empty() {
        form = form
            .push(press(k1, Tone::Quiet, DICE, "Generate one for me", Some(Message::Generate)))
            .push(ask(a, k1, "Or type your own", "", Input::First, true, Some(Input::Second)))
            .push(ask(a, k1, "Once more", "", Input::Second, true, None));
    } else {
        form = form
            .push(container(label(a.generated.as_str(), 15.0, k1.accent)).center_x(Fill).padding(16).panel(k1, 16.0))
            .push(ask(a, k1, "Type it to confirm", "", Input::First, false, None))
            .push(press(k1, Tone::Quiet, DICE, "Another one", Some(Message::Generate)));
    }
    let next = if a.busy { "Creating" } else if step { "Create ›" } else { "Next ›" };
    form = form.push(container(press(k1, Tone::Main, "", next, (!a.busy).then_some(Message::Submit(a.form)))).align_x(Right).width(Fill));
    container(column![arrive(k0, s0, head), gap(30), arrive(k1, s1, form)].max_width(350)).center(Fill).padding(30).into()
}

fn digits(code: &str) -> String {
    let (a, b) = code.split_at(code.len() / 2);
    format!("{a} {b}")
}

fn entry<'a>(a: &'a App, i: usize, r: &'a Row, s: f32, k: Skin) -> E<'a> {
    let left = r.period as f64 - a.clock() % r.period as f64;
    let late = left <= 5.0;
    let copied = a.flash.filter(|(n, t)| *n == i && a.now.saturating_duration_since(*t) < Duration::from_millis(1500)).is_some();
    let ring = Ring { value: (left / r.period as f64) as f32, size: 46.0, width: 2.6, segments: 15, skin: k, danger: late };
    let inside: E = if copied { text(icon::CHECK).size(17).font(fur_ui::MONO).color(k.good).into() } else { label(format!("{}", left.ceil() as u32), 11.0, if late { k.danger } else { k.dim }) };
    let name = if r.issuer.is_empty() || r.name.contains(&r.issuer) { r.name.clone() } else { format!("{} · {}", r.issuer, r.name) };
    let tone = if copied { k.good } else if late { k.danger } else { k.fg };
    let main = button(row![stack![ring.view(), container(inside).center(46)], column![label(name, 12.0, k.dim), thin(digits(&r.code), 27.0, tone)].spacing(1)].spacing(16).align_y(Center))
        .width(Fill)
        .padding([9, 12])
        .on_press(Message::Copy(i))
        .style(move |_, status| button::Style {
            background: Some(fade(k.accent, if status == button::Status::Active { 0.0 } else { 0.07 }).into()),
            border: Border { radius: fur_ui::round(16.0).into(), ..Default::default() },
            ..Default::default()
        });
    let line = row![main, quiet(k, MORE, Message::Menu(Some(i)))].align_y(Center);
    let mut all = column![line];
    if a.menu == Some(i) {
        let last = a.rows.len() - 1;
        let tool = |symbol, m: Option<Message>, tone| press(k, tone, symbol, "", m);
        let tools = row![
            tool(icon::PENCIL, Some(Message::Ask(Dialog::Rename(i))), Tone::Quiet),
            tool(icon::UP, (i > 0).then(|| Message::Move(i, i - 1)), Tone::Quiet),
            tool(icon::DOWN, (i < last).then(|| Message::Move(i, i + 1)), Tone::Quiet),
            tool(LINK, Some(Message::Reveal(i)), Tone::Quiet),
            tool(icon::TRASH, Some(Message::Ask(Dialog::Remove(i))), Tone::Danger),
        ]
        .spacing(8);
        all = all.push(container(tools).align_x(Right).width(Fill).padding([2, 6]));
    }
    arrive(k, s, column![all, gap(3), rule(fade(k.line, 0.28)), gap(3)])
}

fn codes(a: &App) -> E<'_> {
    let (_, k) = a.arriving(0);
    let form = a.form;
    let search = text_input("which one…", &a.search).id(Input::Search.id()).on_input(move |t| Message::Type(form, Input::Search, t)).on_submit(Message::Submit(form)).size(15).font(FONT).padding([10, 10]).style(input_style(k));
    let bar = row![text(SEARCH).size(17).color(k.dim).font(fur_ui::MONO), search, press(k, Tone::Main, icon::PLUS, "Add", Some(Message::Ask(Dialog::Add)))].spacing(8).align_y(Center);
    let found = a.found();
    let list: E = if a.rows.is_empty() {
        container(wrap("The den is empty. Add an account, or import in Settings.", 13.0, k.dim)).padding(40).into()
    } else if found.is_empty() {
        container(label("Nothing by that name.", 13.0, k.dim)).center_x(Fill).padding(40).into()
    } else {
        column(found.into_iter().enumerate().map(|(n, (i, r))| {
            let (s, k) = a.arriving(1 + n);
            entry(a, i, r, s, k)
        }))
        .into()
    };
    column![container(bar).padding(Padding { top: 14.0, left: 22.0, right: 18.0, bottom: 8.0 }), scroll(a.skin(), container(list).padding(Padding { left: 12.0, right: 14.0, bottom: 70.0, top: 0.0 }))].into()
}

fn settings(a: &App) -> E<'_> {
    let Some((o, wipe)) = &a.options else { return space().into() };
    let change = |c| Some(Message::Change(c)).filter(|_| !a.busy);
    let switch = |k: Skin, name: &'static str, note: &'static str, on: bool, c: Change| -> E {
        let knob = container(space()).width(14).height(14).style(move |_| container::Style { background: Some(if on { k.accent } else { k.dim }.into()), border: Border { radius: fur_ui::round(9.0).into(), ..Default::default() }, ..Default::default() });
        let track = container(knob).width(38).height(21).align_y(Center).align_x(if on { Right } else { iced::Left }).padding([0, 3]).style(move |_| container::Style {
            background: Some(fade(k.accent, if on { 0.2 } else { 0.0 }).into()),
            border: Border { color: if on { k.accent } else { k.line }, width: 1.0, radius: fur_ui::round(11.0).into() },
            ..Default::default()
        });
        let words = column![label(name, 13.0, k.fg)].push((!note.is_empty()).then(|| wrap(note, 11.0, k.dim))).width(Fill);
        button(row![words, track].spacing(16).align_y(Center)).padding([8, 0]).on_press_maybe(change(c)).style(|_, _| button::Style::default()).into()
    };
    let stepper = |k: Skin, name: &'static str, value: String, down: Change, up: Change| -> E {
        row![label(name, 13.0, k.dim), space().width(Fill), press(k, Tone::Quiet, MINUS, "", change(down)), container(label(value, 13.0, k.fg)).center_x(76), press(k, Tone::Quiet, icon::PLUS, "", change(up))].align_y(Center).into()
    };
    let part = |i: usize, name: &'static str, inside: &dyn Fn(Skin) -> Vec<E<'static>>| -> E {
        let (s, k) = a.arriving(i);
        arrive(k, s, column![caps(name, k.second), gap(6), column(inside(k)), gap(26)])
    };
    let go = |k: Skin, name: &str, m: Message| press(k, Tone::Quiet, "", name, Some(m).filter(|_| !a.busy));

    let mut safety: Vec<E> = vec![];
    let (s, k) = a.arriving(0);
    safety.push(switch(k, "Lock when idle", "", o.auto_lock, Change::AutoLock));
    if o.auto_lock {
        safety.push(stepper(k, "After", format!("{} min", o.lock_minutes), Change::Minutes(-1), Change::Minutes(1)));
    }
    let clear = if o.clipboard_seconds == 0 { "never".into() } else { format!("{} s", o.clipboard_seconds) };
    safety.push(stepper(k, "Clear copied codes after", clear, Change::Clipboard(-5), Change::Clipboard(5)));
    safety.push(switch(k, "Wipe after wrong passwords", "Deletes the vault for good, even if it was you typing. Keep a backup elsewhere.", *wipe > 0, Change::Wipe));
    if *wipe > 0 {
        safety.push(stepper(k, "Tries", wipe.to_string(), Change::Tries(-1), Change::Tries(1)));
    }
    let page = column![
        arrive(k, s, column![caps("Safety", k.second), gap(6), column(safety), gap(26)]),
        part(2, "Keys", &|k| vec![go(k, "Change personal password", Message::Ask(Dialog::Personal)), go(k, "Change master key", Message::Ask(Dialog::Master))]),
        part(4, "Backup", &|k| vec![row![go(k, "Back up", Message::Backup), go(k, "Restore", Message::Ask(Dialog::Restore))].into()]),
        part(6, "Move accounts", &|k| {
            vec![
                go(k, "Import text", Message::ImportText),
                go(k, "Import old LupusGuard", Message::Ask(Dialog::Old(true))),
                press(k, Tone::Danger, "", "Export as text", Some(Message::Ask(Dialog::Export)).filter(|_| !a.busy)),
            ]
        }),
        wrap(a.path.as_str(), 10.0, a.skin().dim),
    ];
    scroll(a.skin(), container(page).padding(Padding { top: 24.0, left: 28.0, right: 28.0, bottom: 80.0 }))
}

fn dialog<'a>(a: &'a App, d: &Dialog, k: Skin) -> E<'a> {
    let (one, two) = (Input::First, Input::Second);
    let mut danger = false;
    let mut done = "Change";
    let (title, body): (&str, Vec<E>) = match d {
        Dialog::Add => {
            done = "Add";
            ("Add an account", vec![ask(a, k, "Name", "", one, false, Some(two)), ask(a, k, "Secret key or otpauth:// link", "", two, false, None)])
        }
        Dialog::Rename(_) => {
            done = "Rename";
            ("Rename", vec![ask(a, k, "Name", "", one, false, None)])
        }
        Dialog::Remove(i) => {
            (danger, done) = (true, "Delete");
            let name = a.rows.get(*i).map_or("", |r| &r.name);
            ("Delete this account?", vec![wrap(format!("You can't sign in to {name} with codes from here any more. Turn off 2FA on that site first."), 13.0, k.fg)])
        }
        Dialog::Link(uri) => {
            done = "Done";
            let copyable = text_input("", uri).on_input(|_| Message::Hide).size(12).font(FONT).padding(10).style(input_style(k));
            ("Setup link", vec![wrap("Anyone with this link can make your codes. Don't share it.", 12.0, k.danger), copyable.into()])
        }
        Dialog::Personal => ("Personal password", vec![ask(a, k, "New password", "", one, true, Some(two)), ask(a, k, "Once more", "", two, true, None)]),
        Dialog::Master => (
            "Master key",
            vec![ask(a, k, "Current master key", "", one, true, Some(two)), ask(a, k, "New master key", "", two, false, None), press(k, Tone::Quiet, DICE, "Generate one", Some(Message::Generate))],
        ),
        Dialog::Export => {
            (danger, done) = (true, "Choose file ›");
            ("Export without encryption", vec![wrap("The file will hold every secret in the open. For a backup, use Back up instead.", 12.0, k.danger), ask(a, k, "Master key", "", one, true, None)])
        }
        Dialog::Old(folder) => {
            done = if *folder { "Choose folder ›" } else { "Choose file ›" };
            let kind = |name, f: bool| press(k, if f == *folder { Tone::Main } else { Tone::Quiet }, "", name, Some(Message::Ask(Dialog::Old(f))));
            (
                "Import old LupusGuard",
                vec![
                    wrap("Needs both of its passwords. Its files are only read.", 12.0, k.dim),
                    row![kind("Its folder", true), kind("A backup file", false)].into(),
                    ask(a, k, "Its personal password", "", one, true, Some(two)),
                    ask(a, k, "Its master key", "", two, true, None),
                ],
            )
        }
        Dialog::Restore => {
            (danger, done) = (true, "Choose file ›");
            ("Restore a backup", vec![wrap("This replaces your codes with the ones in the backup. Accounts added since then are lost. The current vault is kept beside it.", 13.0, k.fg)])
        }
    };
    let cancel = (!matches!(d, Dialog::Link(_))).then(|| press(k, Tone::Quiet, "", "Cancel", Some(Message::Dismiss)));
    let go = press(k, if danger { Tone::Danger } else { Tone::Main }, "", if a.busy { "…" } else { done }, (!a.busy).then_some(Message::Submit(a.form)));
    column![caps(title, if danger { k.danger } else { k.second }), column(body).spacing(18), row![space().width(Fill), cancel, go].spacing(8)].spacing(20).into()
}
