//! Films, as far as a window has to do with them. They are made elsewhere: a Pawprint
//! without a window holds the recorder, so this one may be closed at any time.

use crate::files::Files;
use image::imageops;
use paw_core::take::{self, Found};
use paw_core::{Desk, Film, What, desk, record};
use rt::{Handle, Task};
use serde_json::{Value, json};
use std::path::Path;
use std::time::Duration;

const ENDS: [&str; 5] = ["mp4", "webm", "mkv", "mov", "gif"];

pub fn is(file: &Path) -> bool {
    file.extension().and_then(|e| e.to_str()).is_some_and(|e| ENDS.iter().any(|k| e.eq_ignore_ascii_case(k)))
}

/// How it stands, and which part of the desk is in it.
fn show(f: &Film, desk: &Desk) -> Value {
    let place = match take::find(&f.what, desk) {
        Ok(Found::Place(p, _)) => p,
        Ok(Found::Window(t)) => t.place,
        // What was filmed has gone. The film is still that of its place.
        Err(_) => desk.all,
    };
    json!({
        "place": place, "whole": matches!(f.what, What::Everything | What::Screen { .. }), "ms": f.lasts().as_millis() as u64, "bytes": record::size(f),
        "paused": f.paused, "finishing": f.finishing, "done": f.done, "sound": f.sound.name(),
    })
}

/// Tells the window until there is no film any more. The place does not follow anything:
/// what is filmed does not either.
pub fn watch(task: &Task, rt: &Handle) -> Result<(), String> {
    let desk = desk::quick()?;
    let first = record::now().map(|f| show(&f, &desk)["place"].clone());
    while let Some(f) = record::now() {
        let mut now = show(&f, &desk);
        now["place"] = first.clone().unwrap_or_default();
        rt.set("film", now);
        if task.wait_cancelled(Duration::from_millis(if f.finishing { 150 } else { 500 })) {
            return Ok(());
        }
    }
    Ok(())
}

/// A film that is done, for its panel.
pub fn about(file: &Path) -> Result<Value, String> {
    let about = std::fs::metadata(file).map_err(|e| format!("{}: {e}", file.display()))?;
    let seconds = record::length(file).map(|d| d.as_secs_f64()).unwrap_or(0.0);
    let name = file.file_name().unwrap_or_default().to_string_lossy().into_owned();
    Ok(json!({ "file": file, "name": name, "bytes": about.len(), "seconds": seconds, "kind": file.extension().unwrap_or_default().to_string_lossy().to_lowercase() }))
}

/// Small pictures of it, one after the other, as they are ready.
pub fn strip(task: &Task, file: &Path, many: u32, files: &Files) -> Result<(), String> {
    let long = record::length(file)?.as_secs_f64();
    let mut all: Vec<Value> = vec![];
    for i in 0..many {
        if task.is_cancelled() {
            return Ok(());
        }
        let im = record::still(file, long * (f64::from(i) + 0.5) / f64::from(many))?;
        let k = 120.0 / f64::from(im.height().max(1));
        let small = imageops::thumbnail(&im, ((f64::from(im.width()) * k) as u32).max(1), 120);
        all.push(files.write(&small)?.into());
        task.progress(&all);
    }
    Ok(())
}
