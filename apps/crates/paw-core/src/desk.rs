//! What can be pointed at: screens, windows, and the panels of the shell.

use den_core::hypr;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::io::Read;
use std::process::{Command, Stdio};
use std::sync::mpsc::channel;
use std::time::Duration;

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

/// Without asking the shell: panels are as large as their windows.
pub fn quick() -> Result<Desk, String> {
    Ok(read(&hypr::json("monitors")?, &hypr::json("clients").unwrap_or_default(), &hypr::json("layers").unwrap_or_default()))
}

/// Hyprland answers at once. Mirai's shell, asked what is seen of its panels, takes up to a tenth of a second.
pub fn look() -> Result<Desk, String> {
    let layers = hypr::json("layers").unwrap_or_default();
    let ours = layers.to_string().contains("\"furarchy-");
    let seen = ours.then(ask_shell).flatten();
    let mut desk = read(&hypr::json("monitors")?, &hypr::json("clients").unwrap_or_default(), &layers);
    if let Some(answer) = seen {
        desk.narrow(&answer());
    }
    Ok(desk)
}

/// Begins to ask, and gives the way to the answer.
fn ask_shell() -> Option<impl FnOnce() -> Value> {
    let mut child = Command::new("qs").arg("-p").arg(den_core::shell_dir()).args(["ipc", "call", "seen", "places"]).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
    let mut out = child.stdout.take()?;
    let (tell, hear) = channel();
    std::thread::spawn(move || {
        let mut said = vec![];
        let _ = out.read_to_end(&mut said);
        let _ = tell.send(said);
    });
    Some(move || {
        let said = hear.recv_timeout(Duration::from_millis(250)).unwrap_or_default();
        let _ = child.kill();
        let _ = child.wait();
        serde_json::from_slice(&said).unwrap_or_default()
    })
}

impl Desk {
    /// A panel's layer has room for its shadow, and the island's for all it can become. The
    /// shell knows what of them is seen, and what the user called them.
    fn narrow(&mut self, seen: &Value) {
        for s in seen.as_array().into_iter().flatten() {
            let Some(i) = self.things.iter().position(|t| t.sort == Sort::Panel && s["namespace"] == t.app.as_str() && s["screen"] == t.screen.as_str()) else { continue };
            let place = Place { x: num(&s["x"]), y: num(&s["y"]), w: num(&s["width"]), h: num(&s["height"]) };
            match place.within(&self.things[i].place) {
                Some(place) => {
                    let t = &mut self.things[i];
                    t.place = place;
                    if let Some(name) = s["name"].as_str().map(str::trim).filter(|n| !n.is_empty()) {
                        t.title = name.into();
                    }
                }
                None => { self.things.remove(i); }
            }
        }
    }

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

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn monitor(id: i64, name: &str, at: [i64; 2], size: [i64; 2], scale: f64, transform: i64, shows: &str, special: &str) -> Value {
        json!({ "id": id, "name": name, "description": "Maker Model 1", "make": "Maker", "model": "Model", "serial": "1", "width": size[0], "height": size[1], "refreshRate": 143.999, "x": at[0], "y": at[1],
            "activeWorkspace": { "address": shows, "id": 1, "type": "normal", "name": shows }, "specialWorkspace": { "address": special, "type": special, "name": special }, "reserved": [0, 36, 0, 0],
            "scale": scale, "transform": transform, "focused": id == 0, "dpmsStatus": true, "vrr": false, "disabled": false, "currentFormat": "XRGB8888", "mirrorOf": "none" })
    }

    fn client(title: &str, monitor: i64, workspace: &str, at: [i64; 2], size: [i64; 2], more: Value) -> Value {
        let mut c = json!({ "address": format!("0x{title}"), "mapped": true, "hidden": false, "visible": true, "acceptsInput": true, "at": at, "size": size, "workspace": { "address": workspace, "id": 1, "type": "normal", "name": workspace },
            "floating": false, "monitor": monitor, "class": "app", "title": title, "pid": 1, "xwayland": false, "pinned": false, "fullscreen": 0, "fullscreenClient": 0, "allowedOverFullscreen": true, "grouped": [], "focusHistoryID": 0, "stableId": "18000001" });
        more.as_object().into_iter().flatten().for_each(|(k, v)| c[k] = v.clone());
        c
    }

    fn layer(namespace: &str, x: i64, y: i64, w: i64, h: i64) -> Value {
        json!({ "address": format!("0x{namespace}"), "x": x, "y": y, "w": w, "h": h, "alpha": 1, "namespace": namespace, "pid": 1 })
    }

    fn names(d: &Desk) -> Vec<&str> {
        d.things.iter().map(|t| t.title.as_str()).collect()
    }

    #[test]
    fn screens_of_every_kind() {
        let mut mirror = monitor(3, "HDMI-A-1", [0, 0], [1920, 1080], 1.0, 0, "9", "");
        mirror["mirrorOf"] = json!("0");
        let all = json!([monitor(0, "DP-1", [0, 0], [3840, 2160], 2.0, 0, "1", ""), monitor(1, "DP-2", [-1080, -200], [1920, 1080], 1.0, 1, "2", ""), monitor(2, "eDP-1", [1920, 0], [2560, 1600], 1.6, 0, "3", ""), mirror]);
        let d = read(&all, &json!([]), &json!({}));
        let places: Vec<_> = d.screens.iter().map(|s| (s.name.as_str(), s.place.x, s.place.y, s.place.w, s.place.h)).collect();
        assert_eq!(places, [("DP-1", 0.0, 0.0, 1920.0, 1080.0), ("DP-2", -1080.0, -200.0, 1080.0, 1920.0), ("eDP-1", 1920.0, 0.0, 1600.0, 1000.0)]);
        assert_eq!(d.all, Place { x: -1080.0, y: -200.0, w: 4600.0, h: 1920.0 });
        assert_eq!((d.screen().unwrap().name.as_str(), d.screens[0].rate), ("DP-1", 143.999));
        assert_eq!(read(&Value::Null, &Value::Null, &Value::Null), Desk::default());
    }

    #[test]
    fn what_is_seen_first_comes_first() {
        let one = json!([monitor(0, "DP-1", [0, 0], [1920, 1080], 1.0, 0, "1", "")]);
        let layers = json!({ "DP-1": { "levels": {
            "0": [layer("furarchy-desktop", 0, 0, 1920, 1080)], "1": [layer("conky", 10, 900, 100, 100)],
            "2": [layer("quickshell", 1919, 1079, 1, 1), layer("furarchy-panel:small-bar", 0, 0, 1920, 59), layer("furarchy-panel:dock", 0, 975, 1920, 120), layer("quickshell:overlay", 0, 0, 1920, 1080)],
            "3": [layer("furarchy-island", 580, 0, 760, 420), layer("quickshell:screenCorners", 0, 0, 20, 20), layer("furarchy-pawprint-choose", 0, 0, 1920, 1080)] } } });
        let floats = json!({ "floating": true });
        let mut windows = vec![
            client("behind", 0, "1", [100, 100], [500, 500], floats.clone()), client("tiled", 0, "1", [11, 47], [1898, 1022], json!({})), client("front", 0, "1", [200, 200], [500, 500], floats.clone()),
            client("pinned", 0, "1", [1700, 100], [500, 200], json!({ "floating": true, "pinned": true })), client("elsewhere", 0, "4", [0, 0], [9, 9], json!({})), client("in a group", 0, "1", [11, 47], [1898, 1022], json!({ "hidden": true })),
        ];
        let d = read(&one, &json!(windows), &layers);
        assert_eq!(names(&d), ["Island", "Dock", "Small bar", "pinned", "front", "behind", "tiled", "Conky", "Floating widgets", "Desktop"]);
        assert_eq!((d.at(300.0, 300.0).unwrap().title.as_str(), d.at(150.0, 150.0).unwrap().title.as_str(), d.at(3000.0, 0.0)), ("front", "behind", None));
        // Never beyond the screens.
        let place = |n: &str| d.things.iter().find(|t| t.title == n).unwrap().place;
        assert_eq!((place("pinned"), place("Dock").h), (Place { x: 1700.0, y: 100.0, w: 220.0, h: 200.0 }, 105.0));
        assert_eq!((d.panel("dock").unwrap().app.as_str(), d.panel("furarchy-island").unwrap().title.as_str(), d.panel("Nothing")), ("furarchy-panel:dock", "Island", None));

        // A window over the whole screen hides the panels and what is not above it.
        windows[1]["fullscreen"] = json!(2);
        windows[1]["at"] = json!([0, 0]);
        windows[0]["allowedOverFullscreen"] = json!(false);
        assert_eq!(names(&read(&one, &json!(windows), &layers)), ["Island", "pinned", "front", "tiled", "Conky", "Floating widgets", "Desktop"]);
        // A maximised one leaves them there.
        windows[1]["fullscreen"] = json!(1);
        assert!(names(&read(&one, &json!(windows), &layers)).contains(&"Dock"));
        // Hyprland's special workspaces have no number any more, only a name.
        let special = json!([monitor(0, "DP-1", [0, 0], [1920, 1080], 1.0, 0, "1", "special:x")]);
        windows.push(client("scratch", 0, "special:x", [50, 50], [800, 600], json!({})));
        let d = read(&special, &json!(windows), &json!({}));
        assert_eq!(names(&d)[0], "scratch");
    }

    #[test]
    fn floating_ones_reach_over_the_edge() {
        let two = json!([monitor(0, "A", [0, 0], [1000, 1000], 1.0, 0, "1", ""), monitor(1, "B", [1000, 0], [1000, 1000], 1.0, 0, "2", "")]);
        let windows = json!([client("tiled", 0, "1", [500, 0], [700, 100], json!({})), client("floats", 0, "1", [900, 0], [300, 100], json!({ "floating": true })), client("gone", 1, "2", [5000, 0], [10, 10], json!({ "floating": true }))]);
        let d = read(&two, &windows, &json!({}));
        assert_eq!(d.things.iter().map(|t| (t.title.as_str(), t.place.w)).collect::<Vec<_>>(), [("floats", 300.0), ("tiled", 500.0)]);
        let gone = window(&windows[2], &d);
        assert_eq!((gone.title.as_str(), gone.place), ("gone", Place::default()));
    }

    #[test]
    fn the_shell_knows_better_what_is_seen() {
        let one = json!([monitor(0, "DP-1", [0, 0], [1920, 1080], 1.0, 0, "1", "")]);
        let layers = json!({ "DP-1": { "levels": { "2": [layer("furarchy-panel:a", 0, 0, 1920, 59), layer("furarchy-panel:b", 0, 975, 1920, 105)], "3": [layer("furarchy-island", 580, 0, 760, 420)] } } });
        let mut d = read(&one, &json!([]), &layers);
        d.narrow(&json!([{ "namespace": "furarchy-island", "screen": "DP-1", "name": "", "x": 800, "y": 4, "width": 320, "height": 32 }, { "namespace": "furarchy-panel:a", "screen": "DP-1", "name": "My bar", "x": 0, "y": 0, "width": 1920, "height": 36 },
            { "namespace": "furarchy-panel:b", "screen": "DP-1", "name": "Dock", "x": 0, "y": 0, "width": 0, "height": 9 }, { "namespace": "furarchy-panel:a", "screen": "gone", "x": 0, "y": 0, "width": 1, "height": 1 }]));
        assert_eq!(names(&d), ["Island", "My bar"], "one that hides is not there");
        assert_eq!((d.things[0].place, d.things[1].place.h), (Place { x: 800.0, y: 4.0, w: 320.0, h: 32.0 }, 36.0));
        d.narrow(&Value::Null);
        assert_eq!(d.things.len(), 2);
    }

    #[test]
    fn names_for_people() {
        for (namespace, name) in [("furarchy-panel:side-meters", "Side meters"), ("quickshell:sidebarLeft", "Left sidebar"), ("waybar", "Waybar"), ("", "Panel"), ("a:\u{fc}ber_sicht", "\u{dc}ber sicht")] {
            assert_eq!(title(namespace), name);
        }
    }
}
