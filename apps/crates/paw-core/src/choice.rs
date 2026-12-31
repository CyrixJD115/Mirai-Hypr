//! What the user chose for Pawprint, in Den or in its own window. It stands with
//! the rest of the desktop's settings, as `desktop:paw…` in Den's catalogue.

use crate::take::How;
use std::path::PathBuf;

#[derive(Clone, PartialEq, Debug)]
pub struct Choices {
    pub how: How,
    /// Where pictures and films are kept.
    pub folder: PathBuf,
    pub films: PathBuf,
}

impl Choices {
    pub fn read() -> Self {
        let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_default();
        Self { how: How::default(), folder: home.join("Pictures/Screenshots"), films: home.join("Videos") }
    }
}
