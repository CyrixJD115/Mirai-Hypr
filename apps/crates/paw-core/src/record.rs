//! Films of the screen. One at a time; any other Pawprint, the island and Den
//! see it by its note in `$XDG_RUNTIME_DIR/pawprint/film.json`.
//!
//! A program of its own holds the recorder, so that a film goes on when the one that
//! began it is closed. It is Pawprint again, started with `record keep`. What is recorded
//! goes into pieces that can be played even when they were cut off, and becomes one file
//! of the wanted kind at the end.

mod join;
mod keeper;
mod way;

use crate::Choices;
use crate::choice::Video;
use crate::take::What;
use image::RgbaImage;
pub use keeper::keep;
use serde::{Deserialize, Serialize};
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Film {
    /// Where it will be. Until it is finished there is nothing.
    pub file: PathBuf,
    /// Milliseconds since 1970.
    pub since: u64,
    pub what: What,
    pub paused: bool,
    /// How many milliseconds it was held before, and since when it is held now.
    #[serde(default)]
    pub held: u64,
    #[serde(default)]
    pub at: u64,
    #[serde(default)]
    pub sound: Sound,
    /// It has ended and is being made into its file; this much of it is done.
    #[serde(default)]
    pub finishing: bool,
    #[serde(default)]
    pub done: f64,
    /// The program that holds the recorder.
    #[serde(default)]
    pub keeper: u32,
    #[serde(default)]
    work: PathBuf,
}

impl Film {
    /// How long it is, without the pauses.
    pub fn lasts(&self) -> Duration {
        let until = if self.paused || self.finishing { self.at } else { millis() };
        Duration::from_millis(until.saturating_sub(self.since + self.held))
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug, Serialize, Deserialize)]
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

impl Sound {
    pub fn named(name: &str) -> Option<Self> {
        let (desktop, microphone) = match name {
            "none" => (false, false),
            "desktop" => (true, false),
            "microphone" => (false, true),
            "both" => (true, true),
            _ => return None,
        };
        Some(Self { desktop, microphone })
    }

    pub fn name(self) -> &'static str {
        match (self.desktop, self.microphone) {
            (false, false) => "none",
            (true, false) => "desktop",
            (false, true) => "microphone",
            (true, true) => "both",
        }
    }
}

/// All that a film needs to know before it begins.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Order {
    pub what: What,
    pub sound: Sound,
    pub video: Video,
    /// Pictures a second, 0 for as many as the screen shows.
    pub fps: u32,
}

const BUSY: &str = "a film is being made already";

/// What the keeper says when it was asked for something, and when it has begun.
#[derive(Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
enum Said {
    Film(Box<Film>),
    File(PathBuf),
    Error(String),
}

pub(crate) fn millis() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64)
}

fn note() -> PathBuf {
    crate::runtime_dir().join("film.json")
}

fn lock_file() -> PathBuf {
    crate::runtime_dir().join("film.lock")
}

fn door() -> PathBuf {
    crate::runtime_dir().join("film.sock")
}

/// The film that is being made.
pub fn now() -> Option<Film> {
    let film = serde_json::from_slice(&std::fs::read(note()).ok()?).ok()?;
    // Its keeper holds this lock for as long as it lives, however it ends.
    if std::fs::File::open(lock_file()).is_ok_and(|f| f.try_lock_shared().is_ok()) {
        let _ = std::fs::remove_file(note());
        return None;
    }
    Some(film)
}

pub fn start(what: &What, sound: &Sound) -> Result<Film, String> {
    let c = Choices::read();
    begin(&Order { what: what.clone(), sound: *sound, video: c.video, fps: c.fps })
}

/// Pawprint itself: this program, the one beside it, or the one in PATH.
fn keeper_program() -> PathBuf {
    let here = std::env::current_exe().ok();
    let beside = here.and_then(|p| if p.file_name().is_some_and(|n| n == "pawprint") { Some(p) } else { Some(p.with_file_name("pawprint")).filter(|p| p.is_file()) });
    std::env::var_os("PAWPRINT").filter(|p| !p.is_empty()).map(PathBuf::from).or(beside).unwrap_or_else(|| "pawprint".into())
}

pub fn begin(order: &Order) -> Result<Film, String> {
    if now().is_some() {
        return Err(BUSY.into());
    }
    let mut c = Command::new(keeper_program());
    c.args(["record", "keep"]).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null());
    // SAFETY: only makes it the first of its own session, so that it does not end with this one.
    unsafe { c.pre_exec(|| { libc::setsid(); Ok(()) }) };
    let mut child = c.spawn().map_err(|e| crate::missing("pawprint", &e))?;
    let mut to = child.stdin.take().ok_or("no way in")?;
    serde_json::to_writer(&mut to, order).map_err(|e| e.to_string())?;
    drop(to);
    let mut line = String::new();
    BufReader::new(child.stdout.take().ok_or("no way out")?).read_line(&mut line).map_err(|e| e.to_string())?;
    // It is not waited for by anyone else while this program lives.
    std::thread::spawn(move || child.wait());
    match serde_json::from_str(&line) {
        Ok(Said::Film(film)) => Ok(*film),
        Ok(Said::Error(e)) => Err(e),
        _ => Err("the film did not begin".into()),
    }
}

fn ask(what: &str) -> Result<Said, String> {
    if now().is_none() {
        return Err("nothing is being recorded".into());
    }
    let gone = |e: std::io::Error| format!("the recorder does not answer: {e}");
    let mut s = UnixStream::connect(door()).map_err(gone)?;
    writeln!(s, "{what}").map_err(gone)?;
    let mut line = String::new();
    BufReader::new(s).read_line(&mut line).map_err(gone)?;
    match serde_json::from_str(&line) {
        Ok(Said::Error(e)) => Err(e),
        Ok(said) => Ok(said),
        Err(_) => Err("the recorder ended without a word".into()),
    }
}

/// Ends it and says where it is. A GIF or a film of several screens takes a while to be made;
/// `Film::done` says how far it is.
pub fn stop() -> Result<PathBuf, String> {
    end(false)
}

/// The same; `quiet` without the message on the desktop, for whoever says it himself.
pub fn end(quiet: bool) -> Result<PathBuf, String> {
    match ask(if quiet { "stop quietly" } else { "stop" })? {
        Said::File(file) => Ok(file),
        _ => Err("the film did not end".into()),
    }
}

/// Holds it, or goes on.
pub fn pause(on: bool) -> Result<(), String> {
    ask(if on { "pause" } else { "go on" }).map(|_| ())
}

/// How many bytes there are of it now.
pub fn size(film: &Film) -> u64 {
    std::fs::read_dir(&film.work).into_iter().flatten().flatten().filter_map(|e| e.metadata().ok()).map(|m| m.len()).sum()
}

/// Films whose keeper was killed, made into files after all. Says where they are.
pub fn rescue() -> Vec<PathBuf> {
    keeper::rescue()
}

/// How long a film is, as its file says.
pub fn length(file: &Path) -> Result<Duration, String> {
    let name = file.to_str().ok_or("its name cannot be read")?;
    let said = crate::run("ffprobe", &["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", "-i", name])?;
    String::from_utf8_lossy(&said).trim().parse().ok().and_then(|s| Duration::try_from_secs_f64(s).ok()).ok_or_else(|| "it is no film".into())
}

/// A part of a film, in seconds, as a new file beside it.
pub fn cut(file: &Path, from: f64, to: f64) -> Result<PathBuf, String> {
    let whole = length(file)?.as_secs_f64();
    let (from, to) = (from.clamp(0.0, whole), to.clamp(0.0, whole));
    if to - from < 0.05 {
        return Err("there would be nothing left".into());
    }
    let ending = file.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
    let kind = join::kind(&ending).ok_or_else(|| format!("films that end in .{ending} cannot be cut"))?;
    join::beside(file, "_cut", kind, Some((from, to)), &mut |_| {})
}

/// The same film as another kind, `mp4`, `webm`, `gif` or `webp`, as a new file beside it.
pub fn turn_into(file: &Path, kind: &str) -> Result<PathBuf, String> {
    turning(file, kind, &mut |_| {})
}

/// The same, and says how much of it is done, from 0 to 1.
pub fn turning(file: &Path, kind: &str, done: &mut dyn FnMut(f64)) -> Result<PathBuf, String> {
    join::beside(file, "", join::kind(kind).ok_or("a film is mp4, webm, gif or webp")?, None, done)
}

/// One picture out of a film, at so many seconds.
pub fn still(file: &Path, at: f64) -> Result<RgbaImage, String> {
    let name = file.to_str().ok_or("its name cannot be read")?;
    let png = crate::run("ffmpeg", &["-nostdin", "-v", "error", "-ss", &format!("{at:.3}"), "-i", name, "-frames:v", "1", "-f", "image2pipe", "-c:v", "png", "-"])?;
    image::load_from_memory(&png).map(|i| i.to_rgba8()).map_err(|_| "there is no picture at that moment".into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn how_long_it_is() {
        let mut f = Film { file: "/a".into(), since: 1000, what: What::Everything, paused: true, held: 500, at: 4000, sound: Sound::default(), finishing: false, done: 0.0, keeper: 1, work: PathBuf::new() };
        assert_eq!(f.lasts(), Duration::from_millis(2500));
        f.since = millis() - 10_000;
        f.paused = false;
        assert!((9400..9700).contains(&(f.lasts().as_millis() as u64)));
        // What an older or a plainer one wrote is understood too.
        let old: Film = serde_json::from_str(r#"{"file":"/a","since":5,"what":{"what":"everything"},"paused":false}"#).unwrap();
        assert_eq!((old.held, old.finishing), (0, false));
        for name in ["none", "desktop", "microphone", "both"] {
            assert_eq!(Sound::named(name).unwrap().name(), name);
        }
    }

    #[test]
    fn films_are_cut_and_turned_into_others() {
        let dir = std::env::temp_dir().join(format!("paw-cut-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let film = dir.join("it's a film.mp4");
        let made = Command::new("ffmpeg").args(["-nostdin", "-v", "error", "-f", "lavfi", "-i", "testsrc=size=160x91:rate=20:duration=3", "-f", "lavfi", "-i", "sine=duration=3", "-pix_fmt", "yuv444p"]).arg(&film).status();
        // Without ffmpeg there are no films to be cut.
        if made.is_ok_and(|s| s.success()) {
            let long = |f: &Path| length(f).unwrap().as_secs_f64();
            let part = cut(&film, 0.5, 1.5).unwrap();
            assert!(part.ends_with("it's a film_cut.mp4") && (long(&part) - 1.0).abs() < 0.15, "{}", long(&part));
            assert!(cut(&film, 0.5, 9.0).unwrap().ends_with("it's a film_cut_2.mp4"), "never over another");
            assert!(cut(&film, 5.0, 9.0).is_err());
            let mut seen = vec![];
            for kind in ["webm", "gif", "webp"] {
                let other = turning(&film, kind, &mut |d| seen.push(d)).unwrap();
                assert!(other.ends_with(format!("it's a film.{kind}")) && other.metadata().unwrap().len() > 1000);
            }
            assert!((long(&dir.join("it's a film.gif")) - 3.0).abs() < 0.2 && seen.iter().all(|d| (0.0..=1.0).contains(d)) && !seen.is_empty());
            assert_eq!(still(&film, 1.0).unwrap().dimensions(), (160, 91));
            assert!(turn_into(&film, "mp4").is_err() && turn_into(&film, "txt").is_err() && still(&dir, 0.0).is_err());
            assert_eq!(std::fs::read_dir(&dir).unwrap().count(), 6, "no halves are left");
        }
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn a_note_of_the_dead_is_not_believed() {
        let _one = crate::tests::own_runtime_dir();
        std::fs::create_dir_all(crate::runtime_dir()).unwrap();
        std::fs::write(note(), r#"{"file":"/a","since":5,"what":{"what":"everything"},"paused":false}"#).unwrap();
        let held = std::fs::File::create(lock_file()).unwrap();
        held.try_lock().unwrap();
        assert!(now().is_some());
        drop(held);
        assert!(now().is_none() && !note().exists());
        assert_eq!(stop(), Err("nothing is being recorded".into()));
    }
}
