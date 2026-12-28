//! The ambience: three layers that loop together. `den ambience FOLDER` is told
//! by lines on its input: `mix A B C D` (how loud each layer is, and how much of
//! that beside other sound), `seek SECONDS`, and `tell true` to hear once a
//! moment where it is. It goes on where it was when it is started again.

use std::io::{BufRead, Write};
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::{Arc, Mutex, PoisonError};

/// Sound packs the user has, by folder name and title.
pub fn packs() -> Vec<(String, String)> {
    let dir = std::env::var_os("HOME").map(std::path::PathBuf::from).unwrap_or_default().join(".local/share/furarchy/sounds");
    let mut all: Vec<(String, String)> = std::fs::read_dir(dir).into_iter().flatten().flatten().filter(|e| e.path().is_dir()).filter_map(|e| e.file_name().into_string().ok())
        .map(|n| { let mut t = n.replace('-', " "); if let Some(c) = t.get_mut(..1) { c.make_ascii_uppercase(); } (n, t) }).collect();
    all.sort();
    all
}

const RATE: u32 = 48_000;

/// A stereo recording, and how loud it is now.
struct Layer {
    data: Vec<i16>,
    rate: u32,
    loud: f32,
    heard: f32,
}

/// The samples of a plain 16-bit WAV file, with channels and rate.
fn read(bytes: &[u8]) -> Result<(Vec<i16>, u16, u32), String> {
    if bytes.get(..4) != Some(b"RIFF") || bytes.get(8..12) != Some(b"WAVE") {
        return Err("not a WAV file".into());
    }
    let (mut at, mut form) = (12, None);
    while let Some(head) = bytes.get(at..at + 8) {
        let size = u32::from_le_bytes([head[4], head[5], head[6], head[7]]) as usize;
        let body = &bytes[(at + 8).min(bytes.len())..(at + 8).saturating_add(size).min(bytes.len())];
        match &head[..4] {
            b"fmt " if body.len() >= 16 => {
                if u16::from_le_bytes([body[14], body[15]]) != 16 {
                    return Err("only 16-bit files".into());
                }
                form = Some((u16::from_le_bytes([body[2], body[3]]), u32::from_le_bytes([body[4], body[5], body[6], body[7]])));
            }
            b"data" => {
                let (channels, rate) = form.ok_or("no format")?;
                if !(1..=2).contains(&channels) || !(8_000..=192_000).contains(&rate) {
                    return Err("one or two channels only".into());
                }
                return Ok((body.chunks_exact(2).map(|b| i16::from_le_bytes([b[0], b[1]])).collect(), channels, rate));
            }
            _ => {}
        }
        at = at.saturating_add(8 + size + size % 2);
    }
    Err("no sound in it".into())
}

impl Layer {
    fn new(bytes: &[u8]) -> Result<Self, String> {
        let (data, channels, rate) = read(bytes)?;
        let data: Vec<i16> = if channels == 1 { data.iter().flat_map(|s| [*s, *s]).collect() } else { data };
        if data.len() / 2 < rate as usize / 5 {
            return Err("too short".into());
        }
        Ok(Self { data, rate, loud: 0.0, heard: 0.0 })
    }

    fn frames(&self) -> usize {
        self.data.len() / 2
    }

    /// How long it is silent at its beginning and its end, in seconds.
    fn silent(&self) -> (f64, f64) {
        let hush = |f: &[i16]| f.iter().all(|s| s.abs() < 40);
        let first = self.data.chunks_exact(2).take_while(|f| hush(f)).count();
        let last = self.data.chunks_exact(2).rev().take_while(|f| hush(f)).count();
        (first as f64 / f64::from(self.rate), last as f64 / f64::from(self.rate))
    }

    fn sample(&self, at: f64, c: usize) -> f32 {
        let p = at * f64::from(self.rate);
        let (i, f) = (p as usize, p.fract() as f32);
        let get = |i: usize| self.data.get(i * 2 + c).map_or(0.0, |s| f32::from(*s));
        get(i) * (1.0 - f) + get(i + 1) * f
    }
}

/// The layers as one piece of music. MP3 files carry a few silent moments at
/// both ends; those are left out, or every round would have a hole in it.
struct Piece {
    layers: Vec<(usize, Layer)>,
    from: f64,
    length: f64,
    at: f64,
}

/// The end lies this long over the beginning, against clicks.
const LAP: f64 = 0.012;

impl Piece {
    fn new(layers: Vec<(usize, Layer)>) -> Self {
        // All are cut alike, so that they stay together.
        let ends = layers.iter().map(|(_, l)| l.silent()).fold((0.08_f64, 0.08_f64), |a, b| (a.0.min(b.0), a.1.min(b.1)));
        let whole = layers.iter().map(|(_, l)| l.frames() as f64 / f64::from(l.rate)).fold(0.0, f64::max);
        Self { layers, from: ends.0, length: whole - ends.0 - ends.1 - LAP, at: 0.0 }
    }

    fn add(&mut self, out: &mut [f32], goals: [f32; 3]) {
        let ease = 1.0 / (2.5 * RATE as f32);
        for (_, l) in &mut self.layers {
            l.heard = 0.0;
        }
        for frame in out.chunks_exact_mut(2) {
            let lap = (self.at < LAP).then(|| (self.at / LAP) as f32);
            for (i, l) in &mut self.layers {
                l.loud += (goals[*i] - l.loud) * ease;
                for (c, o) in frame.iter_mut().enumerate() {
                    let mut v = l.sample(self.from + self.at, c);
                    if let Some(t) = lap {
                        v = v * t + l.sample(self.from + self.length + self.at, c) * (1.0 - t);
                    }
                    v *= l.loud;
                    l.heard = l.heard.max(v.abs());
                    *o += v;
                }
            }
            self.at += 1.0 / f64::from(RATE);
            if self.at >= self.length {
                self.at -= self.length;
            }
        }
    }
}

/// Whether music, a film or a call is on, out of what `pactl` lists.
fn others(playing: &serde_json::Value, listening: &serde_json::Value) -> bool {
    let any = |list: &serde_json::Value, ours: &[&str]| {
        list.as_array().into_iter().flatten().any(|s| {
            let p = |k: &str| s["properties"][k].as_str().unwrap_or_default();
            let names = [p("application.name"), p("node.name"), p("application.process.binary")];
            s["corked"] != true && s["mute"] != true && !names.iter().any(|n| ours.contains(n))
        })
    };
    // The desktop's own sounds are short, and cava only looks at the music.
    any(playing, &["FurArchy ambience", "furarchy-ambience", "quickshell", "qs"]) || any(listening, &["cava", "pavucontrol", "FurArchy ambience"])
}

fn watch(busy: &AtomicBool) {
    let list = |what: &str| Command::new("pactl").args(["-f", "json", "list", what]).env("LC_ALL", "C").output().ok().and_then(|o| serde_json::from_slice(&o.stdout).ok()).unwrap_or_default();
    let look = || busy.store(others(&list("sink-inputs"), &list("source-outputs")), Relaxed);
    look();
    // It must not outlive us, however we end.
    let Ok(mut events) = Command::new("setpriv").args(["--pdeathsig", "TERM", "pactl", "subscribe"]).env("LC_ALL", "C").stdout(Stdio::piped()).stderr(Stdio::null()).spawn() else { return };
    let (tell, told) = std::sync::mpsc::channel();
    if let Some(out) = events.stdout.take() {
        std::thread::spawn(move || {
            for line in std::io::BufReader::new(out).lines().map_while(Result::ok) {
                if (line.contains("sink-input") || line.contains("source-output")) && tell.send(()).is_err() {
                    break;
                }
            }
        });
    }
    while told.recv().is_ok() {
        // They come in bunches: one look for each.
        std::thread::sleep(std::time::Duration::from_millis(400));
        while told.try_recv().is_ok() {}
        look();
    }
    let _ = events.kill();
    let _ = events.wait();
}

fn speaker() -> Result<std::process::Child, String> {
    Command::new("pw-cat")
        .args(["-p", "--raw", "--rate", "48000", "--channels", "2", "--format", "s16", "--latency", "200ms", "--media-role", "Ambience", "-P", "{ application.name = \"FurArchy ambience\" node.name = \"furarchy-ambience\" }", "-"])
        .stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|e| format!("pw-cat: {e}"))
}

/// What the shell says.
struct Wish {
    mix: [f32; 3],
    beside: f32,
    seek: Option<f64>,
    tell: bool,
}

fn listen(line: &str, w: &mut Wish) {
    let number = |t: Option<&str>| t.and_then(|t| t.parse::<f32>().ok()).filter(|v| v.is_finite());
    let mut words = line.split_whitespace();
    match words.next() {
        Some("mix") => {
            for g in &mut w.mix {
                *g = number(words.next()).unwrap_or(0.0).clamp(0.0, 1.0);
            }
            w.beside = number(words.next()).unwrap_or(1.0).clamp(0.0, 1.0);
        }
        Some("seek") => w.seek = number(words.next()).map(|v| f64::from(v.max(0.0))),
        Some("tell") => w.tell = words.next() == Some("true"),
        _ => {}
    }
}

/// Remembers where it was, for when the shell starts it anew.
fn place(folder: &Path) -> std::path::PathBuf {
    let name = folder.file_name().map_or("own".into(), |n| n.to_string_lossy().into_owned());
    std::env::var_os("XDG_RUNTIME_DIR").map_or_else(std::env::temp_dir, Into::into).join(format!("furarchy-ambience-{name}"))
}

pub fn play(folder: &Path) -> Result<(), String> {
    let mut layers = vec![];
    for i in 1..=3 {
        if let Ok(b) = std::fs::read(folder.join(format!("layer{i}.wav"))) {
            layers.push((i - 1, Layer::new(&b).map_err(|e| format!("layer{i}.wav: {e}"))?));
        }
    }
    if layers.is_empty() {
        return Err(format!("no layer1.wav in {}", folder.display()));
    }
    let mut piece = Piece::new(layers);
    let kept = place(folder);
    piece.at = std::fs::read_to_string(&kept).ok().and_then(|t| t.trim().parse::<f64>().ok()).filter(|t| (0.0..piece.length).contains(t)).unwrap_or(0.0);
    let wish = Arc::new(Mutex::new(Wish { mix: [0.0; 3], beside: 1.0, seek: None, tell: false }));
    let over = Arc::new(AtomicBool::new(false));
    let (told, done) = (wish.clone(), over.clone());
    std::thread::spawn(move || {
        for line in std::io::stdin().lock().lines().map_while(Result::ok) {
            listen(&line, &mut told.lock().unwrap_or_else(PoisonError::into_inner));
        }
        done.store(true, Relaxed);
    });
    let busy = Arc::new(AtomicBool::new(false));
    let seen = busy.clone();
    std::thread::spawn(move || watch(&seen));
    let mut out: Option<std::process::Child> = None;
    let (mut mix, mut raw, mut quiet, mut turn) = (vec![0.0_f32; 4800 * 2], Vec::with_capacity(4800 * 4), 0, 0_u32);
    while !over.load(Relaxed) {
        let other = busy.load(Relaxed);
        let (goals, tell) = {
            let mut w = wish.lock().unwrap_or_else(PoisonError::into_inner);
            if let Some(to) = w.seek.take() {
                piece.at = to % piece.length;
            }
            (w.mix.map(|g| if other { g * w.beside } else { g }), w.tell)
        };
        // Silent for a while: let go of the speakers, and wait.
        quiet = if goals == [0.0; 3] { quiet + 1 } else { 0 };
        turn += 1;
        if tell && turn.is_multiple_of(5) {
            let heard: Vec<String> = (0..3).map(|i| format!("{:.3}", piece.layers.iter().find(|(n, _)| *n == i).map_or(0.0, |(_, l)| l.heard / 32768.0))).collect();
            println!("{:.1} {:.1} {} {other}", piece.at, piece.length, heard.join(" "));
        }
        if quiet > 120 || (quiet > 0 && out.is_none()) {
            if let Some(mut o) = out.take() {
                let _ = o.kill();
                let _ = o.wait();
            }
            std::thread::sleep(std::time::Duration::from_millis(100));
            continue;
        }
        mix.fill(0.0);
        piece.add(&mut mix, goals);
        if turn.is_multiple_of(20) {
            let _ = std::fs::write(&kept, format!("{:.2}", piece.at));
        }
        raw.clear();
        mix.iter().for_each(|s| raw.extend_from_slice(&(s.clamp(-32768.0, 32767.0) as i16).to_le_bytes()));
        if out.is_none() {
            out = Some(speaker()?);
        }
        // Waits here until there is room for more. A speaker that went away
        // is asked for again.
        if out.as_mut().and_then(|o| o.stdin.as_mut()).is_some_and(|p| p.write_all(&raw).is_err()) {
            if let Some(mut o) = out.take() {
                let _ = o.wait();
            }
            std::thread::sleep(std::time::Duration::from_secs(2));
        }
    }
    if let Some(mut o) = out {
        let _ = o.kill();
        let _ = o.wait();
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wav(channels: u16, rate: u32, samples: &[i16]) -> Vec<u8> {
        let mut b = b"RIFF\0\0\0\0WAVEfmt \x10\0\0\0\x01\0".to_vec();
        b.extend(channels.to_le_bytes());
        b.extend(rate.to_le_bytes());
        b.extend([0; 6]);
        b.extend(16_u16.to_le_bytes());
        b.extend(b"LIST\x02\0\0\0hi");
        b.extend(b"data");
        b.extend((samples.len() as u32 * 2).to_le_bytes());
        samples.iter().for_each(|s| b.extend(s.to_le_bytes()));
        b
    }

    #[test]
    fn a_round_has_no_hole() {
        // Music with silence at both ends, as MP3 leaves it, cut from an endless hum.
        let hum = |i: usize| ((i as f64 / 48_000.0 * 100.0 * std::f64::consts::TAU).sin() * 9_000.0) as i16;
        let data: Vec<i16> = std::iter::repeat_n(0, 1200).chain((0..48_000 + 576).map(hum)).chain(std::iter::repeat_n(0, 480)).collect();
        let mut p = Piece::new(vec![(0, Layer::new(&wav(1, 48_000, &data)).unwrap())]);
        assert!((p.length - 1.0).abs() < 0.002, "{}", p.length);
        let mut out = vec![0.0; 48_000 * 2];
        p.add(&mut out, [1.0; 3]);
        assert!(out[..200].iter().all(|v| v.abs() < 60.0), "it starts from silence");
        for _ in 0..20 {
            p.add(&mut vec![0.0; 48_000 * 2], [1.0; 3]);
        }
        out.fill(0.0);
        p.add(&mut out, [1.0; 3]);
        // Every hundredth of a second is one wave: each is as loud as the others.
        for w in out.chunks(960) {
            assert!(w.iter().fold(0.0_f32, |a, v| a.max(v.abs())) > 8_500.0, "a hole in the loop");
        }
    }

    #[test]
    fn hears_what_it_is_told() {
        let mut w = Wish { mix: [0.0; 3], beside: 1.0, seek: None, tell: false };
        listen("mix 0.5 2 nan 0.4", &mut w);
        assert_eq!((w.mix, w.beside), ([0.5, 1.0, 0.0], 0.4));
        listen("seek 12.5", &mut w);
        listen("tell true", &mut w);
        listen("", &mut w);
        assert_eq!((w.seek, w.tell), (Some(12.5), true));
    }

    #[test]
    fn makes_room_for_others() {
        let one = |name: &str, corked: bool| serde_json::json!([{ "corked": corked, "mute": false, "properties": { "application.name": name } }]);
        let none = serde_json::json!([]);
        assert!(others(&one("Firefox", false), &none) && others(&none, &one("WEBRTC VoiceEngine", false)));
        assert!(!others(&one("Firefox", true), &one("cava", false)));
        assert!(!others(&one("quickshell", false), &none) && !others(&one("FurArchy ambience", false), &none));
    }

    #[test]
    fn bad_files_are_refused() {
        assert!(read(b"").is_err());
        assert!(read(b"RIFF\0\0\0\0WAVEdata\xff\xff\xff\xff").is_err());
        assert!(Layer::new(&wav(2, 48_000, &[0; 20])).is_err());
        assert!(read(&wav(6, 48_000, &[0; 20])).is_err());
    }
}
