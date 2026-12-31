//! What a window needs to draw itself like the desktop, for the QML pieces in
//! `apps/mirai/qml`: `Look.qml` reads this as the state `look`.

use crate::settings::Store;
use crate::{packs, theme, tuner};
use serde_json::{Value, json};

/// The active theme's colours, and the desktop's own choices of style, light
/// and motion. A pack has no say in the latter.
pub fn of(store: &Store) -> Value {
    let pack = packs::resolve(&theme::folders(), &store.look().theme);
    let colors = pack.as_ref().map(|p| theme::Palette::from_colors(&p.colors)).unwrap_or_default();
    let live = tuner::levels();
    let fps = tuner::app_fps(store, &live);
    // In the order Home shows them.
    let bits = ["accent", "blue", "magenta", "red", "orange", "yellow", "green", "foreground", "dark_foreground", "muted"];
    let bits: Vec<&String> = pack.iter().flat_map(|p| bits.iter().filter_map(|b| p.colors.get(*b))).collect();
    let speed = store.get("desktop:motionSpeed").as_f64().unwrap_or(1.0).clamp(0.25, 3.0);
    let mut look = store.style();
    look["duration"] = json!(look["duration"].as_f64().unwrap_or(520.0) / speed);
    for (k, v) in [
        ("colors", json!(colors)), ("theme", json!(pack.as_ref().map_or("", |p| p.title.as_str()))), ("logo", json!(pack.as_ref().map_or("", |p| p.logo.as_str()))), ("bits", json!(bits)),
        ("motion", json!(store.get("desktop:motion") != false && fps > 0.0)), ("fps", json!(fps)), ("every", json!(f64::from(fps) >= live.hz())), ("speed", json!(speed)),
        // The user's strengths alone: the light of icons has a share of its own, `icon`.
        ("ownLine", store.get("desktop:holoLine")), ("ownGlow", store.get("desktop:holoGlow")),
    ] {
        look.insert(k.into(), v);
    }
    look.into()
}
