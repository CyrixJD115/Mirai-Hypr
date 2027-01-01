//! Long work, such as building a plugin: heard while it goes on, and ended
//! when nobody wants it any more.

use std::io::Read;
use std::os::unix::process::CommandExt;
use std::process::{Command, Stdio};
use std::sync::mpsc::{self, RecvTimeoutError};
use std::time::Duration;

/// Somebody who watches.
pub trait Ear {
    /// What it does from now on, in words for people.
    fn now(&self, _what: &str) {}
    /// A line that a program wrote.
    fn line(&self, _text: &str) {}
    /// Whether it shall end.
    fn off(&self) -> bool {
        false
    }
}

/// Nobody does.
pub struct Nobody;
impl Ear for Nobody {}

pub const STOPPED: &str = "you stopped it";

/// Whoever ends it ends everything it started.
fn end(pid: u32) {
    if let Ok(pid) = i32::try_from(pid) {
        // SAFETY: kill takes no memory; the group is the one made for this child.
        unsafe { libc::kill(-pid, libc::SIGKILL) };
    }
}

/// Run it to its end and hand on each line. Whether it went well, and all it wrote.
pub fn run(c: &mut Command, ear: &dyn Ear) -> Result<(bool, String), String> {
    let name = c.get_program().to_string_lossy().into_owned();
    // SAFETY: prctl is safe to call between fork and exec.
    unsafe {
        c.pre_exec(|| {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
            Ok(())
        });
    }
    let mut child = c.process_group(0).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().map_err(|e| format!("{name}: {e}"))?;
    let (send, hear) = mpsc::channel();
    let pipes: [Option<Box<dyn Read + Send>>; 2] = [child.stdout.take().map(|p| Box::new(p) as _), child.stderr.take().map(|p| Box::new(p) as _)];
    for mut pipe in pipes.into_iter().flatten() {
        let send = send.clone();
        std::thread::spawn(move || {
            let (mut rest, mut buf) = (vec![], [0; 4096]);
            while let Ok(n) = pipe.read(&mut buf) {
                rest.extend(&buf[..n]);
                // What counts up writes over its own line.
                while let Some(i) = rest.iter().position(|b| matches!(b, b'\n' | b'\r')) {
                    let line: Vec<u8> = rest.drain(..=i).collect();
                    let _ = send.send(String::from_utf8_lossy(&line[..i]).into_owned());
                }
                if n == 0 {
                    let _ = send.send(String::from_utf8_lossy(&rest).into_owned());
                    break;
                }
            }
        });
    }
    drop(send);
    let mut all = String::new();
    loop {
        match hear.recv_timeout(Duration::from_millis(100)) {
            Ok(line) if line.trim().is_empty() => {}
            Ok(line) => {
                ear.line(&line);
                all += &line;
                all.push('\n');
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => break,
        }
        if ear.off() {
            end(child.id());
            let _ = child.wait();
            return Err(STOPPED.into());
        }
    }
    Ok((child.wait().map_err(|e| e.to_string())?.success(), all))
}

/// How far a line says it is: `[ 45%]`, `[3/25]`, `Receiving objects:  45% (9/20)`.
pub fn share(line: &str) -> Option<f64> {
    if let Some((n, of)) = line.trim_start().strip_prefix('[').and_then(|l| l.split_once(']')).and_then(|(l, _)| l.split_once('/')) {
        let (n, of): (f64, f64) = (n.trim().parse().ok()?, of.trim().parse().ok()?);
        return (of > 0.0 && n <= of).then_some(n / of);
    }
    let before = line.split_once('%')?.0;
    let digits = before.len() - before.bytes().rev().take_while(u8::is_ascii_digit).count();
    before[digits..].parse::<f64>().ok().filter(|n| *n <= 100.0).map(|n| n / 100.0)
}

/// This program ends when the one that started it does, however that ends. False if it is gone already.
pub fn end_with_parent() -> bool {
    // SAFETY: both only ask the kernel about this process.
    unsafe {
        let parent = libc::getppid();
        libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
        libc::getppid() == parent
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;
    use std::time::Instant;

    #[derive(Default)]
    struct Notes(Mutex<Vec<String>>, bool);
    impl Ear for Notes {
        fn line(&self, text: &str) {
            self.0.lock().unwrap().push(text.into());
        }
        fn off(&self) -> bool {
            self.1 && !self.0.lock().unwrap().is_empty()
        }
    }

    #[test]
    fn hears_each_line() {
        let n = Notes::default();
        let (good, all) = run(Command::new("sh").args(["-c", "echo one; printf '10%%\\r20%%\\r\\n'; echo two >&2; printf end; exit 3"]), &n).unwrap();
        let mut got = n.0.into_inner().unwrap();
        got.sort();
        assert_eq!((good, got), (false, ["10%", "20%", "end", "one", "two"].map(str::to_owned).to_vec()));
        assert!(all.contains("two\n") && run(&mut Command::new("no-such-program"), &Nobody).is_err());
    }

    #[test]
    fn ends_with_all_it_started() {
        let (n, since) = (Notes(Mutex::default(), true), Instant::now());
        assert_eq!(run(Command::new("sh").args(["-c", "echo go; sleep 30 & sleep 30"]), &n), Err(STOPPED.into()));
        assert!(since.elapsed() < Duration::from_secs(5));
    }

    #[test]
    fn numbers_that_programs_write() {
        let near = |l: &str, n: f64| share(l).is_some_and(|s| (s - n).abs() < 1e-9);
        assert!(near("[ 45%] Building CXX object", 0.45) && near("[3/12] Linking", 0.25) && near("Receiving objects:  7% (9/120)", 0.07));
        for l in ["[1/0] x", "Building", "[a/b] x", "%", "[12/3] x", "250% more"] {
            assert_eq!(share(l), None, "{l}");
        }
    }
}
