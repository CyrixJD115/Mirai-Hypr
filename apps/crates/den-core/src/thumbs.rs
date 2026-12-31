//! Small versions of pictures for the windows, kept in `~/.cache/den`. Nobody
//! needs a whole wallpaper in memory to show it as large as a stamp.

use std::hash::{DefaultHasher, Hash, Hasher};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

/// Enough for a card, also where the desktop is scaled.
pub const WIDTH: u32 = 560;
/// Made at the same time. Reading a large picture keeps a whole core busy.
const TOGETHER: usize = 4;

fn cache() -> Option<PathBuf> {
    if cfg!(test) {
        return Some(std::env::temp_dir().join(format!("den-cache-{}", std::process::id())));
    }
    let set = |k| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    Some(set("XDG_CACHE_HOME").or_else(|| set("HOME").map(|h| h.join(".cache")))?.join("den"))
}

fn far(path: &str) -> bool {
    path.starts_with("https://")
}

/// Where the small version of a file is, or will be. A changed file has another one.
fn place(path: &str, width: u32) -> Option<PathBuf> {
    let mut h = DefaultHasher::new();
    if far(path) {
        (path, width).hash(&mut h);
    } else {
        let still = if crate::walls::is_live(path) { crate::walls::still(path) } else { path.into() };
        (&still, still.metadata().and_then(|m| m.modified()).ok()?, width).hash(&mut h);
    }
    Some(cache()?.join(format!("{:016x}.jpg", h.finish())))
}

/// The small version, if it was made before.
pub fn kept(path: &str, width: u32) -> Option<PathBuf> {
    place(path, width).filter(|p| p.is_file())
}

/// The small version as a JPEG, made now if there is none.
fn jpeg(path: &str, width: u32) -> Result<Vec<u8>, String> {
    if let Some(data) = kept(path, width).and_then(|k| std::fs::read(k).ok()) {
        return Ok(data);
    }
    let fail = |e: &dyn std::fmt::Display| format!("{path}: {e}");
    // By content, not by name: many pictures have the wrong ending.
    let picture = if far(path) {
        image::load_from_memory(&crate::walls::small(path)?)
    } else {
        let still = crate::walls::make_still(path)?;
        image::ImageReader::open(&still).and_then(|r| r.with_guessed_format()).map_err(|e| fail(&e))?.decode()
    };
    let picture = picture.map_err(|e| fail(&e))?;
    let picture = if picture.width().max(picture.height()) > width { picture.thumbnail(width, width) } else { picture }.into_rgb8();
    let mut out = std::io::Cursor::new(vec![]);
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 85).encode_image(&picture).map_err(|e| fail(&e))?;
    if let Some(to) = place(path, width) {
        let _ = crate::desktop::write(&to, out.get_ref()); // only a cache
    }
    Ok(out.into_inner())
}

/// The file with the small version, made now if there is none. Takes a moment.
pub fn small(path: &str, width: u32) -> Result<PathBuf, String> {
    if let Some(k) = kept(path, width) {
        return Ok(k);
    }
    jpeg(path, width)?;
    kept(path, width).ok_or_else(|| "small pictures cannot be kept in ~/.cache/den".into())
}

/// Width, height and pixels, for a window that draws them itself.
pub fn load(path: &str) -> Result<(u32, u32, Vec<u8>), String> {
    let p = image::load_from_memory(&jpeg(path, WIDTH)?).map_err(|e| format!("{path}: {e}"))?.into_rgba8();
    Ok((p.width(), p.height(), p.into_raw()))
}

#[derive(Default)]
struct Waiting {
    /// The last is made first: that is what is being looked at.
    all: Vec<(String, u32)>,
    busy: usize,
}

type Tell = dyn Fn(&str, u32, Result<PathBuf, String>) + Send + Sync;

/// Makes small versions beside everything else, a few at a time, and tells of
/// each. While nothing is wanted no thread is there.
#[derive(Clone)]
pub struct Queue {
    waiting: Arc<Mutex<Waiting>>,
    tell: Arc<Tell>,
}

impl Queue {
    pub fn new(tell: impl Fn(&str, u32, Result<PathBuf, String>) + Send + Sync + 'static) -> Self {
        Self { waiting: Arc::default(), tell: Arc::new(tell) }
    }

    fn lock(&self) -> MutexGuard<'_, Waiting> {
        self.waiting.lock().unwrap_or_else(PoisonError::into_inner)
    }

    pub fn want(&self, path: &str, width: u32) {
        let mut w = self.lock();
        w.all.retain(|(p, n)| p != path || *n != width);
        w.all.push((path.to_owned(), width));
        if w.busy < TOGETHER {
            w.busy += 1;
            let me = self.clone();
            std::thread::spawn(move || me.work());
        }
    }

    /// It went out of sight before its turn came.
    pub fn forget(&self, path: &str) {
        self.lock().all.retain(|(p, _)| p != path);
    }

    fn work(&self) {
        loop {
            let next = {
                let mut w = self.lock();
                let next = w.all.pop();
                w.busy -= usize::from(next.is_none());
                next.ok_or(w.busy)
            };
            let (path, width) = match next {
                Ok(next) => next,
                Err(others) => {
                    if others == 0 {
                        // Whole wallpapers were unpacked here: about 100 MB that the C library would keep.
                        // SAFETY: it only gives back what nobody uses.
                        unsafe { libc::malloc_trim(0) };
                    }
                    return;
                }
            };
            // A picture that breaks its reader must not take the others along.
            let made = std::panic::catch_unwind(|| small(&path, width)).unwrap_or_else(|_| Err(format!("{path} cannot be read")));
            (self.tell)(&path, width, made);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc;
    use std::time::Duration;

    #[test]
    fn small_ones_are_made_once_and_told_of() {
        let dir = std::env::temp_dir().join(format!("den-thumbs-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let large = dir.join("wide.png").display().to_string();
        image::RgbImage::from_pixel(1600, 900, image::Rgb([200, 40, 90])).save(&large).unwrap();
        // Many have the wrong ending.
        let wrong = dir.join("wrong.jpg").display().to_string();
        image::RgbImage::new(40, 20).save_with_format(&wrong, image::ImageFormat::Png).unwrap();
        let bad = dir.join("bad.png").display().to_string();
        std::fs::write(&bad, "no picture").unwrap();

        let (send, hear) = mpsc::channel();
        let q = Queue::new(move |p, _, r| send.send((p.to_owned(), r)).unwrap());
        for p in [&large, &wrong, &bad] {
            q.want(p, WIDTH);
        }
        for _ in 0..3 {
            let (path, made) = hear.recv_timeout(Duration::from_secs(20)).unwrap();
            if path == bad {
                assert!(made.is_err());
                continue;
            }
            let made = made.unwrap();
            assert_eq!(kept(&path, WIDTH).as_ref(), Some(&made));
            // One that is small already stays as it is.
            assert_eq!(image::image_dimensions(&made).unwrap(), if path == large { (560, 315) } else { (40, 20) });
            std::fs::remove_file(made).unwrap();
        }
        assert!(small(&large, 200).is_ok_and(|p| image::image_dimensions(&p).unwrap().0 == 200 && std::fs::remove_file(p).is_ok()));
        std::fs::remove_dir_all(&dir).unwrap();
        std::fs::remove_dir_all(cache().unwrap()).unwrap();
    }
}
