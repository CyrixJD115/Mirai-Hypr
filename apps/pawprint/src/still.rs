//! All screens as they stood when Pawprint was started. Menus that were open stay
//! in it, and the window to choose with cannot get into it.

use image::RgbaImage;
use paw_core::desk::{self, Desk, Place};
use paw_core::take;
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Condvar, Mutex, PoisonError};

pub struct Still {
    pub desk: Desk,
    parts: Vec<(Place, RgbaImage)>,
    /// The place around the pointer, with it.
    pointer: Option<(Place, RgbaImage)>,
}

/// On the disk, for the window. The pixels follow.
pub struct Files {
    pub desk: Desk,
    screens: Vec<PathBuf>,
    pointer: Option<(Place, PathBuf)>,
    /// So that what is under it is lit before it moves.
    at: Option<(f64, f64)>,
}

fn grim(args: &[&str], file: &Path) -> Result<Child, String> {
    Command::new("grim").args(args).args(["-t", "ppm"]).arg(file).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::piped()).spawn().map_err(|e| format!("grim: {e}"))
}

fn done(child: Child) -> Result<(), String> {
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if out.status.success() { Ok(()) } else { Err(format!("grim: {}", String::from_utf8_lossy(&out.stderr).trim())) }
}

/// The screens and what is on them, before there is a picture. How much of its panels
/// is really seen the shell says a little later: see `Files::narrow`.
pub fn look() -> Result<Files, String> {
    let desk = desk::quick()?;
    if desk.screens.is_empty() { Err("there is no screen".into()) } else { Ok(Files { desk, screens: vec![], pointer: None, at: None }) }
}

/// All screens in one moment, into files that the window can show.
pub fn freeze(dir: &Path, Files { desk, .. }: Files) -> Result<Files, String> {
    let mut children = vec![];
    let mut screens = vec![];
    for (i, s) in desk.screens.iter().enumerate() {
        let file = dir.join(format!("screen-{i}.ppm"));
        children.push(grim(&["-o", &s.name], &file)?);
        screens.push(file);
    }
    // Small enough to cost nothing, so that it can still be switched on.
    let at = den_core::hypr::json("cursorpos").unwrap_or_default();
    let at = at["x"].as_f64().zip(at["y"].as_f64());
    let around = at.and_then(|(x, y)| {
        let on = desk.screens.iter().find(|s| s.place.has(x, y))?;
        Place { x: x.round() - 64.0, y: y.round() - 64.0, w: 128.0, h: 128.0 }.within(&on.place)
    });
    let mut pointer = None;
    if let Some(p) = around {
        let file = dir.join("pointer.ppm");
        if grim(&["-c", "-g", &format!("{},{} {}x{}", p.x, p.y, p.w, p.h)], &file).and_then(done).is_ok() {
            pointer = Some((p, file));
        }
    }
    children.into_iter().try_for_each(done)?;
    Ok(Files { desk, screens, pointer, at })
}

impl Files {
    pub fn narrow(&mut self, desk: Desk) {
        self.desk.things = desk.things;
    }

    /// For the window.
    pub fn show(&self) -> Value {
        let screens: Vec<Value> = self.desk.screens.iter().enumerate().map(|(i, s)| {
            json!({ "name": s.name, "x": s.place.x, "y": s.place.y, "w": s.place.w, "h": s.place.h, "scale": s.scale, "focused": s.focused, "file": self.screens.get(i) })
        }).collect();
        let pointer = self.pointer.as_ref().map(|(p, file)| json!({ "x": p.x, "y": p.y, "w": p.w, "h": p.h, "file": file }));
        json!({ "all": self.desk.all, "screens": screens, "things": self.desk.things, "pointer": pointer, "at": self.at })
    }

    pub fn load(self) -> Result<Still, String> {
        let read = |f: &Path| take::ppm(&std::fs::read(f).map_err(|e| format!("{}: {e}", f.display()))?).ok_or_else(|| "grim gave no picture".to_owned());
        let parts = std::thread::scope(|t| {
            let all: Vec<_> = self.screens.iter().map(|f| t.spawn(move || read(f))).collect();
            all.into_iter().map(|a| a.join().map_err(|_| "the picture broke".to_owned())?).collect::<Result<Vec<_>, String>>()
        })?;
        let pointer = self.pointer.as_ref().and_then(|(p, f)| Some((*p, read(f).ok()?)));
        Ok(Still { parts: self.desk.screens.iter().map(|s| s.place).zip(parts).collect(), pointer, desk: self.desk })
    }
}

impl Still {
    /// A place out of it, and how many pixels are one unit of the desk.
    pub fn cut(&self, place: Place, pointer: bool) -> Result<(RgbaImage, f64), String> {
        let (mut im, scale) = take::cut(&self.parts, place)?;
        if pointer && let Some((p, with)) = &self.pointer {
            let seen = self.parts.iter().filter_map(|(s, _)| s.within(&place)).fold(None, |all: Option<Place>, p| Some(all.map_or(p, |a| Place::around([a, p])))).unwrap_or(place);
            let (w, h) = ((p.w * scale).round() as u32, (p.h * scale).round() as u32);
            let with = if with.dimensions() == (w, h) { with.clone() } else { image::imageops::resize(with, w, h, image::imageops::FilterType::CatmullRom) };
            image::imageops::replace(&mut im, &with, ((p.x - seen.x) * scale).round() as i64, ((p.y - seen.y) * scale).round() as i64);
        }
        Ok((im, scale))
    }

    /// Does something lie above this window? What is on top comes first.
    pub fn covered(&self, id: &str) -> bool {
        let Some(at) = self.desk.things.iter().position(|t| t.id == id) else { return false };
        let place = self.desk.things[at].place;
        self.desk.things[..at].iter().any(|t| t.place.within(&place).is_some())
    }

    /// The colour at a place of the desk.
    pub fn color(&self, x: f64, y: f64) -> Option<[u8; 3]> {
        let (p, im) = self.parts.iter().find(|(p, _)| p.has(x, y))?;
        let k = f64::from(im.width()) / p.w.max(1.0);
        Some(paw_core::paint::pixel(im, ((x - p.x) * k) as u32, ((y - p.y) * k) as u32))
    }
}

/// Comes a moment after the window. Who needs it waits.
#[derive(Default)]
pub struct Later {
    is: Mutex<Option<Result<Arc<Still>, String>>>,
    there: Condvar,
}

impl Later {
    pub fn put(&self, still: Result<Still, String>) {
        *self.is.lock().unwrap_or_else(PoisonError::into_inner) = Some(still.map(Arc::new));
        self.there.notify_all();
    }
    pub fn get(&self) -> Result<Arc<Still>, String> {
        let is = self.is.lock().unwrap_or_else(PoisonError::into_inner);
        let is = self.there.wait_while(is, |s| s.is_none()).unwrap_or_else(PoisonError::into_inner);
        is.clone().expect("waited for")
    }
}
