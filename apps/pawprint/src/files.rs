//! Pictures for the window. QML takes them from files, so they lie in memory, in
//! the folder of this session, in formats that cost nothing to write and read.

use image::RgbaImage;
use std::collections::VecDeque;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, PoisonError};

pub struct Files {
    pub dir: PathBuf,
    count: AtomicU64,
    /// The window may still be reading the last ones.
    old: Mutex<VecDeque<PathBuf>>,
}

impl Files {
    pub fn new() -> Result<Self, String> {
        let all = std::env::var_os("XDG_RUNTIME_DIR").map_or_else(std::env::temp_dir, PathBuf::from).join("pawprint");
        // What one left behind that did not end by itself.
        for old in std::fs::read_dir(&all).into_iter().flatten().flatten() {
            let pid = old.file_name().to_str().and_then(|n| n.strip_prefix("w-")?.parse::<u32>().ok());
            if pid.is_some_and(|p| !Path::new("/proc").join(p.to_string()).exists()) {
                let _ = std::fs::remove_dir_all(old.path());
            }
        }
        Self::at(all.join(format!("w-{}", std::process::id())))
    }

    pub fn at(dir: PathBuf) -> Result<Self, String> {
        std::fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
        // Pictures of the screen are nobody else's business.
        let _ = std::fs::set_permissions(&dir, std::os::unix::fs::PermissionsExt::from_mode(0o700));
        Ok(Self { dir, count: AtomicU64::new(0), old: Mutex::default() })
    }

    /// Under a name of its own each time, or Qt shows what it knows by the old one.
    pub fn write(&self, im: &RgbaImage) -> Result<String, String> {
        let n = self.count.fetch_add(1, Ordering::Relaxed);
        let solid = im.pixels().all(|p| p[3] == 255);
        let file = self.dir.join(format!("{n}.{}", if solid { "ppm" } else { "bmp" }));
        std::fs::write(&file, if solid { ppm(im) } else { bmp(im) }).map_err(|e| format!("{}: {e}", file.display()))?;
        Ok(file.display().to_string())
    }

    /// Not shown any more.
    pub fn drop(&self, file: &str) {
        let mut old = self.old.lock().unwrap_or_else(PoisonError::into_inner);
        old.push_back(file.into());
        while old.len() > 12 {
            let _ = old.pop_front().map(std::fs::remove_file);
        }
    }

    pub fn clear(&self) {
        let _ = std::fs::remove_dir_all(&self.dir);
    }
}

fn ppm(im: &RgbaImage) -> Vec<u8> {
    let head = format!("P6\n{} {}\n255\n", im.width(), im.height());
    let mut out = Vec::with_capacity(head.len() + im.len() / 4 * 3);
    out.extend_from_slice(head.as_bytes());
    out.resize(head.len() + im.len() / 4 * 3, 0);
    for (o, p) in out[head.len()..].chunks_exact_mut(3).zip(im.chunks_exact(4)) {
        o.copy_from_slice(&p[..3]);
    }
    out
}

/// With a mask for how solid each pixel is. From the top down.
fn bmp(im: &RgbaImage) -> Vec<u8> {
    const HEAD: usize = 14 + 108;
    let mut out = Vec::with_capacity(HEAD + im.len());
    let put = |out: &mut Vec<u8>, all: &[u32]| all.iter().for_each(|v| out.extend_from_slice(&v.to_le_bytes()));
    out.extend_from_slice(b"BM");
    put(&mut out, &[(HEAD + im.len()) as u32, 0, HEAD as u32]);
    put(&mut out, &[108, im.width(), (im.height() as i32).wrapping_neg() as u32, 1 | 32 << 16, 3, im.len() as u32, 2835, 2835, 0, 0]);
    put(&mut out, &[0x00FF_0000, 0x0000_FF00, 0x0000_00FF, 0xFF00_0000, 0x7352_4742]);
    out.resize(HEAD, 0);
    out.resize(HEAD + im.len(), 0);
    for (o, p) in out[HEAD..].chunks_exact_mut(4).zip(im.chunks_exact(4)) {
        o.copy_from_slice(&[p[2], p[1], p[0], p[3]]);
    }
    out
}
