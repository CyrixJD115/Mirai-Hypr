//! Pictures of the screen.

use crate::desk::{self, Place};
use image::RgbaImage;
use serde::{Deserialize, Serialize};

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(tag = "what", rename_all = "lowercase")]
pub enum What {
    /// All screens as they stand beside each other.
    Everything,
    /// By its name; without one the screen in use.
    Screen { name: Option<String> },
    /// By its address; without one the active window.
    Window { id: Option<String> },
    /// Whatever is under the pointer.
    Pointer,
    Panel { id: String },
    Area { place: Place },
}

#[derive(Clone, Copy, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct How {
    pub pointer: bool,
    /// Of a window alone: with the border Hyprland draws, and with room and a shadow around it.
    pub border: bool,
    pub shadow: bool,
    /// Seconds to wait before.
    pub delay: f64,
}

impl Default for How {
    fn default() -> Self {
        Self { pointer: false, border: true, shadow: false, delay: 0.0 }
    }
}

#[derive(Clone)]
pub struct Shot {
    pub image: RgbaImage,
    pub place: Place,
    /// Pixels of the picture for one unit of the desk.
    pub scale: f64,
    /// For the name of the file: the window's program, or the screen.
    pub title: String,
}

fn grim(args: &[&str]) -> Result<RgbaImage, String> {
    let png = crate::run("grim", &[args, &["-t", "png", "-l", "1", "-"]].concat())?;
    image::load_from_memory(&png).map(|i| i.to_rgba8()).map_err(|e| e.to_string())
}

pub fn take(what: &What, how: &How) -> Result<Shot, String> {
    if how.delay > 0.0 {
        std::thread::sleep(std::time::Duration::from_secs_f64(how.delay.min(60.0)));
    }
    let desk = desk::look()?;
    let pointer: &[&str] = if how.pointer { &["-c"] } else { &[] };
    let part = |p: Place, title: String| {
        let place = format!("{},{} {}x{}", p.x.round(), p.y.round(), p.w.round().max(1.0), p.h.round().max(1.0));
        let image = grim(&[pointer, &["-g", &place]].concat())?;
        Ok(Shot { scale: f64::from(image.width()) / p.w.max(1.0), image, place: p, title })
    };
    match what {
        What::Everything => {
            let image = grim(pointer)?;
            Ok(Shot { scale: f64::from(image.width()) / desk.all.w.max(1.0), image, place: desk.all, title: "Desk".into() })
        }
        What::Screen { name } => {
            let s = desk.screens.iter().find(|s| name.as_ref().map_or(s.focused, |n| *n == s.name)).ok_or("there is no such screen")?;
            let image = grim(&[pointer, &["-o", &s.name]].concat())?;
            Ok(Shot { image, place: s.place, scale: s.scale, title: s.name.clone() })
        }
        What::Window { id } => {
            let id = match id {
                Some(id) => id.clone(),
                None => den_core::hypr::json("activewindow")?["address"].as_str().ok_or("there is no window")?.to_owned(),
            };
            let t = desk.things.iter().find(|t| t.id == id).ok_or("that window is not there any more")?;
            part(t.place, t.app.clone())
        }
        What::Panel { id } => {
            let t = desk.things.iter().find(|t| t.id == *id).ok_or("that panel is not there any more")?;
            part(t.place, t.app.clone())
        }
        What::Pointer => {
            let at = den_core::hypr::json("cursorpos")?;
            let (x, y) = (at["x"].as_f64().unwrap_or(0.0), at["y"].as_f64().unwrap_or(0.0));
            let t = desk.things.iter().find(|t| x >= t.place.x && y >= t.place.y && x < t.place.x + t.place.w && y < t.place.y + t.place.h).ok_or("there is nothing under the pointer")?;
            part(t.place, t.app.clone())
        }
        What::Area { place } => part(*place, "Area".into()),
    }
}
