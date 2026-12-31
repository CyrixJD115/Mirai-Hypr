//! Films of the screen. One at a time; any other Pawprint, the island and Den
//! see it by its note in `$XDG_RUNTIME_DIR/pawprint/film.json`.

use crate::take::What;
use serde::{Deserialize, Serialize};
use std::path::PathBuf;

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Film {
    pub file: PathBuf,
    /// Milliseconds since 1970.
    pub since: u64,
    pub what: What,
    pub paused: bool,
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Sound {
    pub desktop: bool,
    pub microphone: bool,
}

impl Default for Sound {
    fn default() -> Self {
        Self { desktop: true, microphone: false }
    }
}

/// The film that is being made.
pub fn now() -> Option<Film> {
    None
}

pub fn start(_what: &What, _sound: &Sound) -> Result<Film, String> {
    Err("films cannot be made yet".into())
}

/// Ends it and says where it is.
pub fn stop() -> Result<PathBuf, String> {
    Err("nothing is being recorded".into())
}

/// Holds it, or goes on.
pub fn pause(_on: bool) -> Result<(), String> {
    Err("nothing is being recorded".into())
}
