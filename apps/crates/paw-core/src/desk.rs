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
    pub title: String,
    /// The class of a window, the namespace of a layer.
    pub app: String,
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

pub fn look() -> Result<Desk, String> {
    Ok(read(&hypr::json("monitors")?, &hypr::json("clients").unwrap_or_default(), &hypr::json("layers").unwrap_or_default()))
}

pub fn read(monitors: &Value, clients: &Value, _layers: &Value) -> Desk {
    let monitors: Vec<&Value> = monitors.as_array().into_iter().flatten().collect();
    let shown: Vec<&Value> = monitors.iter().map(|m| &m["activeWorkspace"]["id"]).collect();
    let screens: Vec<Screen> = monitors.iter().map(|m| {
        let scale = num(&m["scale"]).max(0.1);
        let (w, h) = (num(&m["width"]) / scale, num(&m["height"]) / scale);
        let (w, h) = if num(&m["transform"]) as i64 % 2 == 1 { (h, w) } else { (w, h) };
        Screen { name: m["name"].as_str().unwrap_or_default().into(), place: Place { x: num(&m["x"]), y: num(&m["y"]), w, h }, scale, focused: m["focused"] == true }
    }).collect();
    let mut windows: Vec<&Value> = clients.as_array().into_iter().flatten().filter(|c| shown.contains(&&c["workspace"]["id"]) && c["hidden"] != true && c["mapped"] != false).collect();
    // Floating ones are above, and of those the one used last.
    windows.sort_by_key(|c| (c["floating"] != true, c["focusHistoryID"].as_i64().unwrap_or(i64::MAX)));
    let things = windows.iter().map(|c| Thing {
        sort: Sort::Window,
        id: c["address"].as_str().unwrap_or_default().into(),
        title: c["title"].as_str().unwrap_or_default().into(),
        app: c["class"].as_str().unwrap_or_default().into(),
        place: Place { x: num(&c["at"][0]), y: num(&c["at"][1]), w: num(&c["size"][0]), h: num(&c["size"][1]) },
        screen: monitors.iter().find(|m| m["id"] == c["monitor"]).and_then(|m| m["name"].as_str()).unwrap_or_default().into(),
    }).collect();
    Desk { all: Place::around(screens.iter().map(|s| s.place)), screens, things }
}
