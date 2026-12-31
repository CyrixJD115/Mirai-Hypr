//! Pawprint without a window: what there is on the desk, pictures and films of
//! it, the words in them, and the marks that are drawn on them.

pub mod call;
pub mod choice;
pub mod desk;
pub mod dress;
pub mod keep;
pub mod paint;
pub mod read;
pub mod record;
pub mod take;

pub use call::{Call, Goal, Next};
pub use choice::{Choices, Then};
pub use desk::{Desk, Place, Sort, Thing};
pub use record::Film;
pub use take::{How, Shot, What};

use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

/// `$XDG_RUNTIME_DIR/pawprint`, for what is only true now.
pub fn runtime_dir() -> PathBuf {
    let base = std::env::var_os("XDG_RUNTIME_DIR").filter(|v| !v.is_empty()).map_or_else(std::env::temp_dir, PathBuf::from);
    base.join("pawprint")
}

fn missing(program: &str, e: &std::io::Error) -> String {
    if e.kind() == std::io::ErrorKind::NotFound { format!("{program} is not installed") } else { format!("{program}: {e}") }
}

pub(crate) fn run(program: &str, args: &[&str]) -> Result<Vec<u8>, String> {
    let out = Command::new(program).args(args).stdin(Stdio::null()).output().map_err(|e| missing(program, &e))?;
    if out.status.success() { Ok(out.stdout) } else { Err(String::from_utf8_lossy(&out.stderr).trim().to_owned()) }
}

pub(crate) fn feed(program: &str, args: &[&str], data: &[u8]) -> Result<Vec<u8>, String> {
    // wl-copy stays to hand the clipboard out, and would keep a pipe open.
    let out = if program == "wl-copy" { Stdio::null() } else { Stdio::piped() };
    let mut child = Command::new(program).args(args).stdin(Stdio::piped()).stdout(out).stderr(Stdio::null()).spawn().map_err(|e| missing(program, &e))?;
    let mut to = child.stdin.take().ok_or("no way in")?;
    // Beside us: a program that answers before it has read everything would wait for us forever.
    let out = std::thread::scope(|t| {
        t.spawn(move || to.write_all(data));
        child.wait_with_output()
    }).map_err(|e| e.to_string())?;
    if out.status.success() { Ok(out.stdout) } else { Err(format!("{program} did not work")) }
}

/// A message on the desktop, with the picture it is about.
pub fn tell(title: &str, words: &str, picture: Option<&Path>) {
    let mut c = Command::new("notify-send");
    c.args(["-a", "Pawprint"]);
    if let Some(p) = picture {
        c.arg("-h").arg(format!("string:image-path:{}", p.display()));
    }
    // The words of a whole screen are too many, and angle brackets would be read as marks.
    let words = if words.chars().count() > 400 { words.chars().take(400).chain(std::iter::once('\u{2026}')).collect() } else { words.to_owned() };
    let words = words.replace('&', "&amp;").replace('<', "&lt;");
    let _ = c.args(["--", title, &words]).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status();
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;
    use std::sync::{Mutex, MutexGuard, PoisonError};

    static ONE: Mutex<()> = Mutex::new(());

    /// A folder for what is only there once, which goes with the test. Only one of these runs at a time.
    pub struct Own(PathBuf, #[allow(dead_code)] MutexGuard<'static, ()>);

    impl Drop for Own {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    pub fn own_runtime_dir() -> Own {
        let one = ONE.lock().unwrap_or_else(PoisonError::into_inner);
        let dir = std::env::temp_dir().join(format!("paw-core-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        // SAFETY: always to the same folder, and only under this lock.
        unsafe { std::env::set_var("XDG_RUNTIME_DIR", &dir) };
        Own(dir, one)
    }
}
