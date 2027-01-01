//! A film from its beginning to its file, with stand-ins for Hyprland, the recorder and
//! ffmpeg. This program is Pawprint too: it starts itself as the one who holds the recorder.

use paw_core::choice::Video;
use paw_core::record::{self, Order, Sound};
use paw_core::{Place, What};
use std::io::{Read, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::UnixListener;
use std::path::Path;
use std::time::{Duration, Instant};

const RECORDER: &str = r#"
echo "$*" >> "$AT/recorder"
while [ $# -gt 0 ]; do case $1 in -f) file=$2;; -c) codec=$2;; esac; shift; done
case $codec in *_vaapi) echo "Failed to create hw encoding device: Invalid argument" >&2; exit 1;; esac
trap 'exit 0' INT
echo pictures > "$file"
while [ ! -e "$AT/break" ]; do sleep .05; done
echo "Failed to write the frame" >&2; exit 1
"#;

/// What goes in comes out, with a note of what was wanted.
const FFMPEG: &str = r#"
echo "$*" >> "$AT/ffmpeg"
[ -e "$AT/spoil" ] && { echo "no room left" >&2; exit 1; }
for last; do :; done
echo "out_time_us=500000"
echo film > "$last"
"#;

fn tool(at: &Path, name: &str, does: &str) {
    let file = at.join("bin").join(name);
    std::fs::write(&file, format!("#!/bin/sh\n{does}\n")).unwrap();
    std::fs::set_permissions(&file, PermissionsExt::from_mode(0o755)).unwrap();
}

/// Two screens beside each other, the right one at one and a half times the size.
fn hyprland(run: &Path) {
    let dir = run.join("hypr/test");
    std::fs::create_dir_all(&dir).unwrap();
    let l = UnixListener::bind(dir.join(".socket.sock")).unwrap();
    std::thread::spawn(move || {
        for mut s in l.incoming().flatten() {
            let mut said = [0; 256];
            let n = s.read(&mut said).unwrap_or(0);
            let screen = |id, name, x, w, h, scale| format!(r#"{{"id":{id},"name":"{name}","x":{x},"y":0,"width":{w},"height":{h},"scale":{scale},"transform":0,"refreshRate":59.95,"focused":true,"activeWorkspace":{{"name":"1"}},"specialWorkspace":{{"name":""}},"mirrorOf":"none"}}"#);
            let answer = if said[..n].starts_with(b"j/monitors") { format!("[{},{}]", screen(0, "A", 0, 1920, 1080, 1.0), screen(1, "B", 1920, 2880, 1620, 1.5)) } else { "[]".into() };
            let _ = s.write_all(answer.as_bytes());
        }
    });
}

fn until(what: &str, is: impl Fn() -> bool) {
    let end = Instant::now() + Duration::from_secs(20);
    while !is() {
        assert!(Instant::now() < end, "{what}");
        std::thread::sleep(Duration::from_millis(20));
    }
}

fn main() {
    let words: Vec<String> = std::env::args().skip(1).collect();
    if words == ["record", "keep"] {
        record::keep().unwrap();
        return;
    }
    // `cargo test NAME` asks every test program.
    if words.iter().any(|w| !w.starts_with('-') && !"film".contains(w.as_str())) || words.iter().any(|w| w == "--list") {
        return;
    }
    let at = std::env::temp_dir().join(format!("paw-film-{}", std::process::id()));
    std::fs::create_dir_all(at.join("bin")).unwrap();
    std::fs::create_dir_all(at.join("run")).unwrap();
    let path = format!("{}:{}", at.join("bin").display(), std::env::var("PATH").unwrap());
    let set = |k: &str, v: &Path| {
        // SAFETY: nothing else runs yet.
        unsafe { std::env::set_var(k, v) };
    };
    set("AT", &at);
    set("PATH", Path::new(&path));
    set("XDG_RUNTIME_DIR", &at.join("run"));
    set("HYPRLAND_INSTANCE_SIGNATURE", Path::new("test"));
    set("PAWPRINT", &std::env::current_exe().unwrap());
    for (k, v) in [("HOME", "home"), ("XDG_CONFIG_HOME", "home/.config"), ("XDG_CACHE_HOME", "home/.cache"), ("XDG_STATE_HOME", "home/.local/state")] {
        set(k, &at.join(v));
    }
    tool(&at, "wf-recorder", RECORDER);
    tool(&at, "ffmpeg", FFMPEG);
    tool(&at, "ffprobe", "echo 30");
    tool(&at, "notify-send", r#"echo "$*" >> "$AT/told""#);
    tool(&at, "pactl", r#"case $1 in get-default-sink) echo out;; *) echo "$MIC";; esac"#);
    hyprland(&at.join("run"));
    let read = |name: &str| std::fs::read_to_string(at.join(name)).unwrap_or_default();
    let forget = |name: &str| { let _ = std::fs::remove_file(at.join(name)); };
    let quiet = Sound { desktop: false, microphone: false };
    let area = |x: f64, w: f64| Order { what: What::Area { place: Place { x, y: 100.0, w, h: 301.0 } }, sound: quiet, video: Video::Mp4, fps: 30 };

    // One film at a time, by the way that works, in even sizes.
    let film = record::begin(&area(10.0, 401.0)).unwrap();
    assert!(film.file.starts_with(at.join("home/Videos")) && !film.file.exists());
    assert!(record::begin(&area(10.0, 401.0)).unwrap_err().contains("already"));
    let asked = read("recorder");
    let last = asked.lines().last().unwrap();
    assert!(last.contains("-g 10,100 400x300") && last.contains("-r 30") && last.contains("libx264"), "{asked}");
    assert!(record::size(&film) > 0);

    // Held, it is no longer; and after that it has two parts.
    record::pause(true).unwrap();
    let held = record::now().unwrap();
    let long = held.lasts();
    std::thread::sleep(Duration::from_millis(300));
    assert!(held.paused && record::now().unwrap().lasts() == long);
    record::pause(false).unwrap();
    assert!(record::now().unwrap().held >= 300);
    let file = record::end(true).unwrap();
    assert_eq!((file == film.file, std::fs::read_to_string(&file).unwrap().as_str()), (true, "film\n"));
    assert!(read("ffmpeg").contains("-f concat -safe 0") && read("ffmpeg").contains("-c:v copy"), "{}", read("ffmpeg"));
    assert!(record::now().is_none() && read("told").is_empty(), "who ends it quietly says it himself");
    assert_eq!(std::fs::read_dir(at.join("home/.cache/pawprint")).unwrap().flatten().filter(|e| e.file_name().to_string_lossy().starts_with("film-")).count(), 0);

    // Over two screens: two recorders, one film. The name is not taken twice.
    forget("recorder");
    forget("ffmpeg");
    record::begin(&area(1900.0, 100.0)).unwrap();
    let asked = read("recorder");
    assert!(asked.contains("-o A -g 1900,100 20x300") && asked.contains("-o B -g 1920,100 80x300"), "{asked}");
    let other = record::stop().unwrap();
    assert!(other != file && read("ffmpeg").contains("overlay=") && read("ffmpeg").contains("libx264"), "{}", read("ffmpeg"));
    until("it is said", || read("told").contains("Film saved"));

    // A GIF chooses its colours first, and has no sound.
    forget("ffmpeg");
    forget("recorder");
    record::begin(&Order { video: Video::Gif, sound: Sound { desktop: true, microphone: true }, ..area(10.0, 401.0) }).unwrap();
    assert!(record::end(true).unwrap().extension().unwrap() == "gif");
    let made = read("ffmpeg");
    assert!(made.contains("palettegen") && made.contains("paletteuse") && !read("recorder").contains("--audio"), "{made}");

    // Sound, and the microphone that is not there.
    let loud = |microphone| Order { sound: Sound { desktop: true, microphone }, ..area(10.0, 401.0) };
    assert!(record::begin(&loud(true)).unwrap_err().contains("no microphone"));
    forget("recorder");
    record::begin(&loud(false)).unwrap();
    assert!(read("recorder").contains("--audio=out.monitor"));

    // It breaks: that is said, and what there is becomes a film.
    forget("told");
    std::fs::write(at.join("break"), "").unwrap();
    until("the film ends", || record::now().is_none());
    until("that is said", || read("told").contains("ended by itself"));
    assert!(read("told").contains("Failed to write the frame") && read("told").contains(".mp4"), "{}", read("told"));
    forget("break");

    // Nothing can be made of it: it is kept as it was recorded.
    let film = record::begin(&area(10.0, 401.0)).unwrap();
    std::fs::write(at.join("spoil"), "").unwrap();
    let work = std::fs::read_dir(at.join("home/.cache/pawprint")).unwrap().flatten().find(|e| e.file_name().to_string_lossy().starts_with("film-")).unwrap().path();
    std::fs::write(work.join("0-0.mkv"), vec![7; 9000]).unwrap();
    let kept = record::end(true).unwrap();
    assert_eq!((kept.extension().unwrap().to_str(), kept.file_stem()), (Some("mkv"), film.file.file_stem()));
    forget("spoil");

    // The disk it was to go to is gone: what was recorded stays, and comes back with the disk.
    let (videos, away) = (at.join("home/Videos"), at.join("home/away"));
    let film = record::begin(&area(10.0, 401.0)).unwrap();
    let works = || std::fs::read_dir(at.join("home/.cache/pawprint")).unwrap().flatten().map(|e| e.path()).filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("film-"))).collect::<Vec<_>>();
    std::fs::write(works()[0].join("0-0.mkv"), vec![7; 9000]).unwrap();
    std::fs::rename(&videos, &away).unwrap();
    std::fs::write(&videos, "in the way").unwrap();
    let words = record::end(true).unwrap_err();
    assert!(words.contains("is kept in") && works().len() == 1, "{words}");
    assert!(record::begin(&area(10.0, 401.0)).unwrap_err().contains("films cannot be kept in"), "and the next one is not begun for nothing");
    std::fs::remove_file(&videos).unwrap();
    std::fs::rename(&away, &videos).unwrap();
    assert_eq!(record::rescue(), [film.file]);
    assert!(works().is_empty());

    // What was left by a keeper that was killed.
    let left = at.join("home/.cache/pawprint/film-1-1");
    std::fs::create_dir_all(&left).unwrap();
    std::fs::write(left.join("0-0.mkv"), "pictures").unwrap();
    std::fs::write(left.join("plan.json"), format!(r#"{{"file":"{}","video":"mp4","fps":30,"pieces":[[{{"x":0,"y":0,"w":10,"h":10}},1.0]],"second":false}}"#, at.join("home/Videos/lost.mp4").display())).unwrap();
    assert_eq!(record::rescue(), [at.join("home/Videos/lost.mp4")]);
    assert!(!left.exists());

    // Nowhere, too small, and without a recorder.
    assert!(record::begin(&area(9000.0, 100.0)).unwrap_err().contains("on no screen"));
    std::fs::remove_file(at.join("bin/wf-recorder")).unwrap();
    tool(&at, "date", "echo 2026-12-31_18-00-00");
    // SAFETY: only this thread reads it, and the programs it starts.
    unsafe { std::env::set_var("PATH", at.join("bin")) };
    let e = record::begin(&area(10.0, 401.0)).unwrap_err();
    assert!(e.contains("sudo pacman -S wf-recorder"), "{e}");
    std::fs::remove_dir_all(&at).unwrap();
    println!("films: ok");
}
