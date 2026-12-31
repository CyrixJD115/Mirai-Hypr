//! Talking to the shell that runs.

use std::path::PathBuf;
use std::process::Command;

/// The folder it was started from.
pub fn dir() -> Result<PathBuf, String> {
    // Quickshell derives its instance ID from the path as launched.
    // Resolving symlinks here would address a different instance.
    let dir = std::path::absolute(crate::shell_dir()).map_err(|e| format!("the shell is gone: {e}"))?;
    if !dir.join("shell.qml").is_file() {
        return Err(format!("no shell.qml in {}", dir.display()));
    }
    Ok(dir)
}

/// Call a function of the shell.
pub fn tell(call: &[&str]) -> Result<(), String> {
    let out = Command::new("qs").arg("-p").arg(dir()?).args(["ipc", "call", "--"]).args(call).output().map_err(|e| format!("qs: {e}"))?;
    if out.status.success() { Ok(()) } else { Err("the shell does not answer".into()) }
}
