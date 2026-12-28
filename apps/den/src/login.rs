//! Signing in and locking, the start picture and the boot menu.

use fur_ui::holo::Panel;
use crate::app::{self, Den};
use crate::rows::{heading, line, page, sections};
use den_core::greet::{self, Login, Menu, Wish};
use den_core::settings::{Kind, Setting};
use den_core::packs;
use fur_ui::widgets::{El, Tone, arrive, caps, gap, icon, label, press};
use fur_ui::{FONT, Skin};
use iced::widget::{column, container, row, space, text};
use iced::{Center, Fill};
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Seen(Box<Seen>),
    Design(String),
    Splash(String),
    Menu(String),
    /// Copy the colours of the theme that is worn now.
    Colors(bool),
    Preview,
    Previewed(Result<(), String>),
    LockPreview,
    Apply(Part),
    Applied(Result<(), String>),
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Part {
    Login,
    Splash,
    Menu,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Seen {
    pub login: Login,
    pub splash: String,
    pub menu: Menu,
    pub logins: Vec<String>,
    pub splashes: Vec<String>,
    pub menus: Vec<String>,
}

#[derive(Default)]
pub struct State {
    pub seen: Option<Seen>,
    /// As it shall be.
    pub login: Login,
    pub splash: String,
    pub menu: Menu,
    pub busy: bool,
}

const ROOT: &str = "/";

pub fn look() -> Box<Seen> {
    let root = Path::new(ROOT);
    let (login, splash, menu) = greet::now(root);
    Box::new(Seen { login, splash, menu, logins: greet::logins(root), splashes: greet::splashes(root), menus: greet::menus(root) })
}

/// Only what differs from the design's own file is worth writing.
fn known(options: &BTreeMap<String, String>) -> BTreeMap<String, String> {
    options.iter().filter(|(k, _)| greet::COLORS.iter().any(|c| c.0 == *k) || OPTIONS.iter().any(|o| o.0 == *k)).map(|(k, v)| (k.clone(), v.clone())).collect()
}

/// Ask for the password, then do it as root.
pub fn apply(w: &Wish) -> Result<(), String> {
    let den = std::env::current_exe().map_err(|e| e.to_string())?;
    let mut child = Command::new("pkexec").arg(den).arg("apply-as-root").stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::piped()).spawn().map_err(|e| format!("pkexec: {e}"))?;
    let text = serde_json::to_vec(w).map_err(|e| e.to_string())?;
    child.stdin.take().ok_or("no way in")?.write_all(&text).map_err(|e| e.to_string())?;
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    match out.status.code() {
        Some(0) => Ok(()),
        Some(126 | 127) => Err("Nothing was changed: no password was given.".into()),
        _ => Err(String::from_utf8_lossy(&out.stderr).trim().trim_start_matches("den: ").to_owned()),
    }
}

/// The other end of [`apply`].
pub fn as_root() -> Result<(), String> {
    use std::os::unix::fs::MetadataExt;
    if std::fs::metadata("/proc/self").map_err(|e| e.to_string())?.uid() != 0 {
        return Err("this part is for root; use the window".into());
    }
    let mut text = String::new();
    std::io::Read::read_to_string(&mut std::io::Read::take(std::io::stdin(), 65536), &mut text).map_err(|e| e.to_string())?;
    greet::apply(Path::new(ROOT), &serde_json::from_str(&text).map_err(|e| e.to_string())?)
}

fn copy(from: &Path, to: &Path) -> std::io::Result<()> {
    std::fs::create_dir_all(to)?;
    for e in std::fs::read_dir(from)?.flatten() {
        let (a, b) = (e.path(), to.join(e.file_name()));
        if a.is_dir() { copy(&a, &b)? } else { std::fs::copy(&a, &b).map(|_| ())? }
    }
    Ok(())
}

/// The login screen in a window, from a copy with the new options.
pub fn preview(l: &Login) -> Result<(), String> {
    let cache = std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache/den/login")).ok_or("there is no home")?;
    let to = cache.join(&l.theme);
    copy(&greet::login_dir(Path::new(ROOT), &l.theme), &to).map_err(|e| format!("{}: {e}", l.theme))?;
    std::fs::write(to.join("theme.conf.user"), greet::user_conf(&known(&l.options))?).map_err(|e| e.to_string())?;
    let out = Command::new("sddm-greeter-qt6").args(["--test-mode", "--theme"]).arg(&to).env("QML_XHR_ALLOW_FILE_READ", "1").stdout(Stdio::null()).stderr(Stdio::null()).status().map_err(|e| format!("sddm-greeter-qt6: {e}"))?;
    if out.success() || out.code().is_none() { Ok(()) } else { Err("the preview ended with an error".into()) }
}

const OPTIONS: [(&str, &str, &str); 6] = [
    ("clock24", "24-hour clock", ""),
    ("ambient", "Living backdrop", "Glow and slow movement"),
    ("reducedMotion", "Less movement", "No start sequence"),
    ("showBattery", "Battery", ""),
    ("effects", "Effects", "Grid, rings and scan lines"),
    ("preferredSession", "Session chosen first", "Empty is the one used last"),
];

pub fn kind_of(key: &str) -> Kind {
    match key {
        "effects" => Kind::Choice { of: [("high", "All"), ("low", "Few"), ("off", "None")].map(|(v, n)| (json!(v), n.into())).into() },
        "preferredSession" => Kind::Text { hint: "hyprland".into() },
        _ => Kind::Switch,
    }
}

pub fn value(l: &Login, key: &str) -> Value {
    let v = l.options.get(key).map_or("", String::as_str);
    if kind_of(key) == Kind::Switch { json!(v == "true") } else { json!(v) }
}

fn send(m: Message) -> M {
    M::Login(m)
}

/// `furarchy-v4-vortex-greeter` for people.
fn nice(name: &str) -> String {
    name.trim_end_matches("-greeter").replace('-', " ")
}

fn choose<'a>(k: Skin, all: &[String], now: &str, on: fn(String) -> Message) -> El<'a, M> {
    row(all.iter().map(|n| press(k, if n == now { Tone::Main } else { Tone::Quiet }, "", &nice(n), Some(send(on(n.clone())))))).wrap().vertical_spacing(2).into()
}

pub fn view(den: &Den) -> El<'_, M> {
    let s = &den.login;
    let mut out = column![heading(den, "Login and lock", "Who goes there?"), gap(20)];
    let Some(seen) = &s.seen else { return page(den, out.push(label("Looking…", 13.0, den.skin().dim))) };
    let (a, k) = den.arriving(1);
    let ready = |part: bool| (!s.busy && part).then_some(());
    let button = |words: &str, part: Part, changed: bool| press(k, if changed { Tone::Main } else { Tone::Quiet }, icon::CHECK, words, ready(changed).map(|()| send(Message::Apply(part))));
    let small = |t: &'static str| text(t).size(11).font(FONT).color(k.dim);

    let mut login = column![caps("Login screen", k.second), gap(10), choose(k, &seen.logins, &s.login.theme, Message::Design)];
    if s.login.options.contains_key("effects") {
        for (key, title, help) in OPTIONS {
            let one = Setting { id: format!("login:{key}"), page: "", section: "", title: title.into(), help: help.into(), kind: kind_of(key), deep: false, words: "" };
            login = login.push(line(den, &one, value(&s.login, key), false, k));
        }
        let colors = row![label("Colours", 14.0, k.fg), space().width(Fill), press(k, Tone::Quiet, icon::PALETTE, "From my theme", Some(send(Message::Colors(true)))), press(k, Tone::Quiet, icon::UNDO, "Its own", Some(send(Message::Colors(false))))].align_y(Center).padding([8, 18]);
        login = login.push(colors);
    } else {
        login = login.push(gap(10)).push(small("This design has no options that Den knows."));
    }
    let changed = s.login != seen.login;
    login = login.push(gap(12)).push(row![press(k, Tone::Quiet, "", "Preview", (!s.busy).then_some(send(Message::Preview))), space().width(Fill), button("Use it", Part::Login, changed)]);

    let lock = column![container(sections(den, "lock", 2)), gap(8), row![space().width(Fill), press(k, Tone::Quiet, "", "Preview the lock screen", Some(send(Message::LockPreview)))]];

    let splash = column![caps("While starting", k.second), gap(10), choose(k, &seen.splashes, &s.splash, Message::Splash), gap(10), row![container(small("Goes into the start image, which is built again. That takes a minute or two.")).width(Fill), button("Use it", Part::Splash, s.splash != seen.splash)].align_y(Center)];
    let wait = Setting { id: "login:seconds".into(), page: "", section: "", title: "Waits for".into(), help: String::new(), kind: Kind::Number { min: 1.0, max: 30.0, step: 1.0, unit: "s".into() }, deep: false, words: "" };
    let menu = column![caps("Boot menu", k.second), gap(10), choose(k, &seen.menus, &s.menu.theme, Message::Menu), line(den, &wait, json!(s.menu.seconds), false, k), gap(6), row![container(small("The new menu is made beside the old one and checked before it takes its place.")).width(Fill), button("Use it", Part::Menu, s.menu != seen.menu)].align_y(Center)];

    out = out.push(arrive(k, a, card(k, login))).push(gap(20)).push(lock).push(gap(20)).push(arrive(k, a, card(k, splash))).push(gap(16)).push(arrive(k, a, card(k, menu))).push(gap(14));
    out = out.push(small("These belong to the system, so they ask for your password. What was there before is kept in /var/backups/den."));
    page(den, out)
}

fn card<'a>(k: Skin, inside: iced::widget::Column<'a, M>) -> El<'a, M> {
    container(inside).padding([18, 22]).width(Fill).panel(k, 22.0).into()
}

impl Den {
    pub fn login(&mut self, m: Message) -> iced::Task<M> {
        let s = &mut self.login;
        match m {
            Message::Seen(seen) => {
                (s.login, s.splash, s.menu, s.busy) = (seen.login.clone(), seen.splash.clone(), seen.menu.clone(), false);
                s.seen = Some(*seen);
            }
            Message::Design(theme) => {
                let options = greet::options(&greet::login_dir(Path::new(ROOT), &theme));
                s.login = Login { theme, options };
            }
            Message::Splash(n) => s.splash = n,
            Message::Menu(n) => s.menu.theme = n,
            Message::Colors(mine) => {
                let own = greet::options(&greet::login_dir(Path::new(ROOT), &s.login.theme));
                let colors = packs::find(&self.packs, &self.look.theme).map(|p| packs::complete(&p.colors)).unwrap_or_default();
                let file = std::fs::read_to_string(greet::login_dir(Path::new(ROOT), &s.login.theme).join("theme.conf")).unwrap_or_default();
                for (theirs, ours) in greet::COLORS {
                    let first = file.lines().find_map(|l| l.strip_prefix(theirs)?.trim_start().strip_prefix('=').map(|v| v.trim().to_owned()));
                    if let Some(v) = if mine { colors.get(ours).cloned() } else { first.or_else(|| own.get(theirs).cloned()) } {
                        s.login.options.insert(theirs.into(), v);
                    }
                }
                self.say(if mine { "The colours of your theme are ready; look at the preview." } else { "Its own colours are back." }, false, false);
            }
            Message::Preview => {
                let l = s.login.clone();
                return app::beside(move || preview(&l), |r| send(Message::Previewed(r)));
            }
            Message::Previewed(r) => {
                if let Err(e) = r {
                    self.say(e, true, false);
                }
            }
            Message::LockPreview => {
                let result = crate::tell_shell(&["lock", "preview"]);
                self.changed(result);
            }
            Message::Apply(part) => {
                let mut w = Wish::default();
                match part {
                    Part::Login => w.login = Some(Login { theme: s.login.theme.clone(), options: known(&s.login.options) }),
                    Part::Splash => w.splash = Some(s.splash.clone()),
                    Part::Menu => w.menu = Some(s.menu.clone()),
                }
                s.busy = true;
                self.say(if part == Part::Splash { "Building the start image; keep the computer on." } else { "One moment…" }, false, false);
                return app::beside(move || apply(&w), |r| send(Message::Applied(r)));
            }
            Message::Applied(r) => {
                s.busy = false;
                match r {
                    Ok(()) => self.say("Done. You will see it at the next start.", false, false),
                    Err(e) => {
                        self.say(e, true, false);
                        return iced::Task::none();
                    }
                }
                return app::beside(look, |l| send(Message::Seen(l)));
            }
        }
        iced::Task::none()
    }

    /// One of the login design's options.
    pub fn login_option(&mut self, key: &str, v: &Value) -> Result<(), String> {
        if key == "seconds" {
            self.login.menu.seconds = v.as_f64().unwrap_or(5.0) as u32;
            return Ok(());
        }
        let v = kind_of(key).check(v)?;
        self.login.login.options.insert(key.into(), v.as_str().map_or_else(|| v.to_string(), |s| s.trim().to_owned()));
        Ok(())
    }
}
