//! Wallpapers: the user's folder, and places to find more.

use serde::Serialize;
use serde_json::Value;
use std::path::{Path, PathBuf};
use std::process::Command;

#[derive(Clone, Copy, PartialEq, Eq, Debug, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum Source {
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

const AGENT: &str = "den-wallpapers/0.1";
const HOSTS: [&str; 6] = ["wallhaven.cc", "w.wallhaven.cc", "th.wallhaven.cc", "motionbgs.com", "static1.e926.net", "static1.e621.net"];

pub fn is_live(path: &str) -> bool {
    ends(path, &["mp4", "webm", "mkv", "gif"])
}

fn ends(path: &str, with: &[&str]) -> bool {
    Path::new(path).extension().and_then(|e| e.to_str()).is_some_and(|e| with.iter().any(|w| e.eq_ignore_ascii_case(w)))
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
        let out = Command::new("ffmpeg").args(["-v", "error", "-y", "-ss", "0.5", "-i"]).arg(path).args(["-frames:v", "1", "-q:v", "3"]).arg(&to).output().map_err(|e| format!("ffmpeg: {e}"))?;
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

/// Something from one of the places above, never from anywhere else.
fn curl(url: &str, data: &[(&str, &str)], more: &[&str]) -> Result<Vec<u8>, String> {
    if !host(url).is_some_and(|h| HOSTS.contains(&h) || h == "e926.net") {
        return Err(format!("{url} is not a place for wallpapers"));
    }
    let mut c = Command::new("curl");
    c.args(["-sSfL", "--proto", "=https", "--proto-redir", "=https", "--max-redirs", "3", "--connect-timeout", "10", "-A", AGENT]).args(more);
    if !data.is_empty() {
        c.arg("-G");
        c.args(data.iter().flat_map(|(k, v)| ["--data-urlencode".to_owned(), format!("{k}={v}")]));
    }
    let out = c.args(["--", url]).output().map_err(|e| format!("curl: {e}"))?;
    if out.status.success() { Ok(out.stdout) } else { Err(String::from_utf8_lossy(&out.stderr).trim().trim_start_matches("curl: ").to_owned()) }
}

fn quick(url: &str, data: &[(&str, &str)]) -> Result<Vec<u8>, String> {
    curl(url, data, &["--max-time", "25", "--max-filesize", "20000000"])
}

pub fn small(url: &str) -> Result<Vec<u8>, String> {
    quick(url, &[])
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

/// Bring it into the folder and answer the file.
pub fn get(at: &str, folder: &Path) -> Result<PathBuf, String> {
    if !at.starts_with("https://") {
        return Ok(at.into());
    }
    let (url, name) = at.split_once('#').map_or((at, at.rsplit('/').next().unwrap_or("wallpaper").to_owned()), |(u, n)| (u, format!("{n}.mp4")));
    let name: String = name.chars().filter(|c| c.is_ascii_alphanumeric() || "-_.".contains(*c)).collect();
    let to = folder.join(name.trim_start_matches('.'));
    if to.is_file() {
        return Ok(to);
    }
    std::fs::create_dir_all(folder).map_err(|e| format!("{}: {e}", folder.display()))?;
    let part = to.with_file_name(format!(".{name}.part"));
    let result = curl(url, &[], &["--max-time", "600", "--max-filesize", "600000000", "-o", &part.to_string_lossy()]);
    let kind = std::fs::File::open(&part).ok().and_then(|mut f| { let mut b = [0; 12]; std::io::Read::read_exact(&mut f, &mut b).ok().map(|()| b) });
    // An error page is no wallpaper, whatever it is called.
    let fine = kind.is_some_and(|b| b.starts_with(b"\x89PNG") || b.starts_with(b"\xFF\xD8\xFF") || b.starts_with(b"RIFF") || b.starts_with(b"GIF8") || &b[4..8] == b"ftyp" || b.starts_with(b"\x1A\x45\xDF\xA3"));
    if let Err(e) = result.and_then(|_| if fine { Ok(()) } else { Err("what came is no picture or video".into()) }).and_then(|()| std::fs::rename(&part, &to).map_err(|e| e.to_string())) {
        let _ = std::fs::remove_file(&part);
        return Err(e);
    }
    Ok(to)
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
    fn only_known_places() {
        for bad in ["http://wallhaven.cc/x", "https://evil.example/x", "https://wallhaven.cc.evil.example/", "file:///etc/passwd"] {
            assert!(curl(bad, &[], &[]).is_err(), "{bad}");
        }
        assert_eq!(still("/a/fox.mp4"), PathBuf::from("/a/.fox.mp4.jpg"));
    }
}
