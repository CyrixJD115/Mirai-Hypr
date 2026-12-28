//! Copies codes marked as sensitive, so clipboard histories skip them, and
//! takes them back later unless something else was copied since.

use std::io::Write;
use std::process::{Command, Stdio};

pub fn copy_secret(text: &str) -> Result<(), String> {
    let fail = |e: std::io::Error| format!("can't copy: {e} (is wl-clipboard installed?)");
    let mut child = Command::new("wl-copy")
        .args(["--sensitive", "--type", "text/plain"])
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(fail)?;
    child.stdin.take().expect("piped").write_all(text.as_bytes()).map_err(fail)?;
    if child.wait().map_err(fail)?.success() { Ok(()) } else { Err("can't copy to the clipboard".into()) }
}

pub fn clear_if_still(text: &str) {
    let now = Command::new("wl-paste").args(["--no-newline"]).stderr(Stdio::null()).output();
    if now.is_ok_and(|o| o.stdout == text.as_bytes()) {
        let _ = Command::new("wl-copy").arg("--clear").status();
    }
}
