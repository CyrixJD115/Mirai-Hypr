//! Pawprint: take a picture of the screen, mark it up, frame it.

mod app;
mod paint;

use image::RgbaImage;
use std::io::Write;
use std::path::PathBuf;
use std::process::{Command, ExitCode, Stdio};

const HELP: &str = "\
pawprint: pictures of the screen

  pawprint                choose an area, then mark it up
  pawprint window         the active window
  pawprint screen         the screen in use
  pawprint open FILE      a picture you have
  pawprint words          choose an area and copy the text in it

  Saved pictures go to ~/Pictures/Screenshots.
";

fn run(program: &str, args: &[&str]) -> Result<Vec<u8>, String> {
    let out = Command::new(program).args(args).stdin(Stdio::null()).output().map_err(|e| format!("{program}: {e}"))?;
    if out.status.success() { Ok(out.stdout) } else { Err(String::from_utf8_lossy(&out.stderr).trim().to_owned()) }
}

fn grim(args: &[&str]) -> Result<RgbaImage, String> {
    let png = run("grim", &[args, &["-t", "png", "-l", "1", "-"]].concat())?;
    image::load_from_memory(&png).map(|i| i.to_rgba8()).map_err(|e| e.to_string())
}

/// `Ok(None)` when nothing was chosen.
fn area() -> Result<Option<RgbaImage>, String> {
    let p = den_core::theme::palette();
    let clear = |c: &str, a: &str| format!("{}{a}", c.get(..7).unwrap_or("#000000"));
    // Windows can be chosen with one click.
    let windows = den_core::hypr::json("clients").unwrap_or_default();
    let monitors = den_core::hypr::json("monitors")?;
    let monitors: Vec<_> = monitors.as_array().into_iter().flatten().collect();
    let shown: Vec<_> = monitors.iter().map(|m| m["activeWorkspace"]["id"].clone()).collect();
    // Left, top and width, as large as they are on the desk.
    let screens: Vec<(f64, f64, f64)> = monitors.iter().map(|m| {
        let n = |k: &str| m[k].as_f64().unwrap_or(0.0);
        (n("x"), n("y"), if n("transform") as i64 % 2 == 1 { n("height") } else { n("width") } / n("scale").max(0.1))
    }).collect();
    // The picture comes first: open menus stay in it, and the chooser can't get into it.
    let all = grim(&[])?;
    let boxes: String = windows.as_array().into_iter().flatten().filter(|c| shown.contains(&c["workspace"]["id"]) && c["hidden"] != true).map(|c| format!("{},{} {}x{}\n", c["at"][0], c["at"][1], c["size"][0], c["size"][1])).collect();
    let mut child = Command::new("slurp")
        .args(["-b", &clear(&p.ink, "88"), "-c", &clear(&p.accent, "FF"), "-B", &clear(&p.accent, "18"), "-s", "#00000000", "-w", "2"])
        .stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().map_err(|e| format!("slurp: {e}"))?;
    child.stdin.take().ok_or("no way in")?.write_all(boxes.as_bytes()).map_err(|e| e.to_string())?;
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    let place = String::from_utf8_lossy(&out.stdout).trim().to_owned();
    if !out.status.success() || place.is_empty() {
        return Ok(None);
    }
    let place = numbers(&place).ok_or("the chosen area makes no sense")?;
    let left = screens.iter().map(|s| s.0).fold(f64::MAX, f64::min);
    let top = screens.iter().map(|s| s.1).fold(f64::MAX, f64::min);
    let wide = screens.iter().map(|s| s.0 + s.2).fold(f64::MIN, f64::max) - left;
    let (x, y, w, h) = cut(place, (left, top), f64::from(all.width()) / wide.max(1.0), all.dimensions());
    Ok(Some(image::imageops::crop_imm(&all, x, y, w, h).to_image()))
}

/// slurp's `X,Y WxH`.
fn numbers(place: &str) -> Option<[f64; 4]> {
    let all: Vec<f64> = place.split([',', ' ', 'x']).map(str::parse).collect::<Result<_, _>>().ok()?;
    all.try_into().ok()
}

/// A place on the desk as pixels of the picture of the whole desk.
fn cut(p: [f64; 4], from: (f64, f64), scale: f64, size: (u32, u32)) -> (u32, u32, u32, u32) {
    let at = |v: f64, max: u32| (v * scale).round().clamp(0.0, f64::from(max)) as u32;
    let (x, y) = (at(p[0] - from.0, size.0 - 1), at(p[1] - from.1, size.1 - 1));
    (x, y, (at(p[0] - from.0 + p[2], size.0) - x).max(1), (at(p[1] - from.1 + p[3], size.1) - y).max(1))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn areas_on_any_screen() {
        assert_eq!(numbers("-1920,30 640x480"), Some([-1920.0, 30.0, 640.0, 480.0]));
        assert_eq!(numbers("nothing"), None);
        // A screen to the left of the first, all drawn at twice the size.
        assert_eq!(cut([-1920.0, 30.0, 640.0, 480.0], (-1920.0, 0.0), 2.0, (7680, 2160)), (0, 60, 1280, 960));
        // Over the edge stays inside, and is never nothing.
        assert_eq!(cut([1900.0, 1070.0, 100.0, 100.0], (0.0, 0.0), 1.0, (1920, 1080)), (1900, 1070, 20, 10));
        assert_eq!(cut([5000.0, 0.0, 1.0, 1.0], (0.0, 0.0), 1.0, (1920, 1080)), (1919, 0, 1, 1));
    }
}

fn window() -> Result<RgbaImage, String> {
    let w = den_core::hypr::json("activewindow")?;
    if w["at"].is_null() {
        return Err("there is no window".into());
    }
    grim(&["-g", &format!("{},{} {}x{}", w["at"][0], w["at"][1], w["size"][0], w["size"][1])])
}

fn screen() -> Result<RgbaImage, String> {
    let all = den_core::hypr::json("monitors")?;
    let name = all.as_array().into_iter().flatten().find(|m| m["focused"] == true).and_then(|m| m["name"].as_str()).ok_or("there is no screen")?;
    grim(&["-o", name])
}

fn png(im: &RgbaImage) -> Result<Vec<u8>, String> {
    let mut out = std::io::Cursor::new(vec![]);
    im.write_to(&mut out, image::ImageFormat::Png).map_err(|e| e.to_string())?;
    Ok(out.into_inner())
}

fn feed(program: &str, args: &[&str], data: &[u8]) -> Result<Vec<u8>, String> {
    let mut child = Command::new(program).args(args).stdin(Stdio::piped()).stdout(if program == "wl-copy" { Stdio::null() } else { Stdio::piped() }).stderr(Stdio::null()).spawn().map_err(|e| format!("{program}: {e}"))?;
    child.stdin.take().ok_or("no way in")?.write_all(data).map_err(|e| e.to_string())?;
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if out.status.success() { Ok(out.stdout) } else { Err(format!("{program} did not work")) }
}

pub fn copy(im: &RgbaImage) -> Result<(), String> {
    feed("wl-copy", &["--type", "image/png"], &png(im)?).map(|_| ())
}

/// The words in a picture, read by tesseract on this computer.
pub fn words(im: &RgbaImage) -> Result<String, String> {
    // It reads small letters better when they are larger.
    let big = image::imageops::resize(im, im.width() * 2, im.height() * 2, image::imageops::FilterType::Triangle);
    let text = String::from_utf8_lossy(&feed("tesseract", &["-", "-"], &png(&big)?)?).trim().to_owned();
    if text.is_empty() { return Err("there are no words that can be read".into()) }
    feed("wl-copy", &["--type", "text/plain"], text.as_bytes())?;
    Ok(text)
}

pub fn save(im: &RgbaImage) -> Result<PathBuf, String> {
    let dir = std::env::var_os("HOME").map(PathBuf::from).ok_or("there is no home")?.join("Pictures/Screenshots");
    std::fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let now = String::from_utf8_lossy(&run("date", &["+%Y-%m-%d_%H-%M-%S"])?).trim().to_owned();
    let file = (1..).map(|n| dir.join(if n == 1 { format!("{now}.png") } else { format!("{now}_{n}.png") })).find(|f| !f.exists()).expect("endless");
    std::fs::write(&file, png(im)?).map_err(|e| format!("{}: {e}", file.display()))?;
    Ok(file)
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let picture = match args.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        [] | ["area"] => area(),
        ["window"] => window().map(Some),
        ["screen"] => screen().map(Some),
        ["open", file] => image::open(file).map(|i| Some(i.to_rgba8())).map_err(|e| format!("{file}: {e}")),
        ["words"] => area().and_then(|i| {
            if let Some(i) = i {
                let text = words(&i)?;
                let _ = run("notify-send", &["-a", "Pawprint", "Copied", "--", &text]);
            }
            Ok(None)
        }),
        _ => {
            print!("{HELP}");
            return ExitCode::SUCCESS;
        }
    };
    let done = picture.and_then(|p| p.map_or(Ok(()), |p| app::run(p).map_err(|e| e.to_string())));
    if let Err(e) = done {
        eprintln!("pawprint: {e}");
        let _ = run("notify-send", &["-a", "Pawprint", "That did not work", "--", &e]);
        return ExitCode::FAILURE;
    }
    ExitCode::SUCCESS
}
