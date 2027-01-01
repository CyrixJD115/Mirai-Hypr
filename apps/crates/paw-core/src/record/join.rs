//! Films out of what was recorded, and out of other films, with ffmpeg.

use super::way::{Piece, moving};
use crate::choice::Video;
use crate::desk::Place;
use crate::keep;
use serde::{Deserialize, Serialize};
use std::io::{BufRead, BufReader, Read};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};

/// How the pieces belong together. It stands beside them, so that a film can still be
/// made when its keeper is gone.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Plan {
    pub file: PathBuf,
    pub video: Video,
    pub fps: u32,
    /// Where each piece was on the desk, and its scale.
    pub pieces: Vec<(Place, f64)>,
    /// Is there a second sound in a file of its own?
    pub second: bool,
}

impl Plan {
    pub fn new(file: PathBuf, video: Video, fps: u32, pieces: &[Piece], second: bool) -> Self {
        Self { file, video, fps, pieces: pieces.iter().map(|p| (p.place, p.scale)).collect(), second }
    }

    /// The size of the whole, and where in it each piece is, in pixels as fine as the finest screen's.
    fn layout(&self) -> ((u32, u32), Vec<[u32; 4]>) {
        let all = Place::around(self.pieces.iter().map(|p| p.0));
        let s = self.pieces.iter().map(|p| p.1).fold(0.0, f64::max);
        let even = |v: f64| ((v * s / 2.0).round() * 2.0) as u32;
        let at: Vec<[u32; 4]> = self.pieces.iter().map(|(p, _)| [even(p.x - all.x), even(p.y - all.y), even(p.w), even(p.h)]).collect();
        ((at.iter().map(|a| a[0] + a[2]).max().unwrap_or(0), at.iter().map(|a| a[1] + a[3]).max().unwrap_or(0)), at)
    }
}

/// The file of one piece while it is recorded: `part` counts the times between two pauses.
pub fn piece_file(work: &Path, part: usize, piece: usize) -> PathBuf {
    work.join(format!("{part}-{piece}.mkv"))
}

pub fn second_file(work: &Path, part: usize) -> PathBuf {
    work.join(format!("{part}-second.mka"))
}

pub fn kind(name: &str) -> Option<Video> {
    match name {
        "mp4" | "mkv" | "mov" | "m4v" => Some(Video::Mp4),
        "webm" => Some(Video::Webm),
        "gif" => Some(Video::Gif),
        "webp" => Some(Video::Webp),
        _ => None,
    }
}

/// Somebody does not want to wait for the end: ffmpeg stops, and what was recorded stays as it is.
pub static ENOUGH: AtomicBool = AtomicBool::new(false);

/// Runs ffmpeg. `total` is how many seconds will come out, if that is known.
fn ffmpeg(args: &[String], total: f64, done: &mut dyn FnMut(f64)) -> Result<(), String> {
    let mut c = Command::new("ffmpeg");
    c.args(["-nostdin", "-v", "error", "-y", "-progress", "pipe:1", "-nostats"]).args(args).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped());
    // SAFETY: only a call that is allowed between fork and exec. Without us nobody would take what
    // it makes, and the next one to find the pieces would write beside it.
    unsafe {
        c.pre_exec(|| {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL);
            Ok(())
        });
    }
    let mut child = c.spawn().map_err(|e| crate::missing("ffmpeg", &e))?;
    let mut err = child.stderr.take().ok_or("no way out")?;
    let words = std::thread::spawn(move || {
        let mut all = vec![];
        let _ = err.read_to_end(&mut all);
        String::from_utf8_lossy(&all).trim().lines().last().unwrap_or_default().to_owned()
    });
    for line in BufReader::new(child.stdout.take().ok_or("no way out")?).lines().map_while(Result::ok) {
        if let Some(at) = line.strip_prefix("out_time_us=").and_then(|t| t.parse::<f64>().ok()).filter(|_| total > 0.0) {
            done((at / 1e6 / total).clamp(0.0, 1.0));
        }
        if ENOUGH.load(Relaxed) {
            let _ = child.kill();
            break;
        }
    }
    let fine = child.wait().is_ok_and(|s| s.success());
    let words = words.join().unwrap_or_default();
    if fine { Ok(()) } else { Err(if words.is_empty() { "ffmpeg did not work".into() } else { words }) }
}

fn strings(all: &[&str]) -> Vec<String> {
    all.iter().map(|s| (*s).to_owned()).collect()
}

/// How the pictures of such a film are written anew.
fn pictures(video: Video) -> Vec<String> {
    let colours = strings(&["-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709"]);
    let how = if video == Video::Webm {
        strings(&["-c:v", "libvpx-vp9", "-pix_fmt", "yuv420p", "-deadline", "realtime", "-cpu-used", "6", "-row-mt", "1", "-crf", "32", "-b:v", "0"])
    } else {
        strings(&["-c:v", "libx264", "-pix_fmt", "yuv420p", "-preset", "veryfast", "-crf", "19"])
    };
    [how, colours].concat()
}

fn sounds(video: Video) -> Vec<String> {
    strings(&["-c:a", if video == Video::Webm { "libopus" } else { "aac" }, "-b:a", "160k"])
}

/// The last words of every call: which kind, and where to.
fn into(video: Video, to: &Path) -> Vec<String> {
    let kind = match video {
        Video::Mp4 => strings(&["-movflags", "+faststart", "-f", "mp4"]),
        Video::Webm => strings(&["-f", "webm"]),
        Video::Gif => strings(&["-loop", "0", "-f", "gif"]),
        Video::Webp => strings(&["-loop", "0", "-f", "webp"]),
    };
    [kind, vec![to.display().to_string()]].concat()
}

/// A GIF or a moving WebP. The colours of a GIF are chosen first, in a run of their own: in one
/// run ffmpeg would keep every picture in memory until it knows them.
fn flicker(input: &[String], video: Video, palette: &Path, to: &Path, total: f64, done: &mut dyn FnMut(f64)) -> Result<(), String> {
    if video == Video::Webp {
        let how = strings(&["-an", "-vf", "fps=25", "-c:v", "libwebp_anim", "-lossless", "0", "-q:v", "78"]);
        return ffmpeg(&[input, &how, &into(video, to)].concat(), total, done);
    }
    let found = palette.display().to_string();
    let how = strings(&["-an", "-vf", "fps=20,palettegen=stats_mode=diff", "-update", "1", "-frames:v", "1", "-f", "image2", "-c:v", "png", &found]);
    ffmpeg(&[input, &how].concat(), 0.0, &mut |_| {})?;
    done(0.4);
    let how = strings(&["-i", &found, "-an", "-lavfi", "[0:v]fps=20[v];[v][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle"]);
    let made = ffmpeg(&[input, &how, &into(video, to)].concat(), total, &mut |d| done(0.4 + d * 0.6));
    let _ = std::fs::remove_file(palette);
    made
}

/// Does it hold any picture? One that was cut off does, though it does not know how long it is.
fn count(file: &Path) -> u64 {
    let Some(name) = file.to_str().filter(|_| file.metadata().is_ok_and(|m| m.len() > 0)) else { return 0 };
    let said = crate::run("ffprobe", &["-v", "error", "-select_streams", "v:0", "-count_packets", "-show_entries", "stream=nb_read_packets", "-of", "csv=p=0", "-i", name]);
    said.ok().and_then(|s| String::from_utf8_lossy(&s).trim().trim_end_matches(',').parse().ok()).unwrap_or(0)
}

/// These files one after the other, as one input. The names are ours, without quotes.
fn after_each_other(files: &[PathBuf], list: &Path) -> Result<Vec<String>, String> {
    if let [one] = files {
        return Ok(vec!["-i".into(), one.display().to_string()]);
    }
    let words: String = files.iter().map(|f| format!("file '{}'\n", f.file_name().unwrap_or_default().to_string_lossy())).collect();
    std::fs::write(list, words).map_err(|e| format!("{}: {e}", list.display()))?;
    Ok(strings(&["-f", "concat", "-safe", "0", "-i", &list.display().to_string()]))
}

/// What becomes of the inputs: one for each piece, then the second sound.
fn together(plan: &Plan, sound: bool, second: bool) -> Vec<String> {
    let (one, n) = (plan.pieces.len() == 1, plan.pieces.len());
    let (mut graph, mut out): (Vec<String>, Vec<String>) = (vec![], vec![]);
    if one {
        out.extend(strings(&["-map", "0:v:0", "-c:v", "copy"]));
    } else {
        let ((w, h), at) = plan.layout();
        for (i, [x, y, pw, ph]) in at.iter().enumerate() {
            let last = if i == 0 { format!(",pad={w}:{h}:{x}:{y}:black[v0]") } else { format!("[s{i}];[v{}][s{i}]overlay={x}:{y}:eof_action=repeat[v{i}]", i - 1) };
            graph.push(format!("[{i}:v]setpts=PTS-STARTPTS,scale={pw}:{ph}{last}"));
        }
        out.extend(strings(&["-map", &format!("[v{}]", n - 1)]));
        out.extend(pictures(plan.video));
    }
    match (sound, second) {
        (true, true) => {
            graph.push(format!("[0:a][{n}:a]amix=inputs=2:duration=longest:normalize=0[a]"));
            out.extend([strings(&["-map", "[a]"]), sounds(plan.video)].concat());
        }
        (true, false) if one => out.extend(strings(&["-map", "0:a:0?", "-c:a", "copy"])),
        (true, false) => out.extend([strings(&["-map", "0:a:0?"]), sounds(plan.video)].concat()),
        (false, true) => out.extend([strings(&["-map", &format!("{n}:a")]), sounds(plan.video)].concat()),
        (false, false) => {}
    }
    if !graph.is_empty() {
        out.splice(0..0, ["-filter_complex".into(), graph.join(";")]);
    }
    out
}

/// A name beside the last one that is hidden until the film is whole.
fn hidden(file: &Path) -> PathBuf {
    file.with_file_name(format!(".{}.part", file.file_name().unwrap_or_default().to_string_lossy()))
}

/// Puts what is whole under its name, or under the next that is free.
fn settle(part: &Path, wanted: &Path) -> Result<PathBuf, String> {
    let dir = wanted.parent().unwrap_or(Path::new("/"));
    let free = keep::free(dir, Path::new(wanted.file_stem().unwrap_or_default()), &wanted.extension().unwrap_or_default().to_string_lossy())?;
    std::fs::rename(part, &free).map_err(|e| format!("{}: {e}", free.display()))?;
    Ok(free)
}

/// The film out of what lies in its folder. Parts that hold nothing are left away.
pub fn make(work: &Path, plan: &Plan, sound: bool, done: &mut dyn FnMut(f64)) -> Result<PathBuf, String> {
    let n = plan.pieces.len();
    let mut parts = vec![];
    let mut seen = 0;
    for part in (0..).take_while(|p| piece_file(work, *p, 0).exists()) {
        let of = (0..n).map(|i| count(&piece_file(work, part, i))).min().unwrap_or(0);
        seen += of;
        if of > 0 {
            parts.push(part);
        }
    }
    if parts.is_empty() {
        return Err("nothing was recorded".into());
    }
    let total = if plan.fps > 0 { seen as f64 / f64::from(plan.fps) } else { 0.0 };
    let mut inputs = vec![];
    for i in 0..n {
        let files: Vec<PathBuf> = parts.iter().map(|p| piece_file(work, *p, i)).collect();
        inputs.extend(after_each_other(&files, &work.join(format!("list-{i}.txt")))?);
    }
    let second: Vec<PathBuf> = parts.iter().map(|p| second_file(work, *p)).filter(|f| f.metadata().is_ok_and(|m| m.len() > 0)).collect();
    let second = if plan.second && second.len() == parts.len() { Some(second) } else { None };
    if let Some(files) = &second {
        inputs.extend(after_each_other(files, &work.join("list-second.txt"))?);
    }
    let dir = plan.file.parent().unwrap_or(Path::new("/"));
    std::fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let to = hidden(&plan.file);
    let made = if moving(plan.video) {
        // One piece is an input as it is. Several become one first.
        let input = if n == 1 { Ok(inputs) } else {
            let whole = work.join("whole.mkv");
            let clear = Plan { video: Video::Mp4, ..plan.clone() };
            ffmpeg(&[inputs, together(&clear, false, false), strings(&["-f", "matroska", &whole.display().to_string()])].concat(), total, &mut |d| done(d * 0.5)).map(|()| strings(&["-i", &whole.display().to_string()]))
        };
        let from = if n == 1 { 0.0 } else { 0.5 };
        input.and_then(|i| flicker(&i, plan.video, &work.join("palette.png"), &to, total, &mut |d| done(from + d * (1.0 - from))))
    } else {
        ffmpeg(&[inputs, together(plan, sound, second.is_some()), into(plan.video, &to)].concat(), total, done)
    };
    made.and_then(|()| settle(&to, &plan.file)).inspect_err(|_| { let _ = std::fs::remove_file(&to); })
}

fn raw(work: &Path) -> Vec<PathBuf> {
    let mut all: Vec<PathBuf> = std::fs::read_dir(work).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| p.extension().is_some_and(|e| e == "mkv") && p.metadata().is_ok_and(|m| m.len() > 4096)).collect();
    all.sort();
    all
}

/// Whether something that was recorded is nowhere else: then its folder stays.
pub fn left(work: &Path) -> bool {
    !raw(work).is_empty()
}

/// What was recorded as it is, when nothing can be made of it.
pub fn spill(work: &Path, plan: &Plan) -> Vec<PathBuf> {
    let _ = std::fs::remove_file(work.join("whole.mkv"));
    let raw = raw(work);
    let (dir, stem) = (plan.file.parent().unwrap_or(Path::new("/")), plan.file.file_stem().unwrap_or_default());
    raw.iter().filter_map(|from| {
        let to = keep::free(dir, Path::new(stem), "mkv").ok()?;
        // The cache may be on another disk. What is there twice goes here, so that `left` knows.
        if std::fs::rename(from, &to).is_ok() || std::fs::copy(from, &to).is_ok_and(|_| std::fs::remove_file(from).is_ok()) {
            return Some(to);
        }
        let _ = std::fs::remove_file(&to);
        None
    }).collect()
}

/// A film out of another, as a new file beside it. `more` is what its name gets behind it.
pub fn beside(file: &Path, more: &str, video: Video, range: Option<(f64, f64)>, done: &mut dyn FnMut(f64)) -> Result<PathBuf, String> {
    let ending = file.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
    if range.is_none() && ending == video.ending() {
        return Err(format!("it is a {} already", ending.to_uppercase()));
    }
    let total = range.map_or_else(|| super::length(file).map_or(0.0, |l| l.as_secs_f64()), |(from, to)| to - from);
    let stem = file.file_stem().unwrap_or_default().to_string_lossy();
    let wanted = file.with_file_name(format!("{stem}{more}.{}", video.ending()));
    let to = hidden(&wanted);
    let mut input = range.map(|(from, to)| strings(&["-ss", &format!("{from:.3}"), "-to", &format!("{to:.3}")])).unwrap_or_default();
    input.extend(["-i".into(), file.display().to_string()]);
    let made = if moving(video) {
        flicker(&input, video, &wanted.with_file_name(format!(".{stem}.palette.png")), &to, total, done)
    } else {
        let how = strings(&["-map", "0:v:0", "-map", "0:a:0?", "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2"]);
        ffmpeg(&[input, how, pictures(video), sounds(video), into(video, &to)].concat(), total, done)
    };
    made.and_then(|()| settle(&to, &wanted)).inspect_err(|_| { let _ = std::fs::remove_file(&to); })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn plan(pieces: &[(f64, f64, f64, f64, f64)], video: Video) -> Plan {
        Plan { file: "/v/a.mp4".into(), video, fps: 30, pieces: pieces.iter().map(|(x, y, w, h, s)| (Place { x: *x, y: *y, w: *w, h: *h }, *s)).collect(), second: false }
    }

    #[test]
    fn one_piece_is_not_written_anew() {
        let one = plan(&[(0.0, 0.0, 100.0, 50.0, 1.0)], Video::Mp4);
        assert_eq!(together(&one, true, false).join(" "), "-map 0:v:0 -c:v copy -map 0:a:0? -c:a copy");
        assert_eq!(together(&one, false, false).join(" "), "-map 0:v:0 -c:v copy");
        assert_eq!(together(&one, true, true).join(" "), "-filter_complex [0:a][1:a]amix=inputs=2:duration=longest:normalize=0[a] -map 0:v:0 -c:v copy -map [a] -c:a aac -b:a 160k");
    }

    #[test]
    fn screens_beside_each_other_become_one() {
        // The left one at twice the size, the right one lower.
        let two = plan(&[(-100.0, 0.0, 100.0, 50.0, 2.0), (0.0, 20.0, 80.0, 60.0, 1.0)], Video::Webm);
        assert_eq!(two.layout(), ((360, 160), vec![[0, 0, 200, 100], [200, 40, 160, 120]]));
        let all = together(&two, true, true).join(" ");
        assert!(all.starts_with("-filter_complex [0:v]setpts=PTS-STARTPTS,scale=200:100,pad=360:160:0:0:black[v0];[1:v]setpts=PTS-STARTPTS,scale=160:120[s1];[v0][s1]overlay=200:40:eof_action=repeat[v1];[0:a][2:a]amix"));
        assert!(all.contains("-map [v1] -c:v libvpx-vp9") && all.ends_with("-map [a] -c:a libopus -b:a 160k"));
    }

    #[test]
    fn kinds_by_their_ending() {
        assert_eq!(kind("webm"), Some(Video::Webm));
        assert_eq!(kind("txt"), None);
        assert!(beside(Path::new("/nowhere/a.mp4"), "", Video::Mp4, None, &mut |_| {}).unwrap_err().contains("already"));
        assert_eq!(hidden(Path::new("/a/b.gif")), Path::new("/a/.b.gif.part"));
    }
}
