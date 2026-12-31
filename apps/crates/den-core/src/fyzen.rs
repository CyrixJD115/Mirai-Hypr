//! Fyzen is optional. Its defaults live in Den even before it is installed.

use std::env;
use std::os::unix::fs::PermissionsExt;
use std::path::PathBuf;
use std::process::{Command, Stdio};

/// Where it is and what it calls itself, or nothing when it is not installed.
#[derive(Clone, PartialEq, Debug)]
pub struct Fyzen {
    pub path: PathBuf,
    pub title: String,
}

pub fn find() -> Option<Fyzen> {
    let path = env::var_os("PATH").unwrap_or_default();
    let local = env::var_os("HOME").map(|home| PathBuf::from(home).join(".local/bin"));
    // Never probe a program in the current folder via a relative PATH entry.
    let path = env::split_paths(&path)
        .chain(local)
        .filter(|dir| dir.is_absolute())
        .map(|dir| dir.join("fyzen-explorer"))
        .find(|file| file.metadata().is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0))?;
    let title = Command::new(&path)
        .arg("--version")
        .output()
        .ok()
        .filter(|out| out.status.success())
        .and_then(|out| String::from_utf8(out.stdout).ok())
        .map(|s| s.trim().to_owned())
        .filter(|s| s.starts_with("Fyzen Explorer ") && s.lines().count() == 1 && s.len() <= 48)
        .unwrap_or_else(|| "Fyzen Explorer installed".to_owned());
    Some(Fyzen { path, title })
}

impl Fyzen {
    /// Opens it beside whoever asks. `with` prepares the program, for a window that has surroundings of its own.
    pub fn launch(&self, args: &[&str], with: impl FnOnce(&PathBuf) -> Command) -> Result<(), String> {
        let mut child = with(&self.path).args(args).stdin(Stdio::null()).spawn().map_err(|e| format!("Could not open Fyzen Explorer. {e}"))?;
        // Reap the process without keeping Den's event loop alive until it closes.
        std::thread::spawn(move || {
            let _ = child.wait();
        });
        Ok(())
    }
}
