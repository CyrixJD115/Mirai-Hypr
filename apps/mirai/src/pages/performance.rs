//! Performance. Still to be made: the old Den has it.

use super::{Later, Pages};
use crate::Shared;
use rt::App;
use std::sync::Arc;

pub fn add(app: App, _s: &Shared, all: &mut Pages) -> App {
    all.push(("Performance", Arc::new(Later)));
    app
}
