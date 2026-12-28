//! Wallpapers: what is worn, where, and where to find more.

use fur_ui::holo::Panel;
use crate::app::{self, Den, NAV};
use crate::rows::{heading, page, sections};
use crate::themes::picture;
use crate::{extract, hypr_screens, studio};
use den_core::packs;
use den_core::settings::Store;
use den_core::theme::folders;
use den_core::walls::{self, Found, SOURCES, Source};
use fur_ui::widgets::{El, Tone, arrive, gap, icon, input_style, label, press};
use fur_ui::{FONT, Skin, fade};
use iced::widget::{column, container, mouse_area, row, space, stack, text_input};
use iced::{Border, Center, Fill, Padding, mouse};
use std::path::Path;

type M = app::Message;

#[derive(Clone, Debug)]
pub enum Message {
    Screens(Vec<String>),
    From(Source),
    On(String),
    Words(String),
    Search,
    More,
    Found(u32, Result<Vec<Found>, String>),
    /// Bring it here if it is far away, then wear it.
    Take(String),
    /// Bring it here, then make a theme of it.
    Theme(String),
    Took(Result<String, String>, bool),
    Drafted(Result<den_core::packs::Draft, String>),
    Open,
}

pub struct State {
    pub screens: Vec<String>,
    pub source: Source,
    /// The screen that is dressed; empty is all.
    pub on: String,
    pub words: String,
    pub found: Vec<Found>,
    pub page: u32,
    /// A search belongs to this number; answers to older ones are dropped.
    pub turn: u32,
    pub busy: bool,
    pub more: bool,
    pub taking: Option<String>,
}

impl Default for State {
    fn default() -> Self {
        Self { screens: vec![], source: Source::Mine, on: String::new(), words: String::new(), found: vec![], page: 1, turn: 0, busy: false, more: false, taking: None }
    }
}

/// Dress the desktop, or one screen, in a file. An empty path is the
/// theme's own wallpaper.
pub fn wear(s: &mut Store, path: &str, screen: &str, quiet: bool) -> Result<(), String> {
    let mut look = s.look();
    if !path.is_empty() {
        if !Path::new(path).is_file() {
            return Err(format!("{path} is not there"));
        }
        // The lock screen and lists show this instead of the video.
        walls::make_still(path)?;
    }
    if screen.is_empty() {
        look.screens.clear();
        look.wallpaper = path.into();
        // Colours that came from a wallpaper have none of their own.
        if path.is_empty() && look.theme.starts_with("wall-") {
            look.theme = den_core::theme::DEFAULT.into();
        }
        if !path.is_empty() && s.get("desktop:colorsFromWallpaper") == true {
            let colors = extract::from_file(Path::new(path))?;
            look.theme = packs::save_auto(&folders(), "From the wallpaper", &colors)?;
        }
    } else if path.is_empty() {
        look.screens.remove(screen);
    } else {
        look.screens.insert(screen.into(), path.into());
    }
    if quiet { s.wear_quietly(&look) } else { s.set_look("Wallpaper", &look) }
}

/// Another one from the folder, by chance.
pub fn next(s: &mut Store, quiet: bool) -> Result<String, String> {
    let now = s.look().wallpaper;
    let all: Vec<String> = walls::mine(&s.wallpaper_folder()).into_iter().map(|f| f.at).filter(|p| *p != now).collect();
    let nanos = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.subsec_nanos() as usize);
    let pick = all.get(nanos / 1000 % all.len().max(1)).ok_or_else(|| format!("there is nothing else in {}", s.wallpaper_folder().display()))?.clone();
    wear(s, &pick, "", quiet).map(|()| pick)
}

fn send(m: Message) -> M {
    M::Walls(m)
}

fn card<'a>(den: &'a Den, f: &'a Found, worn: bool, height: f32, a: f32, k: Skin) -> El<'a, M> {
    let hot = den.hover.get(&f.at).map_or(0.0, |s| s.value.clamp(0.0, 1.0));
    let taking = den.walls.taking.as_ref() == Some(&f.at);
    let edge = if worn || taking { k.accent } else { fade(k.line, 0.4 + 0.6 * hot) };
    let mut over = row![label(if taking { "Coming…" } else { f.words.as_str() }, 11.0, fade(k.fg, hot.max(if taking { 1.0 } else { 0.0 }))), space().width(Fill)].align_y(Center);
    if hot > 0.05 {
        let t = Skin { dim: fade(k.fg, hot), accent: fade(k.accent, hot), ..k };
        over = over.push(press(t, Tone::Quiet, icon::PALETTE, "", Some(send(Message::Theme(f.at.clone())))));
    }
    let veil = hot.max(if taking { 1.0 } else { 0.0 });
    let foot = container(container(over).padding([2, 12]).width(Fill).style(move |_| container::Style { background: Some(fade(k.ink, 0.78 * veil).into()), border: Border { radius: iced::border::bottom(14.0), ..Default::default() }, ..Default::default() })).align_bottom(Fill);
    let badge = f.live.then(|| container(container(label("live", 10.0, k.accent)).padding([3, 9]).style(move |_| container::Style { background: Some(fade(k.ink, 0.75).into()), border: Border { radius: fur_ui::round(99.0).into(), ..Default::default() }, ..Default::default() })).padding(8));
    let frame = container(stack![picture(den, &f.small, height, 14.0, 1.0 + 0.05 * hot, a), badge, foot]).padding(2).height(height + 4.0).width(Fill).style(move |_| container::Style {
        border: Border { color: edge, width: 2.0, radius: fur_ui::round(16.0).into() },
        ..Default::default()
    });
    mouse_area(frame)
        .on_enter(M::Hover(f.at.clone(), true))
        .on_exit(M::Hover(f.at.clone(), false))
        .on_press(send(Message::Take(f.at.clone())))
        .interaction(mouse::Interaction::Pointer)
        .into()
}

pub fn view(den: &Den) -> El<'_, M> {
    let w = &den.walls;
    let (a, k) = den.arriving(1);
    let sources = row(SOURCES.iter().map(|(s, _, name)| press(k, if *s == w.source { Tone::Main } else { Tone::Quiet }, "", name, Some(send(Message::From(*s))))));
    let hint = match w.source { Source::Mine => "find in your folder…", Source::Furry => "tags, such as fox forest night", _ => "fox, space, neon city…" };
    let find = text_input(hint, &w.words).on_input(|t| send(Message::Words(t))).on_submit(send(Message::Search)).size(14).font(FONT).padding([9, 14]).width(300).style(input_style(k));
    let mut top = column![row![sources, space().width(Fill), find].align_y(Center)].spacing(10);
    if w.screens.len() > 1 {
        let all = std::iter::once(("", "All screens")).chain(w.screens.iter().map(|s| (s.as_str(), s.as_str())));
        let mut on = row(all.map(|(s, n)| press(k, if s == w.on { Tone::Main } else { Tone::Quiet }, "", n, Some(send(Message::On(s.into()))))));
        let worn = if w.on.is_empty() { !den.look.wallpaper.is_empty() } else { den.look.screens.contains_key(&w.on) };
        on = on.push(space().width(Fill)).push(press(k, Tone::Quiet, icon::UNDO, "The theme's own", worn.then_some(send(Message::Take(String::new())))));
        top = top.push(on.align_y(Center));
    }
    let mut out = column![heading(den, "Wallpapers", "What is behind it all"), gap(20), arrive(k, a, container(top).padding([14, 18]).width(Fill).panel(k, 22.0)), gap(18)];
    let room = den.size.width - NAV - 92.0;
    let across = ((room / 270.0) as usize).max(2);
    let height = (room / across as f32 - 18.0) * 9.0 / 16.0;
    let shown = if w.on.is_empty() { &den.look.wallpaper } else { den.look.screens.get(&w.on).unwrap_or(&den.look.wallpaper) };
    for (r, line) in w.found.chunks(across).enumerate() {
        let mut cells = row![].spacing(14);
        for (c, f) in line.iter().enumerate() {
            let (a, k) = den.arriving(2 + (r * across + c).min(12));
            cells = cells.push(container(card(den, f, f.at == *shown, height, a, k)).padding(Padding { top: (1.0 - a) * 26.0, ..Padding::ZERO }).width(Fill));
        }
        for _ in line.len()..across {
            cells = cells.push(space().width(Fill));
        }
        out = out.push(cells).push(gap(14));
    }
    let note = if w.busy { "Looking…".to_owned() } else if w.found.is_empty() { if w.source == Source::Mine { format!("Nothing here yet. Put pictures or videos in {}, or look on the other tabs.", den.store.wallpaper_folder().display()) } else { "Nothing found.".into() } } else { String::new() };
    if !note.is_empty() {
        out = out.push(label(note, 13.0, k.dim)).push(gap(14));
    }
    let foot = row![w.more.then(|| press(k, Tone::Quiet, icon::MORE, "More", (!w.busy).then_some(send(Message::More)))), space().width(Fill), press(k, Tone::Quiet, icon::IMAGE, "Another file", Some(M::PickPicture)), press(k, Tone::Quiet, "", "Open my folder", Some(send(Message::Open)))];
    page(den, out.push(foot).push(gap(20)).push(sections(den, "wallpapers", 3)))
}

pub fn draft(path: &str) -> Result<packs::Draft, String> {
    let title: String = Path::new(path).file_stem().map(|s| s.to_string_lossy().replace(['-', '_'], " ")).unwrap_or_default().chars().take(30).collect();
    // A theme holds pictures; a moving one is there as its still.
    let still = walls::make_still(path)?;
    Ok(packs::Draft { name: String::new(), title, colors: packs::complete(&extract::from_file(Path::new(path))?), effect: "none".into(), logo: String::new(), wallpapers: vec![], wallpaper: still.display().to_string(), mark: vec![] })
}

impl Den {
    fn wall_search(&mut self, page: u32) -> iced::Task<M> {
        let w = &mut self.walls;
        w.turn += 1;
        w.busy = true;
        w.page = page;
        if page == 1 {
            w.found.clear();
        }
        let (source, words, turn, folder) = (w.source, w.words.clone(), w.turn, self.store.wallpaper_folder());
        app::beside(move || walls::search(source, &words, page, &folder), move |r| send(Message::Found(turn, r)))
    }

    pub fn wall(&mut self, m: Message) -> iced::Task<M> {
        match m {
            Message::Screens(s) => {
                self.walls.screens = s;
                if self.walls.found.is_empty() {
                    return self.wall_search(1);
                }
            }
            Message::From(s) => {
                self.walls.source = s;
                return self.wall_search(1);
            }
            Message::On(s) => self.walls.on = s,
            Message::Words(t) => {
                self.walls.words = t;
                if self.walls.source == Source::Mine {
                    return self.wall_search(1);
                }
            }
            Message::Search => return self.wall_search(1),
            Message::More => return self.wall_search(self.walls.page + 1),
            Message::Found(turn, r) => {
                if turn != self.walls.turn {
                    return iced::Task::none();
                }
                self.walls.busy = false;
                match r {
                    Ok(new) => {
                        self.walls.more = !new.is_empty() && self.walls.source != Source::Mine;
                        let fresh: Vec<Found> = new.into_iter().filter(|f| !self.walls.found.iter().any(|x| x.at == f.at)).collect();
                        self.walls.found.extend(fresh);
                        return self.fetch();
                    }
                    Err(e) => self.say(e, true, false),
                }
            }
            Message::Take(at) if at.is_empty() => return self.wear_wall(""),
            Message::Take(at) | Message::Theme(at) if self.walls.taking.is_some() => {
                let _ = at;
                self.say("One is still on its way.", false, false);
            }
            Message::Take(at) => return self.take(at, false),
            Message::Theme(at) => return self.take(at, true),
            Message::Took(r, theme) => {
                self.walls.taking = None;
                match r {
                    Ok(path) if theme => return app::beside(move || draft(&path), |d| send(Message::Drafted(d))),
                    Ok(path) => return self.wear_wall(&path),
                    Err(e) => self.say(e, true, false),
                }
            }
            Message::Drafted(Ok(d)) => {
                self.draft = Some(studio::Studio::from_draft(d));
                let go = self.go(app::Page::Studio);
                return iced::Task::batch([go, self.fetch()]);
            }
            Message::Drafted(Err(e)) => self.say(e, true, false),
            Message::Open => {
                let folder = self.store.wallpaper_folder();
                let _ = std::fs::create_dir_all(&folder);
                return app::beside(move || drop(std::process::Command::new("xdg-open").arg(folder).status()), |()| M::Check);
            }
        }
        iced::Task::none()
    }

    fn take(&mut self, at: String, theme: bool) -> iced::Task<M> {
        let folder = self.store.wallpaper_folder();
        self.walls.taking = Some(at.clone());
        app::beside(move || walls::get(&at, &folder).and_then(|p| { let p = p.display().to_string(); walls::make_still(&p).map(|_| p) }), move |r| send(Message::Took(r, theme)))
    }

    pub fn wear_wall(&mut self, path: &str) -> iced::Task<M> {
        let on = self.walls.on.clone();
        let result = wear(&mut self.store, path, &on, false);
        if result.is_ok() {
            self.say("Wallpaper changed.", false, true);
        }
        self.changed(result);
        self.refresh()
    }
}

pub fn look() -> Vec<String> {
    hypr_screens()
}
