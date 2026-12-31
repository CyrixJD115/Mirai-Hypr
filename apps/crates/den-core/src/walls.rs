//! Wallpapers: the user's folder, places to find more, and putting one on.

use crate::packs::{self, Colors, Draft};
use crate::settings::Store;
use crate::{extract, theme};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

#[derive(Clone, Copy, Default, PartialEq, Eq, Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Source {
    #[default]
    Mine,
    Wallhaven,
    /// e621's safe half.
    Furry,
    /// Moving ones.
    Motion,
}

pub const SOURCES: [(Source, &str, &str); 4] = [
    (Source::Mine, "mine", "My folder"),
    (Source::Wallhaven, "wallhaven", "Wallhaven"),
    (Source::Furry, "e926", "Furry"),
    (Source::Motion, "motion", "Live"),
];

#[derive(Clone, PartialEq, Debug, Serialize)]
pub struct Found {
    /// A file, or what [`get`] takes.
    pub at: String,
    /// A small picture: a file or a link.
    pub small: String,
    pub words: String,
    pub live: bool,
}

/// What is said when nobody waited for it any more.
pub const CANCELLED: &str = "cancelled";
const AGENT: &str = "den-wallpapers/0.1";
const HOSTS: [&str; 6] = ["wallhaven.cc", "w.wallhaven.cc", "th.wallhaven.cc", "motionbgs.com", "static1.e926.net", "static1.e621.net"];

pub fn is_live(path: &str) -> bool {
    ends(path, &["mp4", "webm", "mkv", "gif"])
}

fn ends(path: &str, with: &[&str]) -> bool {
    Path::new(path).extension().and_then(|e| e.to_str()).is_some_and(|e| with.iter().any(|w| e.eq_ignore_ascii_case(w)))
}

fn missing(program: &str, what: &str, e: &std::io::Error) -> String {
    if e.kind() == std::io::ErrorKind::NotFound { format!("{program} is needed {what}, and is not installed") } else { format!("{program}: {e}") }
}

/// The picture that stands for a moving one where nothing moves.
pub fn still(path: &str) -> PathBuf {
    let p = Path::new(path);
    p.with_file_name(format!(".{}.jpg", p.file_name().unwrap_or_default().to_string_lossy()))
}

/// Make that picture, if it is missing. Pictures are their own.
pub fn make_still(path: &str) -> Result<PathBuf, String> {
    if !is_live(path) {
        return Ok(path.into());
    }
    let to = still(path);
    if !to.is_file() {
        let out = Command::new("ffmpeg").args(["-v", "error", "-y", "-ss", "0.5", "-i"]).arg(path).args(["-frames:v", "1", "-q:v", "3"]).arg(&to).output().map_err(|e| missing("ffmpeg", "for wallpapers that move", &e))?;
        if !out.status.success() || !to.is_file() {
            return Err(format!("no picture could be taken from {path}"));
        }
    }
    Ok(to)
}

pub fn mine(folder: &Path) -> Vec<Found> {
    let mut all: Vec<(std::time::SystemTime, Found)> = vec![];
    let mut look = |dir: &Path| {
        for e in std::fs::read_dir(dir).into_iter().flatten().flatten() {
            let (path, name) = (e.path().display().to_string(), e.file_name().to_string_lossy().into_owned());
            if name.starts_with('.') || !(is_live(&path) || ends(&path, &["png", "jpg", "jpeg", "webp"])) {
                continue;
            }
            let at = e.metadata().and_then(|m| m.modified()).unwrap_or(std::time::UNIX_EPOCH);
            all.push((at, Found { small: path.clone(), words: name, live: is_live(&path), at: path }));
        }
    };
    look(folder);
    for d in std::fs::read_dir(folder).into_iter().flatten().flatten().filter(|e| e.path().is_dir()) {
        look(&d.path());
    }
    all.sort_by_key(|(t, _)| std::cmp::Reverse(*t));
    all.into_iter().map(|(_, f)| f).collect()
}

fn host(url: &str) -> Option<&str> {
    url.strip_prefix("https://")?.split(['/', '?', '#']).next()
}

/// Asks one of the places above, never any other.
fn ask(url: &str, data: &[(&str, &str)], more: &[&str]) -> Result<Command, String> {
    if !host(url).is_some_and(|h| HOSTS.contains(&h) || h == "e926.net") {
        return Err(format!("{url} is not a place for wallpapers"));
    }
    let mut c = Command::new("curl");
    c.args(["-sSfL", "--proto", "=https", "--proto-redir", "=https", "--max-redirs", "3", "--connect-timeout", "10", "-A", AGENT]).args(more);
    if !data.is_empty() {
        c.arg("-G");
        c.args(data.iter().flat_map(|(k, v)| ["--data-urlencode".to_owned(), format!("{k}={v}")]));
    }
    c.args(["--", url]);
    Ok(c)
}

/// What curl complains about, as people say it.
fn wrong(said: &[u8]) -> String {
    let said = String::from_utf8_lossy(said);
    let said = said.trim().trim_start_matches("curl: ");
    let code = said.strip_prefix('(').and_then(|s| s.split(')').next());
    match code {
        Some("6" | "7") => "there is no connection. Is there a network?".into(),
        Some("28") => "it took too long to answer".into(),
        Some("63") => "it is too large".into(),
        _ if said.is_empty() => "nothing came".into(),
        _ => said.to_owned(),
    }
}

/// Runs it until it is done or nobody waits for it any more. What comes goes to `hear`.
fn run(mut c: Command, mut hear: impl FnMut(&[u8]) + Send + 'static, go_on: &mut dyn FnMut() -> bool) -> Result<(), String> {
    let mut curl = c.stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().map_err(|e| missing("curl", "to look for wallpapers", &e))?;
    let (mut out, mut err) = (curl.stdout.take().expect("it is piped"), curl.stderr.take().expect("it is piped"));
    let listen = std::thread::spawn(move || {
        let mut b = [0; 1 << 14];
        while let Ok(n @ 1..) = out.read(&mut b) {
            hear(&b[..n]);
        }
    });
    let done = loop {
        if let Some(s) = curl.try_wait().map_err(|e| format!("curl: {e}"))? {
            break s;
        }
        if !go_on() {
            let _ = curl.kill();
            let _ = curl.wait();
            return Err(CANCELLED.into());
        }
        std::thread::sleep(Duration::from_millis(40));
    };
    let _ = listen.join();
    let mut words = vec![];
    let _ = err.read_to_end(&mut words);
    if done.success() { Ok(()) } else { Err(wrong(&words)) }
}

fn curl(url: &str, data: &[(&str, &str)], more: &[&str], go_on: &mut dyn FnMut() -> bool) -> Result<Vec<u8>, String> {
    let all = Arc::new(Mutex::new(vec![]));
    let into = all.clone();
    run(ask(url, data, more)?, move |b| into.lock().unwrap_or_else(PoisonError::into_inner).extend_from_slice(b), go_on)?;
    let mut all = all.lock().unwrap_or_else(PoisonError::into_inner);
    Ok(std::mem::take(&mut *all))
}

const QUICK: [&str; 4] = ["--max-time", "25", "--max-filesize", "20000000"];

pub fn small(url: &str) -> Result<Vec<u8>, String> {
    curl(url, &[], &QUICK, &mut || true)
}

fn wallhaven(v: &Value) -> Vec<Found> {
    let one = |w: &Value| Some(Found { at: w["path"].as_str()?.into(), small: w["thumbs"]["large"].as_str()?.into(), words: w["resolution"].as_str()?.into(), live: false });
    v["data"].as_array().into_iter().flatten().filter_map(one).collect()
}

fn furry(v: &Value) -> Vec<Found> {
    let one = |p: &Value| {
        let (new, old) = (&p["files"], &p["file"]);
        let file = new["original"]["url"].as_str().or(old["url"].as_str())?;
        let small = [&new["sample"]["jpg"], &new["preview"]["jpg"], &p["sample"]["url"], &p["preview"]["url"]].into_iter().find_map(|u| u.as_str().or(u["url"].as_str())).unwrap_or(file);
        let size = |k: &str| new["original"][k].as_u64().or(old[k].as_u64()).unwrap_or(0);
        // The safe site has only safe ones; this is a second look.
        (p["rating"] == "s" && ends(file, &["png", "jpg", "jpeg", "webp"])).then(|| Found { at: file.into(), small: small.into(), words: format!("{}x{}", size("width"), size("height")), live: false })
    };
    v["posts"].as_array().or(v.as_array()).into_iter().flatten().filter_map(one).collect()
}

/// `title="Cute Fox live wallpaper" href=/cute-fox> … srcset=/i/c/546x308/media/2956/cute-fox.jpg`
fn motion(html: &str) -> Vec<Found> {
    let mut all = vec![];
    for part in html.split("<a title=\"").skip(1) {
        let Some((title, rest)) = part.split_once('"') else { continue };
        let rest = rest.split("</a>").next().unwrap_or_default();
        let Some(at) = rest.find("/media/") else { continue };
        let from = &rest[at..];
        let path = &from[..from.find([' ', '>', '"', '\'']).unwrap_or(from.len())];
        let path = path.strip_suffix(".webp").unwrap_or(path);
        let Some(id) = path.split('/').nth(2).filter(|i| !i.is_empty() && i.bytes().all(|b| b.is_ascii_digit())) else { continue };
        if !ends(path, &["jpg", "jpeg", "png"]) || !path.bytes().all(|b| b.is_ascii_alphanumeric() || b"/-_.".contains(&b)) {
            continue;
        }
        let name = path.rsplit('/').next().unwrap_or_default().trim_end_matches(".jpg");
        all.push(Found { at: format!("https://motionbgs.com/dl/hd/{id}#{name}"), small: format!("https://motionbgs.com/i/c/546x308{path}"), words: title.trim_end_matches(" live wallpaper").replace("&#39;", "'").replace("&amp;", "&"), live: true });
    }
    all
}

pub fn search(source: Source, words: &str, page: u32, folder: &Path) -> Result<Vec<Found>, String> {
    search_while(source, words, page, folder, &mut || true)
}

/// The same, for as long as somebody waits for it.
pub fn search_while(source: Source, words: &str, page: u32, folder: &Path, go_on: &mut dyn FnMut() -> bool) -> Result<Vec<Found>, String> {
    let mut quick = |url: &str, data: &[(&str, &str)]| curl(url, data, &QUICK, go_on);
    let (words, page) = (words.trim(), page.max(1).to_string());
    let json = |b: Vec<u8>| serde_json::from_slice::<Value>(&b).map_err(|e| format!("the answer is unclear: {e}"));
    Ok(match source {
        Source::Mine => {
            let w = words.to_lowercase();
            if page == "1" { mine(folder).into_iter().filter(|f| f.words.to_lowercase().contains(&w)).collect() } else { vec![] }
        }
        Source::Wallhaven => {
            let sort = if words.is_empty() { "toplist" } else { "relevance" };
            wallhaven(&json(quick("https://wallhaven.cc/api/v1/search", &[("q", words), ("purity", "100"), ("atleast", "1920x1080"), ("ratios", "landscape"), ("sorting", sort), ("page", &page)])?)?)
        }
        Source::Furry => {
            let tags = format!("{words} order:score width:>=1920 ratio:>=1.3 ratio:<=2.4");
            furry(&json(quick("https://e926.net/posts.json", &[("limit", "40"), ("page", &page), ("tags", tags.trim())])?)?)
        }
        Source::Motion => {
            let html = if words.is_empty() { quick(&format!("https://motionbgs.com/{page}/"), &[]).or_else(|_| quick("https://motionbgs.com/", &[]))? } else { quick("https://motionbgs.com/search", &[("q", words), ("page", &page)])? };
            motion(&String::from_utf8_lossy(&html))
        }
    })
}

/// How long the file is, by the last of the answers: the ones before it only said where to look.
fn length(headers: &str) -> Option<u64> {
    let last = headers.rfind("HTTP/").map_or(headers, |i| &headers[i..]);
    last.lines().filter_map(|l| l.split_once(':')).find(|(k, _)| k.trim().eq_ignore_ascii_case("content-length"))?.1.trim().parse().ok().filter(|n| *n > 0)
}

/// The file in the folder that something from far away is, or will be.
pub fn place(at: &str, folder: &Path) -> PathBuf {
    if !at.starts_with("https://") {
        return at.into();
    }
    let name = at.split_once('#').map_or_else(|| at.rsplit('/').next().unwrap_or("wallpaper").to_owned(), |(_, n)| format!("{n}.mp4"));
    let name: String = name.chars().filter(|c| c.is_ascii_alphanumeric() || "-_.".contains(*c)).collect();
    folder.join(name.trim_start_matches('.'))
}

/// Bring it into the folder and answer the file.
pub fn get(at: &str, folder: &Path) -> Result<PathBuf, String> {
    fetch(at, folder, &mut |_, _| true)
}

/// The same, telling how many bytes are here and how many there will be, if the
/// other side says. It goes on for as long as the answer is yes.
pub fn fetch(at: &str, folder: &Path, go_on: &mut dyn FnMut(u64, Option<u64>) -> bool) -> Result<PathBuf, String> {
    if !at.starts_with("https://") {
        return Ok(at.into());
    }
    let to = place(at, folder);
    if to.is_file() {
        return Ok(to);
    }
    let url = at.split('#').next().unwrap_or(at);
    std::fs::create_dir_all(folder).map_err(|e| format!("{}: {e}", folder.display()))?;
    let part = to.with_file_name(format!(".{}.part", to.file_name().unwrap_or_default().to_string_lossy()));
    let result = bring(url, &part, go_on);
    let kind = std::fs::File::open(&part).ok().and_then(|mut f| { let mut b = [0; 12]; f.read_exact(&mut b).ok().map(|()| b) });
    // An error page is no wallpaper, whatever it is called.
    let fine = kind.is_some_and(|b| b.starts_with(b"\x89PNG") || b.starts_with(b"\xFF\xD8\xFF") || b.starts_with(b"RIFF") || b.starts_with(b"GIF8") || &b[4..8] == b"ftyp" || b.starts_with(b"\x1A\x45\xDF\xA3"));
    if let Err(e) = result.and_then(|()| if fine { Ok(()) } else { Err("what came is no picture or video".into()) }).and_then(|()| std::fs::rename(&part, &to).map_err(|e| e.to_string())) {
        let _ = std::fs::remove_file(&part);
        return Err(e);
    }
    Ok(to)
}

fn bring(url: &str, part: &Path, go_on: &mut dyn FnMut(u64, Option<u64>) -> bool) -> Result<(), String> {
    let _ = std::fs::remove_file(part);
    let headers = Arc::new(Mutex::new(String::new()));
    let heard = headers.clone();
    let c = ask(url, &[], &["--max-time", "600", "--max-filesize", "600000000", "-D", "-", "-o", &part.to_string_lossy()])?;
    let hear = move |b: &[u8]| heard.lock().unwrap_or_else(PoisonError::into_inner).push_str(&String::from_utf8_lossy(b));
    run(c, hear, &mut || go_on(part.metadata().map_or(0, |m| m.len()), length(&headers.lock().unwrap_or_else(PoisonError::into_inner))))
}

/// The screens that can be dressed.
pub fn screens() -> Vec<String> {
    let all = crate::hypr::json("monitors").ok().and_then(|v| Some(v.as_array()?.iter().filter_map(|m| m["name"].as_str().map(str::to_owned)).collect()));
    all.unwrap_or_default()
}

/// Looks whether a file can be worn, and makes what has to be there for that: the
/// still of a video and, if they are wanted, its colours. Takes a moment.
pub fn ready(path: &str, colors: bool) -> Result<Option<Colors>, String> {
    if path.is_empty() {
        return Ok(None);
    }
    if !Path::new(path).is_file() {
        return Err(format!("{path} is not there"));
    }
    // The lock screen and lists show this instead of the video.
    let still = make_still(path)?;
    if ends(path, &["png", "jpg", "jpeg", "webp"]) {
        let size = image::ImageReader::open(&still).and_then(|r| r.with_guessed_format()).ok().and_then(|r| r.into_dimensions().ok());
        let name = still.file_name().unwrap_or_default().to_string_lossy();
        size.ok_or_else(|| format!("{name} is broken, or no picture"))?;
    }
    if colors { extract::from_file(Path::new(path)).map(Some) } else { Ok(None) }
}

/// Should a wallpaper for this screen (all, if empty) bring its colours along?
pub fn brings_colors(s: &Store, path: &str, screen: &str) -> bool {
    screen.is_empty() && !path.is_empty() && s.get("desktop:colorsFromWallpaper") == true
}

/// Dress the desktop, or one screen, in a file. An empty path is the theme's own wallpaper.
pub fn wear(s: &mut Store, path: &str, screen: &str, quiet: bool) -> Result<(), String> {
    let colors = ready(path, brings_colors(s, path, screen))?;
    put(s, path, screen, colors.as_ref(), quiet)
}

/// The quick half of it, for a file that is [`ready`].
pub fn put(s: &mut Store, path: &str, screen: &str, colors: Option<&Colors>, quiet: bool) -> Result<(), String> {
    let mut look = s.look();
    if !screen.is_empty() {
        if path.is_empty() { look.screens.remove(screen); } else { look.screens.insert(screen.into(), path.into()); }
    } else {
        look.screens.clear();
        look.wallpaper = path.into();
        // Colours that came from a wallpaper have none of their own.
        if path.is_empty() && look.theme.starts_with("wall-") {
            look.theme = theme::DEFAULT.into();
        }
        if let Some(colors) = colors {
            look.theme = packs::save_auto(&theme::folders(), "From the wallpaper", colors)?;
        }
    }
    if quiet { s.wear_quietly(&look) } else { s.set_look("Wallpaper", &look) }
}

/// Another one from the folder, by chance.
pub fn next(s: &mut Store, quiet: bool) -> Result<String, String> {
    let now = s.look().wallpaper;
    let all: Vec<String> = mine(&s.wallpaper_folder()).into_iter().map(|f| f.at).filter(|p| *p != now).collect();
    let nanos = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.subsec_nanos() as usize);
    let pick = all.get(nanos / 1000 % all.len().max(1)).ok_or_else(|| format!("there is nothing else in {}", s.wallpaper_folder().display()))?.clone();
    wear(s, &pick, "", quiet).map(|()| pick)
}

/// A theme that looks like this file.
pub fn draft(path: &str) -> Result<Draft, String> {
    let title: String = Path::new(path).file_stem().map(|s| s.to_string_lossy().replace(['-', '_'], " ")).unwrap_or_default().chars().take(30).collect();
    // A theme holds pictures; a moving one is there as its still.
    let still = make_still(path)?;
    Ok(Draft { name: String::new(), title, colors: packs::complete(&extract::from_file(Path::new(path))?), effect: "none".into(), logo: String::new(), wallpapers: vec![], wallpaper: still.display().to_string(), mark: vec![] })
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn reads_answers() {
        let html = r#"<a title="Cute Fox live wallpaper" href=/cute-fox> <source srcset=/i/c/546x308/media/2956/cute-fox.jpg.webp type=image/webp></a><a title="Bad" href=/x><img src=/media/9"x/y.jpg></a><a title="None">"#;
        let f = motion(html);
        assert_eq!((f.len(), f[0].at.as_str(), f[0].small.as_str(), f[0].words.as_str()), (1, "https://motionbgs.com/dl/hd/2956#cute-fox", "https://motionbgs.com/i/c/546x308/media/2956/cute-fox.jpg", "Cute Fox"));
        let post = |r: &str, u: &str| json!({ "rating": r, "files": { "original": { "url": u, "width": 3840, "height": 2160 }, "sample": { "jpg": "https://static1.e926.net/s.jpg" } } });
        let f = furry(&json!([post("s", "https://static1.e926.net/a.png"), post("e", "https://static1.e926.net/b.png"), post("s", "https://static1.e926.net/c.webm")]));
        assert_eq!((f.len(), f[0].words.as_str()), (1, "3840x2160"));
    }

    #[test]
    fn says_how_far_and_what_went_wrong() {
        let two = "HTTP/2 302 \r\ncontent-length: 12\r\nlocation: x\r\n\r\nHTTP/2 200 \r\nContent-Length: 5000\r\n\r\n";
        assert_eq!((length(two), length("HTTP/2 302\r\ncontent-length: 12\r\n\r\nHTTP/2 200\r\n"), length("")), (Some(5000), None, None));
        assert!(wrong(b"curl: (6) Could not resolve host: wallhaven.cc\n").contains("network"));
        assert_eq!(wrong(b"curl: (22) The requested URL returned error: 404"), "(22) The requested URL returned error: 404");
    }

    #[test]
    fn only_what_can_be_shown_is_worn() {
        let dir = std::env::temp_dir().join(format!("den-walls-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let (good, bad) = (dir.join("good.png"), dir.join("bad.jpg"));
        image::RgbImage::from_pixel(64, 36, image::Rgb([240, 130, 30])).save(&good).unwrap();
        std::fs::write(&bad, "<html>").unwrap();
        let [good, bad] = [good, bad].map(|p| p.display().to_string());
        assert_eq!(ready(&good, false), Ok(None));
        assert!(ready(&good, true).is_ok_and(|c| c.is_some_and(|c| c.len() > 10)));
        assert_eq!(ready(&bad, false), Err("bad.jpg is broken, or no picture".into()));
        assert!(ready("/nowhere.png", false).unwrap_err().contains("not there"));
        assert_eq!(ready("", true), Ok(None));
        let d = draft(&good).unwrap();
        assert_eq!((d.title.as_str(), d.wallpaper.as_str()), ("good", good.as_str()));
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn only_known_places() {
        for bad in ["http://wallhaven.cc/x", "https://evil.example/x", "https://wallhaven.cc.evil.example/", "file:///etc/passwd"] {
            assert!(curl(bad, &[], &[], &mut || true).is_err(), "{bad}");
        }
        let at = |a: &str| place(a, Path::new("/w")).display().to_string();
        assert_eq!((at("https://motionbgs.com/dl/hd/2956#cute-fox"), at("https://w.wallhaven.cc/full/ab/wallhaven-ab.jpg"), at("/a/b.png")), ("/w/cute-fox.mp4".into(), "/w/wallhaven-ab.jpg".into(), "/a/b.png".into()));
        assert_eq!(still("/a/fox.mp4"), PathBuf::from("/a/.fox.mp4.jpg"));
    }
}
