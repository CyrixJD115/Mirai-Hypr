//! What can be pointed at: screens, windows, and the panels of the shell.

use den_core::hypr;
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// On the desk, in its own units: a screen at twice the size counts half its pixels.
#[derive(Clone, Copy, PartialEq, Debug, Default, Serialize, Deserialize)]
pub struct Place {
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
}

impl Place {
    pub fn around(all: impl IntoIterator<Item = Place>) -> Place {
        let e = all.into_iter().fold((f64::MAX, f64::MAX, f64::MIN, f64::MIN), |e, p| (e.0.min(p.x), e.1.min(p.y), e.2.max(p.x + p.w), e.3.max(p.y + p.h)));
        if e.2 < e.0 { Place::default() } else { Place { x: e.0, y: e.1, w: e.2 - e.0, h: e.3 - e.1 } }
    }

    pub fn has(&self, x: f64, y: f64) -> bool {
        x >= self.x && y >= self.y && x < self.x + self.w && y < self.y + self.h
    }

    /// What of it is within the other, if anything is.
    pub fn within(&self, other: &Place) -> Option<Place> {
        let (x, y) = (self.x.max(other.x), self.y.max(other.y));
        let (w, h) = ((self.x + self.w).min(other.x + other.w) - x, (self.y + self.h).min(other.y + other.h) - y);
        (w > 0.0 && h > 0.0).then_some(Place { x, y, w, h })
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Sort {
    Screen,
    Window,
    /// A layer: a panel, the island, a sidebar, a widget.
    Panel,
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Thing {
    pub sort: Sort,
    /// A screen's name; the address of a window or a layer.
    pub id: String,
    /// A layer's is a name for people: "Dock".
    pub title: String,
    /// The class of a window, the namespace of a layer.
    pub app: String,
    /// What can be seen of it on the screens.
    pub place: Place,
    /// The screen it is on.
    pub screen: String,
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Screen {
    pub name: String,
    pub place: Place,
    pub scale: f64,
    pub focused: bool,
    /// Pictures a second.
    pub rate: f64,
}

/// `things` begins with what is on top, so the first that has a point is the one that is seen there.
#[derive(Clone, PartialEq, Debug, Default, Serialize, Deserialize)]
pub struct Desk {
    pub all: Place,
    pub screens: Vec<Screen>,
    pub things: Vec<Thing>,
}

fn num(v: &Value) -> f64 {
    v.as_f64().unwrap_or(0.0)
}

fn word(v: &Value) -> String {
    v.as_str().unwrap_or_default().to_owned()
}

pub fn look() -> Result<Desk, String> {
    Ok(read(&hypr::json("monitors")?, &hypr::json("clients").unwrap_or_default(), &hypr::json("layers").unwrap_or_default()))
}

impl Desk {
    /// What is seen there.
    pub fn at(&self, x: f64, y: f64) -> Option<&Thing> {
        self.things.iter().find(|t| t.place.has(x, y))
    }

    /// The screen in use.
    pub fn screen(&self) -> Option<&Screen> {
        self.screens.iter().find(|s| s.focused).or(self.screens.first())
    }

    /// By address, name, or what a panel is called; one on the screen in use comes first.
    pub fn panel(&self, name: &str) -> Option<&Thing> {
        let here = self.screen().map(|s| s.name.as_str());
        let is = |t: &&Thing| t.sort == Sort::Panel && (t.id == name || t.app == name || t.title.eq_ignore_ascii_case(name));
        self.things.iter().filter(is).min_by_key(|t| Some(t.screen.as_str()) != here)
    }
}

/// Layers that are there without being anything to look at, and our own.
const NOTHING: [&str; 6] = ["furarchy-pawprint", "quickshell:regionSelector", "quickshell:screenCorners", "furarchy-snow", "selection", "hyprpicker"];

/// What a layer is called, by its namespace.
fn title(namespace: &str) -> String {
    let known = [
        ("furarchy-island", "Island"), ("furarchy-menu", "Menu"), ("furarchy-panel", "Details of a panel"), ("furarchy-panel-start", "Start menu"),
        ("furarchy-panel-edit", "Panel editor"), ("furarchy-panel-edit-room", "Panel editor"), ("furarchy-osd", "Level"), ("furarchy-desktop", "Desktop"), ("furarchy-startup", "Startup"),
        ("quickshell:sidebarLeft", "Left sidebar"), ("quickshell:sidebarRight", "Right sidebar"), ("quickshell:notificationPopup", "Notifications"),
        ("quickshell:osk", "On-screen keyboard"), ("quickshell:mediaControls", "Music player"), ("quickshell:onScreenDisplay", "Level"), ("quickshell:cheatsheet", "Shortcuts"),
        ("quickshell:session", "Power menu"), ("quickshell:overlay", "Floating widgets"), ("quickshell:polkit", "Password"), ("quickshell:background", "Wallpaper"),
        ("swaync-notification-window", "Notifications"), ("swaync-control-center", "Notifications"),
    ];
    if let Some((_, name)) = known.iter().find(|(n, _)| *n == namespace) {
        return (*name).into();
    }
    // `furarchy-panel:side-meters` is what the user called one of the panels.
    let name = namespace.rsplit(':').next().unwrap_or(namespace).trim_start_matches("furarchy-").replace(['-', '_', '.'], " ");
    let mut letters = name.trim().chars();
    letters.next().map_or_else(|| "Panel".into(), |first| first.to_uppercase().chain(letters).collect())
}

/// A screen, with what Hyprland says of it.
struct On<'a> {
    screen: Screen,
    /// The names of the workspaces it shows, the special one above the other. Those
    /// have no number any more.
    shows: [&'a Value; 2],
    id: &'a Value,
}

/// One window, wherever it is. Its place is what is seen of it, and empty when that is nothing.
pub fn window(c: &Value, desk: &Desk) -> Thing {
    let id = word(&c["address"]);
    if let Some(t) = desk.things.iter().find(|t| t.sort == Sort::Window && t.id == id) {
        return t.clone();
    }
    Thing { sort: Sort::Window, id, title: word(&c["title"]), app: word(&c["class"]), place: Place::default(), screen: String::new() }
}

pub fn read(monitors: &Value, clients: &Value, layers: &Value) -> Desk {
    // One that mirrors another has nothing of its own, and stands on the same place.
    let real = monitors.as_array().into_iter().flatten().filter(|m| m["disabled"] != true && matches!(m["mirrorOf"].as_str(), None | Some("none" | "")));
    let on: Vec<On> = real.map(|m| {
        let scale = num(&m["scale"]).max(0.1);
        let (w, h) = ((num(&m["width"]) / scale).round(), (num(&m["height"]) / scale).round());
        let (w, h) = if num(&m["transform"]) as i64 % 2 == 1 { (h, w) } else { (w, h) };
        let screen = Screen { name: word(&m["name"]), place: Place { x: num(&m["x"]), y: num(&m["y"]), w, h }, scale, focused: m["focused"] == true, rate: num(&m["refreshRate"]).max(1.0) };
        On { screen, shows: [&m["specialWorkspace"]["name"], &m["activeWorkspace"]["name"]], id: &m["id"] }
    }).collect();
    let all = Place::around(on.iter().map(|o| o.screen.place));
    let clients: Vec<&Value> = clients.as_array().into_iter().flatten().filter(|c| c["mapped"] != false && c["hidden"] != true).collect();
    let mut things = vec![];
    // Hyprland draws what comes later in its lists above what comes before.
    let level = |things: &mut Vec<Thing>, n: &str, large: bool| {
        for On { screen: s, .. } in &on {
            for l in layers[&s.name]["levels"][n].as_array().into_iter().flatten().rev() {
                let name = l["namespace"].as_str().unwrap_or_default();
                let full = Place { x: num(&l["x"]), y: num(&l["y"]), w: num(&l["w"]), h: num(&l["h"]) };
                let Some(place) = full.within(&s.place).filter(|p| p.w > 4.0 && p.h > 4.0) else { continue };
                // Whether something can be seen of one that covers the screen, nobody can tell.
                let covers = place.w * place.h > s.place.w * s.place.h * 0.95;
                if covers == large && l["alpha"].as_f64() != Some(0.0) && !NOTHING.iter().any(|n| name.starts_with(n)) {
                    things.push(Thing { sort: Sort::Panel, id: word(&l["address"]), title: title(name), app: name.into(), place, screen: s.name.clone() });
                }
            }
        }
    };
    // With a window over the whole screen the shell's panels are behind it.
    let full = |c: &Value| c["fullscreen"].as_i64().unwrap_or(0);
    let filled = |shown: &Value| clients.iter().map(|c| if &c["workspace"]["name"] == shown { full(c) } else { 0 }).max().unwrap_or(0);
    level(&mut things, "3", false);
    let behind = things.len();
    level(&mut things, "2", false);
    let mut place = 0;
    things.retain(|t| {
        place += 1;
        place <= behind || !on.iter().any(|o| o.screen.name == t.screen && filled(o.shows[1]) >= 2)
    });
    for nth in 0..2 {
        for o in &on {
            if o.shows[nth].as_str().is_none_or(str::is_empty) {
                continue;
            }
            let fullest = filled(o.shows[nth]);
            let mut here: Vec<(u8, &Value)> = clients.iter().rev().filter(|c| &c["workspace"]["name"] == o.shows[nth] && (&c["monitor"] == o.id || c["monitor"].is_null())).filter_map(|c| {
                let floats = c["floating"] == true;
                match () {
                    () if full(c) > 0 => Some((2, *c)),
                    // Only what was opened above a window that fills the screen is still seen.
                    () if fullest > 0 && !(floats && c["allowedOverFullscreen"] == true) => None,
                    () if c["pinned"] == true => Some((0, *c)),
                    () if floats => Some((1, *c)),
                    () => Some((3, *c)),
                }
            }).collect();
            here.sort_by_key(|(n, _)| *n);
            for (n, c) in here {
                let whole = Place { x: num(&c["at"][0]), y: num(&c["at"][1]), w: num(&c["size"][0]), h: num(&c["size"][1]) };
                // Floating ones may reach over to the next screen.
                if let Some(place) = whole.within(if n < 2 { &all } else { &o.screen.place }) {
                    things.push(Thing { sort: Sort::Window, id: word(&c["address"]), title: word(&c["title"]), app: word(&c["class"]), place, screen: o.screen.name.clone() });
                }
            }
        }
    }
    for (n, large) in [("1", false), ("0", false), ("3", true), ("2", true), ("1", true), ("0", true)] {
        level(&mut things, n, large);
    }
    Desk { all, screens: on.into_iter().map(|o| o.screen).collect(), things }
}
