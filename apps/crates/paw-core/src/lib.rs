//! Pawprint without a window: what there is on the desk, pictures and films of
//! it, the words in them, and the marks that are drawn on them.

pub mod choice;
pub mod desk;
pub mod keep;
pub mod paint;
pub mod read;
pub mod record;
pub mod take;

pub use choice::Choices;
pub use desk::{Desk, Place, Sort, Thing};
pub use record::Film;
pub use take::{How, Shot, What};

use std::io::Write;
use std::process::{Command, Stdio};

pub(crate) fn run(program: &str, args: &[&str]) -> Result<Vec<u8>, String> {
    let out = Command::new(program).args(args).stdin(Stdio::null()).output().map_err(|e| format!("{program}: {e}"))?;
    if out.status.success() { Ok(out.stdout) } else { Err(String::from_utf8_lossy(&out.stderr).trim().to_owned()) }
}

pub(crate) fn feed(program: &str, args: &[&str], data: &[u8]) -> Result<Vec<u8>, String> {
    // wl-copy stays to hand the clipboard out, and would keep a pipe open.
    let out = if program == "wl-copy" { Stdio::null() } else { Stdio::piped() };
    let mut child = Command::new(program).args(args).stdin(Stdio::piped()).stdout(out).stderr(Stdio::null()).spawn().map_err(|e| format!("{program}: {e}"))?;
    child.stdin.take().ok_or("no way in")?.write_all(data).map_err(|e| e.to_string())?;
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if out.status.success() { Ok(out.stdout) } else { Err(format!("{program} did not work")) }
}
