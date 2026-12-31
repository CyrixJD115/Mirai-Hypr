//! Small versions of wallpapers for the window, kept in `~/.cache/den`.

use std::hash::{DefaultHasher, Hash, Hasher};
use std::path::{Path, PathBuf};

const WIDTH: u32 = 560;

fn cache() -> Option<PathBuf> {
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    Some(set("XDG_CACHE_HOME").or_else(|| set("HOME").map(|h| h.join(".cache")))?.join("den"))
}

/// Width, height and pixels, ready for the window.
pub fn load(path: &Path) -> Result<(u32, u32, Vec<u8>), String> {
    let p = image::load_from_memory(&jpeg(path)?).map_err(|e| format!("{}: {e}", path.display()))?;
    let p = if p.width() > WIDTH * 2 { p.thumbnail(WIDTH, WIDTH) } else { p }.into_rgba8();
    Ok((p.width(), p.height(), p.into_raw()))
}

/// One from the net, kept for the next time.
fn far(url: &str) -> Result<Vec<u8>, String> {
    let mut h = DefaultHasher::new();
    url.hash(&mut h);
    let kept = cache().map(|d| d.join(format!("net-{:016x}", h.finish())));
    if let Some(data) = kept.as_ref().and_then(|k| std::fs::read(k).ok()) {
        return Ok(data);
    }
    let data = den_core::walls::small(url)?;
    if let Some(k) = kept {
        let _ = den_core::desktop::write(&k, &data);
    }
    Ok(data)
}

fn jpeg(path: &Path) -> Result<Vec<u8>, String> {
    let name = path.to_string_lossy();
    if name.starts_with("https://") {
        return far(&name);
    }
    if den_core::walls::is_live(&name) {
        return jpeg(&den_core::walls::make_still(&name)?);
    }
    let fail = |e: &dyn std::fmt::Display| format!("{}: {e}", path.display());
    let changed = path.metadata().and_then(|m| m.modified()).map_err(|e| fail(&e))?;
    let mut h = DefaultHasher::new();
    (path, changed, WIDTH).hash(&mut h);
    let kept = cache().map(|d| d.join(format!("{:016x}.jpg", h.finish())));
    if let Some(data) = kept.as_ref().and_then(|k| std::fs::read(k).ok()) {
        return Ok(data);
    }
    // By content, not by name: many pictures have the wrong ending.
    let reader = image::ImageReader::open(path).and_then(|r| r.with_guessed_format()).map_err(|e| fail(&e))?;
    let picture = reader.decode().map_err(|e| fail(&e))?.thumbnail(WIDTH, WIDTH).into_rgb8();
    let mut out = std::io::Cursor::new(vec![]);
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 85).encode_image(&picture).map_err(|e| fail(&e))?;
    if let Some(k) = kept {
        let _ = den_core::desktop::write(&k, out.get_ref()); // only a cache
    }
    Ok(out.into_inner())
}
