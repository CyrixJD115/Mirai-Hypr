//! Where pictures go: into a file, or to the clipboard.

use image::RgbaImage;
use std::path::PathBuf;

pub fn png(im: &RgbaImage) -> Result<Vec<u8>, String> {
    let mut out = std::io::Cursor::new(vec![]);
    im.write_to(&mut out, image::ImageFormat::Png).map_err(|e| e.to_string())?;
    Ok(out.into_inner())
}

pub fn copy(im: &RgbaImage) -> Result<(), String> {
    crate::feed("wl-copy", &["--type", "image/png"], &png(im)?).map(|_| ())
}

pub fn copy_words(text: &str) -> Result<(), String> {
    crate::feed("wl-copy", &["--type", "text/plain"], text.as_bytes()).map(|_| ())
}

/// Under a name of its own, never over another file. `title` is what it shows.
pub fn save(im: &RgbaImage, _title: &str) -> Result<PathBuf, String> {
    let dir = crate::Choices::read().folder;
    std::fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let now = String::from_utf8_lossy(&crate::run("date", &["+%Y-%m-%d_%H-%M-%S"])?).trim().to_owned();
    let file = (1..).map(|n| dir.join(if n == 1 { format!("{now}.png") } else { format!("{now}_{n}.png") })).find(|f| !f.exists()).expect("endless");
    std::fs::write(&file, png(im)?).map_err(|e| format!("{}: {e}", file.display()))?;
    Ok(file)
}
