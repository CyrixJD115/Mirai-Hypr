//! Theme Studio without a window: a theme while it is being made, what can be
//! done to it, and whether it can be read. It has a history of its own.

use crate::desktop::Look;
use crate::lch::{code, from_code};
use crate::packs::{self, Colors, Draft, Pack};
use crate::settings::Store;
use crate::theme;
use serde::{Deserialize, Serialize};
use std::time::{Duration, Instant};

/// The colours that are chosen; Den mixes the shades that belong to them.
pub const MAIN: [(&str, &str); 7] = [
    ("accent", "Accent"), ("blue", "Second"), ("background", "Background"), ("darker_background", "Deep background"),
    ("foreground", "Text"), ("dark_foreground", "Quiet text"), ("muted", "Lines"),
];
pub const TERMINAL: [(&str, &str); 5] = [("red", "Red"), ("green", "Green"), ("yellow", "Yellow"), ("orange", "Orange"), ("magenta", "Violet")];
/// Names for `packs::EFFECTS`.
pub const EFFECTS: [(&str, &str); 6] = [("strands", "Strands"), ("drift", "Specks"), ("embers", "Sparks"), ("aurora", "Aurora"), ("grid", "Neon grid"), ("none", "Still")];
/// How far the second colour is turned from the accent.
pub const HARMONIES: [(&str, &str, f32); 5] = [("one", "One hue", 0.0), ("near", "Neighbours", 40.0), ("three", "Thirds", 120.0), ("split", "Split", 150.0), ("across", "Opposite", 180.0)];

/// Steps that can be taken back.
const KEPT: usize = 100;
/// What is dragged is one step until the hand rests.
const TOGETHER: Duration = Duration::from_millis(1200);

fn keys() -> impl Iterator<Item = &'static str> {
    MAIN.iter().chain(&TERMINAL).map(|(k, _)| *k)
}

pub fn valid(code: &str) -> bool {
    code.len() == 7 && code.starts_with('#') && code[1..].bytes().all(|b| b.is_ascii_hexdigit())
}

fn light(c: &str) -> f32 {
    let f = |i| { let v = c.get(i..i + 2).and_then(|t| u8::from_str_radix(t, 16).ok()).map_or(0.0, f32::from) / 255.0; if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) } };
    0.2126 * f(1) + 0.7152 * f(3) + 0.0722 * f(5)
}

/// How well one colour reads on another, 1 to 21. Text needs about 4.5.
pub fn contrast(a: &str, b: &str) -> f32 {
    let (x, y) = (light(a), light(b));
    (x.max(y) + 0.05) / (x.min(y) + 0.05)
}

/// One colour on the background, and how well it has to read there.
#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Check {
    pub key: &'static str,
    pub name: &'static str,
    pub least: f32,
    pub now: f32,
    pub good: bool,
}

pub fn checks(c: &Colors) -> Vec<Check> {
    let get = |k: &str| c.get(k).map_or("", String::as_str);
    let least = |k: &str| match k { "foreground" => 4.5, _ => 3.0 };
    let read = MAIN.iter().chain(&TERMINAL).filter(|(k, _)| !k.contains("background") && *k != "muted");
    read.map(|&(key, name)| {
        let now = contrast(get(key), get("background"));
        Check { key, name, least: least(key), now: (now * 10.0).floor() / 10.0, good: now >= least(key) }
    }).collect()
}

/// The same colour, only as much lighter (or darker, on a light ground) as it takes to read it.
fn readable(c: &str, on: &str, least: f32) -> String {
    let (mut l, chroma, h) = from_code(c);
    let step = if light(on) < 0.18 { 0.01 } else { -0.01 };
    let mut now = c.to_owned();
    while contrast(&now, on) < least && (0.0..=1.0).contains(&l) {
        l += step;
        now = code((l.clamp(0.0, 1.0), chroma, h));
    }
    now
}

/// Everything turned together: what the sliders say.
#[derive(Clone, Copy, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Turn {
    /// Degrees. Red, green and the others of the terminal stay what they are called.
    pub hue: f32,
    /// How colourful, 1 is as it was.
    pub color: f32,
    /// The base: 1 is nearly black, -1 lifted.
    pub depth: f32,
}

impl Default for Turn {
    fn default() -> Self {
        Self { hue: 0.0, color: 1.0, depth: 0.0 }
    }
}

impl Turn {
    fn of(self, from: &Colors) -> Colors {
        let mut out = from.clone();
        let t = Self { hue: self.hue.clamp(-180.0, 180.0), color: self.color.clamp(0.0, 2.0), depth: self.depth.clamp(-1.0, 1.0) };
        if t == Self::default() {
            return out;
        }
        // Where each part of the base is when it is nearly black, and how far it can be lifted.
        let base = |k: &str| match k { "background" => Some((0.11, 0.12)), "darker_background" => Some((0.06, 0.09)), "muted" => Some((0.30, 0.10)), _ => None };
        for (k, v) in out.iter_mut().filter(|(k, _)| keys().any(|n| n == *k)) {
            let (mut l, c, mut h) = from_code(v);
            if let Some((black, lift)) = base(k) {
                l = if t.depth > 0.0 { l + (black - l).min(0.0) * t.depth } else { l - lift * t.depth };
            }
            if MAIN.iter().any(|(n, _)| n == k) {
                h += t.hue;
            }
            *v = code((l, c * t.color, h));
        }
        out
    }
}

/// The second colour that goes with the accent, on a base with the accent's hue.
fn harmony(from: &Colors, degrees: f32) -> Colors {
    let mut c = from.clone();
    let get = |k: &str| from_code(from.get(k).map_or("", String::as_str));
    let (_, strong, hue) = get("accent");
    let (l, second, _) = get("blue");
    c.insert("blue".into(), code((l, second.max(strong * 0.7), hue + degrees)));
    for k in ["background", "darker_background", "foreground", "dark_foreground", "muted"] {
        let (l, chroma, _) = get(k);
        c.insert(k.into(), code((l, chroma, hue)));
    }
    c
}

#[derive(Clone, PartialEq, Debug)]
struct Now {
    draft: Draft,
    /// The palette with all its shades, as it came. They belong to it only while nobody changes the colours.
    whole: Colors,
}

pub struct Studio {
    now: Now,
    began: Draft,
    done: Vec<(String, Now)>,
    undone: Vec<(String, Now)>,
    last: Option<(String, Instant)>,
    /// What the sliders turn from.
    from: Colors,
    turn: Turn,
    /// The last change is one of many while something is dragged.
    pub dragged: bool,
    /// The page to go back to.
    pub back: &'static str,
}

impl Studio {
    /// One that is there, or a copy of it.
    pub fn new(p: &Pack, copy: bool) -> Self {
        let mut draft = Draft::from(p);
        if copy {
            draft.name.clear();
            draft.title = format!("{} copy", p.title).chars().take(80).collect();
        }
        Self::from_draft(draft)
    }

    /// Only the colours of this one, to begin with.
    pub fn fresh(p: &Pack) -> Self {
        let mut draft = Draft::from(p);
        (draft.name, draft.title, draft.logo, draft.wallpaper) = Default::default();
        draft.wallpapers.clear();
        draft.mark.clear();
        Self::from_draft(draft)
    }

    pub fn from_draft(mut draft: Draft) -> Self {
        if !draft.wallpaper.is_empty() && !draft.wallpapers.contains(&draft.wallpaper) {
            draft.wallpapers.insert(0, draft.wallpaper.clone());
        }
        Self {
            began: draft.clone(), from: draft.colors.clone(), now: Now { whole: draft.colors.clone(), draft },
            done: vec![], undone: vec![], last: None, turn: Turn::default(), dragged: false, back: "",
        }
    }

    pub fn draft(&self) -> &Draft {
        &self.now.draft
    }

    pub fn turn(&self) -> Turn {
        self.turn
    }

    /// Is there anything that would be lost?
    pub fn changed(&self) -> bool {
        self.now.draft != self.began
    }

    pub fn ready(&self) -> bool {
        !self.now.draft.title.trim().is_empty()
    }

    /// One step to take back. What is dragged says what it is: then it is one step together.
    fn step(&mut self, name: &str, drag: Option<&str>, act: impl FnOnce(&mut Now)) {
        let before = self.now.clone();
        act(&mut self.now);
        self.dragged = drag.is_some();
        let again = self.last.take().is_some_and(|(k, t)| Some(k.as_str()) == drag && t.elapsed() < TOGETHER);
        self.last = drag.map(|k| (k.to_owned(), Instant::now()));
        if self.now == before {
            return;
        }
        if !again {
            self.done.push((name.to_owned(), before));
            let extra = self.done.len().saturating_sub(KEPT);
            self.done.drain(..extra);
        }
        self.undone.clear();
    }

    /// The sliders begin anew from what there is now.
    fn settle(&mut self) {
        (self.from, self.turn) = (self.now.draft.colors.clone(), Turn::default());
    }

    pub fn can_undo(&self) -> Option<&str> {
        self.done.last().map(|d| d.0.as_str())
    }

    pub fn can_redo(&self) -> Option<&str> {
        self.undone.last().map(|d| d.0.as_str())
    }

    pub fn undo(&mut self, back: bool) -> Result<String, String> {
        let (from, to) = if back { (&mut self.done, &mut self.undone) } else { (&mut self.undone, &mut self.done) };
        let (name, then) = from.pop().ok_or(if back { "nothing to undo" } else { "nothing to redo" })?;
        to.push((name.clone(), std::mem::replace(&mut self.now, then)));
        (self.last, self.dragged) = (None, false);
        self.settle();
        Ok(name)
    }

    pub fn title(&mut self, title: &str) {
        let title = title.chars().filter(|c| !c.is_control()).take(80).collect();
        self.step("Name", Some("title"), |n| n.draft.title = title);
    }

    /// A code that is not one changes nothing.
    pub fn color(&mut self, key: &str, to: &str, dragged: bool) -> Result<(), String> {
        let (_, name) = MAIN.iter().chain(&TERMINAL).find(|(k, _)| *k == key).ok_or_else(|| format!("there is no colour {key}"))?;
        if !valid(to) {
            return Err(format!("'{to}' is not a colour like #00E0F0"));
        }
        self.step(name, dragged.then_some(key), |n| drop(n.draft.colors.insert(key.into(), to.to_uppercase())));
        self.settle();
        Ok(())
    }

    pub fn turn_to(&mut self, turn: Turn) {
        let colors = turn.of(&self.from);
        self.turn = turn;
        self.step("All colours", Some("turn"), |n| n.draft.colors = colors);
    }

    pub fn harmony(&mut self, id: &str) -> Result<(), String> {
        let (_, name, degrees) = HARMONIES.iter().find(|h| h.0 == id).ok_or("there is no such harmony")?;
        let colors = harmony(&self.now.draft.colors, *degrees);
        self.step(name, None, |n| n.draft.colors = colors);
        self.settle();
        Ok(())
    }

    /// Everything that is hard to read, made lighter or darker by just enough.
    pub fn repair(&mut self) {
        let mut colors = self.now.draft.colors.clone();
        let on = colors.get("background").cloned().unwrap_or_default();
        for c in checks(&colors).iter().filter(|c| !c.good) {
            let better = readable(&colors[c.key], &on, c.least);
            colors.insert(c.key.into(), better);
        }
        self.step("Easier to read", None, |n| n.draft.colors = colors);
        self.settle();
    }

    /// A whole palette, such as one from a picture.
    pub fn wear(&mut self, name: &str, colors: &Colors) {
        let whole = packs::complete(colors);
        self.step(name, None, |n| (n.draft.colors, n.whole) = (whole.clone(), whole));
        self.settle();
    }

    /// Empty for none of its own.
    pub fn logo(&mut self, file: &str) {
        self.step("Logo", None, |n| n.draft.logo = file.into());
    }

    pub fn add(&mut self, pictures: Vec<String>) {
        self.step("Wallpapers", None, |n| {
            for path in pictures {
                if !n.draft.wallpapers.contains(&path) {
                    if n.draft.wallpaper.is_empty() { n.draft.wallpaper.clone_from(&path) }
                    n.draft.wallpapers.push(path);
                }
            }
        });
    }

    pub fn cover(&mut self, path: &str) {
        if self.now.draft.wallpapers.iter().any(|p| p == path) && self.now.draft.wallpaper != path {
            self.step("Cover", None, |n| {
                n.draft.wallpaper = path.into();
                n.draft.mark.clear();
            });
        }
    }

    pub fn remove(&mut self, path: &str) {
        self.step("Wallpaper removed", None, |n| {
            n.draft.wallpapers.retain(|p| p != path);
            if n.draft.wallpaper == path {
                n.draft.wallpaper = n.draft.wallpapers.first().cloned().unwrap_or_default();
                n.draft.mark.clear();
            }
        });
    }

    pub fn effect(&mut self, effect: &str) -> Result<(), String> {
        let (_, name) = EFFECTS.iter().find(|e| e.0 == effect).ok_or_else(|| format!("there is no effect '{effect}'"))?;
        self.step(name, None, |n| n.draft.effect = effect.into());
        Ok(())
    }

    /// Only the colours chosen here once one was changed; Den mixes the shades that belong to them.
    pub fn to_save(&self) -> Draft {
        let mut d = self.now.draft.clone();
        d.colors = if keys().all(|k| d.colors.get(k) == self.now.whole.get(k)) { self.now.whole.clone() } else { d.colors.into_iter().filter(|(k, _)| keys().any(|n| n == k)).collect() };
        d
    }

    /// Saves it and puts it on. Answers what it is called.
    pub fn save(&self, s: &mut Store) -> Result<String, String> {
        let (draft, folders, look) = (self.to_save(), theme::folders(), s.look());
        let worn = packs::resolve(&folders, &look.theme);
        let name = packs::save(&folders, &draft)?;
        // A changed cover replaces what was chosen from its wallpapers before.
        // Personal files and what single screens wear stay.
        let stale = worn.is_some_and(|p| p.name == name && p.wallpapers.contains(&look.wallpaper) && (p.wallpaper != draft.wallpaper || !draft.wallpapers.contains(&look.wallpaper)));
        if stale {
            s.set_look(&draft.title, &Look { wallpaper: String::new(), ..look })?;
        }
        let pack = packs::resolve(&folders, &name).ok_or("the theme was saved, but cannot be read")?;
        s.choose_theme(&pack, None).map(|()| pack.title)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::Path;

    fn pack() -> Pack {
        Pack {
            name: "x".into(), title: "X".into(), logo: String::new(), colors_file: Default::default(), colors: [("accent".into(), "#112233".into())].into(),
            wallpaper: String::new(), wallpapers: vec![], effect: "drift".into(), mark: vec![], mine: true, auto: false,
        }
    }

    fn studio() -> Studio {
        Studio::new(&pack(), true)
    }

    #[test]
    fn editing_colours() {
        let mut s = studio();
        assert_eq!((s.draft().title.as_str(), s.draft().name.as_str(), s.draft().colors["accent"].as_str()), ("X copy", "", "#112233"));
        assert!(!s.changed() && s.to_save().colors.len() > 20, "untouched, it keeps its own shades");
        assert!(s.color("accent", "#ff88", false).is_err() && s.color("evil", "#ff8800", false).is_err());
        assert_eq!(s.draft().colors["accent"], "#112233", "half a code changes nothing");
        s.color("accent", "#ff8800", false).unwrap();
        s.color("red", "#ff0000", false).unwrap();
        assert_eq!((s.draft().colors["red"].as_str(), s.draft().colors["accent"].as_str()), ("#FF0000", "#FF8800"));
        assert_eq!(s.to_save().colors.len(), 12);
        s.title("  \n");
        assert!(!s.ready() && s.changed());
        s.title(&"狐".repeat(200));
        assert_eq!(s.draft().title.chars().count(), 80);
        assert!(Studio::fresh(&pack()).draft().title.is_empty());
    }

    #[test]
    fn a_drag_is_one_step_and_everything_can_be_taken_back() {
        let mut s = studio();
        for i in 0..5 {
            s.color("accent", &format!("#00000{i}"), true).unwrap();
        }
        assert!(s.dragged);
        s.effect("grid").unwrap();
        s.wear("Colours of the cover", &[("accent".to_owned(), "#ABCDEF".to_owned())].into());
        assert_eq!((s.done.len(), s.can_undo(), s.dragged), (3, Some("Colours of the cover"), false));
        assert!(s.to_save().colors.len() > 20);
        assert_eq!(s.undo(true).unwrap(), "Colours of the cover");
        assert_eq!((s.draft().effect.as_str(), s.draft().colors["accent"].as_str()), ("grid", "#000004"));
        s.undo(true).unwrap();
        s.undo(true).unwrap();
        assert!(!s.changed() && s.undo(true).is_err());
        s.undo(false).unwrap();
        assert_eq!(s.draft().colors["accent"], "#000004");
        s.effect("none").unwrap();
        assert!(s.can_redo().is_none() && s.effect("bad").is_err());
    }

    #[test]
    fn gallery_keeps_one_cover_and_clears_a_stale_halo() {
        let mut s = studio();
        s.logo("leaf.png");
        s.add(vec!["dawn.webp".into(), "dusk.jpg".into(), "dawn.webp".into()]);
        assert_eq!(s.draft().wallpapers, ["dawn.webp", "dusk.jpg"]);
        assert_eq!(s.draft().wallpaper, "dawn.webp");
        s.now.draft.mark = vec![0.3, 0.4, 0.1];
        s.cover("nowhere.jpg");
        assert!(!s.draft().mark.is_empty());
        s.cover("dusk.jpg");
        assert!(s.draft().mark.is_empty());
        assert_eq!(s.to_save().wallpaper, "dusk.jpg");
        s.remove("dusk.jpg");
        assert_eq!(s.draft().wallpaper, "dawn.webp");
        s.remove("dawn.webp");
        assert!(s.to_save().wallpaper.is_empty());
        assert_eq!(s.to_save().logo, "leaf.png");
    }

    #[test]
    fn warns_about_contrast_and_repairs_it() {
        assert!(contrast("#FFFFFF", "#000000") > 20.9);
        let mut s = studio();
        s.color("foreground", "#0A1222", false).unwrap();
        let hard = |s: &Studio| checks(&s.draft().colors).into_iter().filter(|c| !c.good).map(|c| c.key).collect::<Vec<_>>();
        assert_eq!(hard(&s), ["accent", "foreground"]);
        let before = s.draft().colors.clone();
        s.repair();
        assert!(hard(&s).is_empty());
        assert_eq!((&s.draft().colors["blue"], &s.draft().colors["background"]), (&before["blue"], &before["background"]), "what could be read stays");
        assert!(crate::lch::apart(from_code(&s.draft().colors["accent"]).2, from_code(&before["accent"]).2) < 6.0, "it is the same hue");
        // On a light ground they get darker.
        s.color("background", "#F4F4F8", false).unwrap();
        s.repair();
        assert!(hard(&s).is_empty() && light(&s.draft().colors["foreground"]) < 0.2);
        s.undo(true).unwrap();
        assert!(!hard(&s).is_empty());
    }

    #[test]
    fn all_of_it_turns_together_and_back() {
        let mut s = studio();
        s.wear("", &packs::resolve(&[Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../themes")], "mirai").unwrap().colors);
        let before = s.draft().colors.clone();
        let hue = |c: &Colors, k: &str| from_code(&c[k]).2;
        s.turn_to(Turn { hue: 90.0, ..Turn::default() });
        assert!(crate::lch::apart(hue(&s.draft().colors, "accent"), hue(&before, "accent") + 90.0) < 4.0);
        assert_eq!(s.draft().colors["red"], before["red"], "red stays red");
        s.turn_to(Turn { depth: 1.0, ..Turn::default() });
        assert!(light(&s.draft().colors["background"]) < light(&before["background"]) && light(&s.draft().colors["darker_background"]) < 0.002);
        assert_eq!(s.draft().colors["foreground"], before["foreground"]);
        s.turn_to(Turn { depth: -1.0, color: 0.0, hue: 0.0 });
        assert!(light(&s.draft().colors["background"]) > light(&before["background"]) && from_code(&s.draft().colors["red"]).1 < 0.01);
        s.turn_to(Turn::default());
        assert_eq!(s.draft().colors, before, "nothing is lost on the way");
        s.harmony("across").unwrap();
        assert!(crate::lch::apart(hue(&s.draft().colors, "blue"), hue(&before, "accent") + 180.0) < 6.0);
        assert!(s.harmony("bad").is_err() && s.turn() == Turn::default());
    }

    #[test]
    fn the_built_in_themes_can_be_read() {
        for p in packs::list_in(&[Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../themes")]) {
            let hard: Vec<_> = checks(&p.colors).into_iter().filter(|c| !c.good).collect();
            assert!(hard.is_empty(), "{}: {hard:?}", p.name);
        }
    }

    #[test]
    fn effects_have_names() {
        assert_eq!(EFFECTS.map(|e| e.0), packs::EFFECTS);
    }
}
