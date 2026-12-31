//! What one start of Pawprint is asked to do, by its words. Everything that needs
//! no window is done here; for the rest its program is told which one to open.

use crate::choice::{Choices, Then};
use crate::desk::{self, Place};
use crate::record::{self, Film, Sound};
use crate::take::{self, How, Shot, What};
use crate::{keep, read};
use serde_json::json;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::atomic::AtomicBool;

pub const HELP: &str = "\
pawprint: pictures and films of the screen

  pawprint                   choose an area, a window or a panel, then mark it up
  pawprint area [PLACE]      the same, or at once: \"100,40 640x480\"
  pawprint window [ADDRESS]  the active window, alone
  pawprint screen [NAME]     the screen in use
  pawprint all               every screen
  pawprint pointer           what is under the pointer
  pawprint panel NAME        a panel of the shell: Bar, Dock, Island\u{2026}
  pawprint open FILE         a picture you have; - for one that is piped in
  pawprint home              your last pictures and films, and everything it can do

  pawprint words [\u{2026}]         copy the words in an area, in one of the above, or in FILE
  pawprint codes [\u{2026}]         the same for QR and bar codes

  pawprint record [\u{2026}]        a film of an area, or of one of the above
  pawprint record stop       end it; also: pause, toggle, state
  pawprint cancel            do not take what is waited for

  --copy  --save  --edit     what becomes of a picture, instead of your choice
  --delay N                  wait N seconds
  --pointer  --border  --shadow    or --no-pointer, --no-border, --no-shadow
  --sound none|desktop|microphone|both
  --no-window                for scripts and agents: opens no window and shows no message,
                             saves unless it is only to be copied, and prints the file

  Where pictures go and how they are taken is chosen in Den, under Screenshots.
";

#[derive(Clone, PartialEq, Debug)]
pub enum Goal {
    Picture,
    Words,
    Codes,
    Film,
    /// End the film, or begin to choose one.
    Toggle,
    Stop,
    Pause,
    State,
    /// Not the picture or film that is being waited for.
    Cancel,
    Open(PathBuf),
    Home,
    Help,
    /// Hold the recorder: Pawprint starts itself with this.
    Keep,
}

#[derive(Clone, PartialEq, Debug)]
pub struct Call {
    pub goal: Goal,
    /// Nothing: it has to be chosen.
    pub what: Option<What>,
    /// A picture on the disk that words or codes are to be read from.
    pub file: Option<PathBuf>,
    pub how: How,
    pub then: Then,
    pub sound: Sound,
    /// May windows and messages be shown?
    pub window: bool,
}

/// What is left to do.
pub enum Next {
    /// Nothing. This is to be printed, if it is not empty.
    Done(String),
    /// Let something be chosen, then go on with `with` or `chosen`.
    Choose(Call),
    /// Open the editor.
    Edit(Shot),
    /// Ask what shall become of it.
    Ask(Shot),
    /// Open the editor with a file.
    Open(PathBuf),
    Home,
    /// The film has begun.
    Filming(Film),
}

/// `X,Y WxH`, as slurp and grim write it.
pub fn place(words: &str) -> Option<Place> {
    let all: Vec<f64> = words.trim().split([',', ' ', 'x']).map(str::parse).collect::<Result<_, _>>().ok()?;
    let [x, y, w, h] = all.try_into().ok()?;
    (w > 0.0 && h > 0.0 && [x, y, w, h].iter().all(|n: &f64| n.abs() < 1e6)).then_some(Place { x, y, w, h })
}

impl Call {
    pub fn read(words: &[String]) -> Result<Self, String> {
        Self::from(words, &Choices::read())
    }

    fn from(words: &[String], c: &Choices) -> Result<Self, String> {
        let mut call = Self { goal: Goal::Picture, what: None, file: None, how: c.how, then: c.then, sound: c.sound, window: true };
        let (mut plain, mut then, mut words) = (vec![], Then::default(), words.iter().map(String::as_str));
        while let Some(word) = words.next() {
            // `--delay 3` and `--delay=3`
            let (name, with) = word.split_once('=').filter(|_| word.starts_with("--")).map_or((word, None), |(n, w)| (n, Some(w)));
            match name {
                "--copy" => then.copy = true,
                "--save" => then.save = true,
                "--edit" => then.edit = true,
                "--pointer" | "--no-pointer" => call.how.pointer = name == "--pointer",
                "--border" | "--no-border" => call.how.border = name == "--border",
                "--shadow" | "--no-shadow" => call.how.shadow = name == "--shadow",
                "--no-window" => call.window = false,
                "--delay" => call.how.delay = with.or_else(|| words.next()).and_then(|d| d.parse().ok()).filter(|d| (0.0..=60.0).contains(d)).ok_or("--delay needs a number of seconds, up to 60")?,
                "--sound" => call.sound = with.or_else(|| words.next()).and_then(Sound::named).ok_or("--sound needs one of: none, desktop, microphone, both")?,
                "-h" | "--help" => return Ok(Self { goal: Goal::Help, ..call }),
                // What comes behind it is no option, whatever it looks like: a file's name.
                "--" => plain.extend(words.by_ref()),
                _ if word.starts_with('-') && word != "-" && place(word).is_none() => return Err(format!("{word} is not known. See pawprint --help")),
                _ => plain.push(word),
            }
        }
        let mut rest = &plain[..];
        if let [goal @ ("words" | "codes" | "record"), more @ ..] = rest {
            call.goal = match *goal { "words" => Goal::Words, "codes" => Goal::Codes, _ => Goal::Film };
            rest = more;
        }
        if call.goal == Goal::Film && let ["toggle", more @ ..] = rest {
            call.goal = Goal::Toggle;
            rest = more;
        }
        let (picture, film, reads) = (call.goal == Goal::Picture, call.goal == Goal::Film, matches!(call.goal, Goal::Words | Goal::Codes));
        call.what = match rest {
            [] | ["area"] => None,
            ["area", at @ ..] => Some(What::Area { place: place(&at.join(" ")).ok_or("an area is written like this: \"100,40 640x480\"")? }),
            ["window"] => Some(What::Window { id: None }),
            ["window", id] => Some(What::Window { id: Some((*id).into()) }),
            ["screen"] => Some(What::Screen { name: None }),
            ["screen", name] => Some(What::Screen { name: Some((*name).into()) }),
            ["all"] => Some(What::Everything),
            ["pointer"] => Some(What::Pointer),
            ["panel", name @ ..] if !name.is_empty() => Some(What::Panel { id: name.join(" ") }),
            ["panel"] => return Err("say which panel: Bar, Dock, Island\u{2026}".into()),
            other => {
                match other {
                    ["stop"] if film => call.goal = Goal::Stop,
                    ["pause"] if film => call.goal = Goal::Pause,
                    ["state"] if film => call.goal = Goal::State,
                    ["keep"] if film => call.goal = Goal::Keep,
                    ["open", file] if picture => call.goal = Goal::Open(file.into()),
                    ["open", file] | [file] if reads => call.file = Some(file.into()),
                    ["home"] if picture => call.goal = Goal::Home,
                    ["cancel"] if picture => call.goal = Goal::Cancel,
                    ["help"] => call.goal = Goal::Help,
                    _ => return Err(format!("\u{201C}{}\u{201D} is not known. See pawprint --help", other.join(" "))),
                }
                None
            }
        };
        if then != Then::default() || !call.window {
            call.then = then;
        }
        if !call.window {
            (call.then.edit, call.then.ask) = (false, false);
            // Something has to become of it.
            call.then.save |= !call.then.copy;
        }
        Ok(call)
    }

    /// Does what can be done now, and says what is left.
    pub fn go(self) -> Result<Next, String> {
        let done = |words: &str| Ok(Next::Done(words.into()));
        match &self.goal {
            Goal::Help => done(HELP),
            Goal::Home if self.window => Ok(Next::Home),
            Goal::Open(file) if self.window && file.as_os_str() == "-" => read_file(file).map(Next::Edit),
            Goal::Open(file) if self.window => if file.is_file() { Ok(Next::Open(file.clone())) } else { Err(format!("there is no file {}", file.display())) },
            Goal::Home | Goal::Open(_) => Err("that needs a window".into()),
            Goal::Cancel => if take::cancel() { done("") } else { Err("nothing is being waited for".into()) },
            Goal::Keep => record::keep().and_then(|()| done("")),
            Goal::State => done(&state().to_string()),
            Goal::Stop => record::end(!self.window).map(|f| Next::Done(f.display().to_string())),
            Goal::Pause => {
                let film = record::now().ok_or("nothing is being recorded")?;
                record::pause(!film.paused).and_then(|()| done(if film.paused { "goes on" } else { "paused" }))
            }
            Goal::Toggle => match record::now() {
                // Before it began the same keys call it off.
                None if take::cancel() => done(""),
                None => Self { goal: Goal::Film, ..self }.go(),
                Some(f) if f.finishing => Err("the last film is still being made".into()),
                Some(_) => Self { goal: Goal::Stop, ..self }.go(),
            },
            Goal::Words | Goal::Codes if self.file.is_some() => self.chosen(read_file(self.file.as_deref().unwrap_or(Path::new("-")))?),
            Goal::Film if self.what.is_none() && record::now().is_some() => Err("a film is being made already".into()),
            Goal::Picture | Goal::Words | Goal::Codes | Goal::Film => match self.what.clone() {
                Some(what) => self.with(what),
                None if self.window => Ok(Next::Choose(self)),
                None => Err("without a window it cannot be chosen: say area \"X,Y WxH\", window, screen, all, pointer or panel NAME".into()),
            },
        }
    }

    /// With what was chosen: waits as long as it should, and takes or films it as it is then.
    pub fn with(&self, what: What) -> Result<Next, String> {
        if !take::wait(self.how.delay, &AtomicBool::new(false)) {
            return Ok(Next::Done(String::new()));
        }
        if self.goal == Goal::Film {
            let film = record::start(&what, &self.sound)?;
            return Ok(if self.window { Next::Filming(film) } else { Next::Done(film.file.display().to_string()) });
        }
        self.chosen(take::take(&what, &How { delay: 0.0, ..self.how })?)
    }

    /// With a picture that is there already.
    pub fn chosen(&self, shot: Shot) -> Result<Next, String> {
        let found = match self.goal {
            Goal::Words => read::words(&shot.image)?,
            Goal::Codes => read::codes(&shot.image)?.join("\n"),
            _ => return self.kept(shot),
        };
        // A script gets them printed, and the clipboard only when it says so.
        if self.window || self.then.copy {
            keep::copy_words(&found)?;
        }
        if self.window {
            crate::tell("Copied", &found, None);
        }
        Ok(Next::Done(found))
    }

    fn kept(&self, shot: Shot) -> Result<Next, String> {
        if self.then.copy {
            keep::copy(&shot.image)?;
        }
        let file = if self.then.save { Some(keep::save(&shot.image, &shot.title)?) } else { None };
        if self.then.edit {
            return Ok(Next::Edit(shot));
        }
        if self.then.ask {
            return Ok(Next::Ask(shot));
        }
        let name = file.as_deref().and_then(Path::file_name).unwrap_or_default().to_string_lossy().into_owned();
        if self.window {
            let title = match (self.then.copy, &file) { (true, Some(_)) => "Copied and saved", (true, None) => "Copied", _ => "Saved" };
            crate::tell(title, &name, file.as_deref());
        }
        Ok(Next::Done(file.map(|f| f.display().to_string()).unwrap_or_default()))
    }
}

fn read_file(file: &Path) -> Result<Shot, String> {
    let image = open(file)?;
    let place = Place { x: 0.0, y: 0.0, w: f64::from(image.width()), h: f64::from(image.height()) };
    let title = file.file_stem().filter(|s| *s != "-").unwrap_or_default().to_string_lossy().into_owned();
    Ok(Shot { image, place, scale: 1.0, title })
}

/// A picture on the disk, or `-` for one that comes in.
pub fn open(file: &Path) -> Result<image::RgbaImage, String> {
    let bad = |e: String| format!("{}: {e}", file.display());
    if file.as_os_str() == "-" {
        let mut all = vec![];
        std::io::stdin().read_to_end(&mut all).map_err(|e| e.to_string())?;
        return image::load_from_memory(&all).map(|i| i.to_rgba8()).map_err(|_| "what came in is no picture".into());
    }
    // By what is in it: the ending may say something else.
    image::ImageReader::open(file).and_then(|r| r.with_guessed_format()).map_err(|e| bad(e.to_string()))?.decode().map(|i| i.to_rgba8()).map_err(|e| bad(e.to_string()))
}

/// The film for scripts and agents.
fn state() -> serde_json::Value {
    match record::now() {
        None => json!({ "recording": false }),
        Some(f) => json!({ "recording": !f.finishing, "finishing": f.finishing, "done": f.done, "paused": f.paused, "seconds": f.lasts().as_secs_f64(), "bytes": record::size(&f), "file": f.file, "what": f.what, "sound": f.sound.name() }),
    }
}

/// Everything that can be pointed at, for scripts and agents.
pub fn things() -> Result<serde_json::Value, String> {
    serde_json::to_value(desk::look()?).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(words: &[&str]) -> Result<Call, String> {
        let words: Vec<String> = words.iter().map(|w| (*w).to_owned()).collect();
        Call::from(&words, &Choices::default())
    }

    #[test]
    fn what_worked_before_still_works() {
        let edit = Then { edit: true, ..Then::default() };
        for (words, goal, what) in [
            (&[][..], Goal::Picture, None), (&["area"], Goal::Picture, None), (&["window"], Goal::Picture, Some(What::Window { id: None })),
            (&["screen"], Goal::Picture, Some(What::Screen { name: None })), (&["open", "/a b.png"], Goal::Open("/a b.png".into()), None), (&["words"], Goal::Words, None),
        ] {
            let c = read(words).unwrap();
            assert_eq!((c.goal, c.what, c.then, c.window), (goal, what, edit, true), "{words:?}");
        }
    }

    #[test]
    fn everything_else() {
        let c = read(&["record", "area", "-1920,30 640x480", "--sound=both", "--delay", "3"]).unwrap();
        assert_eq!((c.goal, c.what, c.sound.name(), c.how.delay), (Goal::Film, Some(What::Area { place: Place { x: -1920.0, y: 30.0, w: 640.0, h: 480.0 } }), "both", 3.0));
        assert_eq!(read(&["record", "toggle", "screen", "DP-1"]).unwrap().what, Some(What::Screen { name: Some("DP-1".into()) }));
        assert_eq!(read(&["record", "toggle"]).unwrap().goal, Goal::Toggle);
        assert_eq!(read(&["record", "stop"]).unwrap().goal, Goal::Stop);
        assert_eq!(read(&["panel", "Left", "sidebar"]).unwrap().what, Some(What::Panel { id: "Left sidebar".into() }));
        assert_eq!(read(&["words", "--", "--a.png"]).unwrap().file, Some("--a.png".into()));
        assert_eq!((read(&["words", "-"]).unwrap().file, read(&["open", "-"]).unwrap().goal), (Some("-".into()), Goal::Open("-".into())));
        let c = read(&["window", "0x5", "--copy", "--save", "--no-border", "--shadow", "--pointer"]).unwrap();
        assert!(c.then.copy && c.then.save && !c.then.edit && !c.how.border && c.how.shadow && c.how.pointer);
        for (words, copy, save) in [(&["all", "--no-window"][..], false, true), (&["all", "--no-window", "--copy"], true, false), (&["all", "--no-window", "--edit"], false, true)] {
            let c = read(words).unwrap();
            assert_eq!(c.then, Then { copy, save, edit: false, ask: false });
        }
        for bad in [&["stop"][..], &["--nope"], &["record", "open", "x"], &["area", "5x5"], &["area", "1,1 0x5"], &["panel"], &["--delay"], &["--delay", "900"], &["--sound", "loud"], &["window", "a", "b"], &["record", "keep", "x"]] {
            assert!(read(bad).is_err(), "{bad:?}");
        }
        assert_eq!(read(&["window", "--help"]).unwrap().goal, Goal::Help);
        assert!(matches!(read(&["--no-window"]).unwrap().go(), Err(e) if e.contains("without a window")));
        assert!(matches!(read(&["open", "/nowhere.png"]).unwrap().go(), Err(e) if e.contains("no file")));
        assert!(matches!(read(&[]).unwrap().go(), Ok(Next::Choose(_))));
    }
}
