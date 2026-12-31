//! How a piece of the screen is recorded: what wf-recorder is told.

use super::Sound;
use crate::choice::Video;
use crate::desk::{Desk, Place, Screen};
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

/// A piece of one screen. A film over several has one for each.
#[derive(Clone, PartialEq, Debug)]
pub struct Piece {
    pub screen: String,
    pub place: Place,
    pub scale: f64,
    /// All of its screen.
    whole: bool,
}

impl Piece {
    pub fn pixels(&self) -> (u32, u32) {
        ((self.place.w * self.scale).round() as u32, (self.place.h * self.scale).round() as u32)
    }
}

/// How long a side may be so that it is a whole and even number of pixels: encoders
/// take no others.
fn even(long: f64, scale: f64) -> f64 {
    let long = long.floor();
    let fits = |l: &f64| {
        let pixels = l * scale / 2.0;
        (pixels - pixels.round()).abs() < 0.01
    };
    (0..60).map(|less| long - f64::from(less)).take_while(|l| *l > 0.0).find(fits).unwrap_or(long)
}

/// What of the screens is within a place, piece by piece.
pub fn pieces(desk: &Desk, place: Place) -> Result<Vec<Piece>, String> {
    let piece = |s: &Screen| {
        let seen = place.within(&s.place)?;
        if seen == s.place {
            return Some(Piece { screen: s.name.clone(), place: seen, scale: s.scale, whole: true });
        }
        let (x, y) = (seen.x.ceil(), seen.y.ceil());
        let (w, h) = (even(seen.x + seen.w - x, s.scale), even(seen.y + seen.h - y, s.scale));
        // Less than this no encoder takes, and nobody means.
        (w * s.scale >= 16.0 && h * s.scale >= 16.0).then(|| Piece { screen: s.name.clone(), place: Place { x, y, w, h }, scale: s.scale, whole: false })
    };
    let all: Vec<Piece> = desk.screens.iter().filter_map(piece).collect();
    if all.is_empty() { Err("that is too small for a film, or on no screen".into()) } else { Ok(all) }
}

/// Who does the hard work.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub enum Way {
    /// The graphics chip, by its file; with its small encoder, which Intel's have.
    Chip(PathBuf, bool),
    Processor,
}

/// The ways worth trying, the best first.
pub fn ways(pieces: &[Piece], video: Video) -> Vec<Way> {
    // A GIF is made from as clear a film as there can be, which chips cannot make. They
    // also have a largest and a smallest size.
    let fits = pieces.iter().map(Piece::pixels).all(|(w, h)| (128..=4096).contains(&w) && (128..=4096).contains(&h));
    let mut all = vec![];
    if fits && !moving(video) {
        let mut chips: Vec<PathBuf> = std::fs::read_dir("/dev/dri").into_iter().flatten().flatten().map(|e| e.path()).filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("renderD"))).collect();
        chips.sort();
        all.extend(chips.into_iter().flat_map(|c| [Way::Chip(c.clone(), true), Way::Chip(c, false)]));
    }
    all.push(Way::Processor);
    all
}

/// Pictures that move, without sound.
pub fn moving(video: Video) -> bool {
    matches!(video, Video::Gif | Video::Webp)
}

/// What wf-recorder is told. `video` is the kind of the file at the end, unless there are several
/// pieces: those are put together anew anyway.
pub fn arguments(piece: &Piece, file: &Path, way: &Way, video: Video, fps: u32, sound: Option<&str>) -> Vec<String> {
    let mut a: Vec<String> = vec!["-y".into(), "-f".into(), file.display().to_string(), "-m".into(), "matroska".into(), "-o".into(), piece.screen.clone()];
    if !piece.whole {
        let p = piece.place;
        a.extend(["-g".into(), format!("{},{} {}x{}", p.x, p.y, p.w, p.h)]);
    }
    // Also while nothing moves. Otherwise the film would end with the last change, and the
    // recorder would wait for the next one before it lets itself be stopped.
    a.push("-D".into());
    if fps > 0 {
        a.extend(["-r".into(), fps.to_string()]);
    }
    let vp9 = video == Video::Webm;
    // Left to itself, wf-recorder says that black is 0 and writes it as 16: every film would be
    // grey. So all of it is said, to who turns the colours and to who writes them down.
    let (turn, space) = match way {
        // In VP9 chips always write down the older way to turn colours.
        Way::Chip(..) if vp9 => ("scale_vaapi=format=nv12:out_range=limited:out_color_matrix=smpte170m", "colorspace=smpte170m"),
        Way::Chip(..) => ("scale_vaapi=format=nv12:out_range=limited:out_color_matrix=bt709:out_color_primaries=bt709:out_color_transfer=bt709", "colorspace=bt709"),
        Way::Processor => ("scale=out_range=limited:out_color_matrix=bt709", "colorspace=bt709"),
    };
    a.extend(["-F".into(), turn.into()]);
    a.extend(["color_range=tv", space, "color_primaries=bt709", "color_trc=bt709"].iter().flat_map(|c| ["-p".into(), (*c).into()]));
    let mut with = |all: &[&str]| a.extend(all.iter().map(|s| (*s).to_owned()));
    match way {
        Way::Chip(chip, small) => {
            with(&["-c", if vp9 { "vp9_vaapi" } else { "h264_vaapi" }, "-d", &chip.display().to_string(), "-b", "0"]);
            if *small {
                with(&["-p", "low_power=1"]);
            }
        }
        Way::Processor if vp9 => with(&["-c", "libvpx-vp9", "-x", "yuv420p", "-p", "deadline=realtime", "-p", "cpu-used=8", "-p", "row-mt=1", "-p", "crf=30", "-p", "b=0"]),
        Way::Processor if moving(video) => with(&["-c", "libx264", "-x", "yuv444p", "-p", "preset=ultrafast", "-p", "crf=14"]),
        Way::Processor => with(&["-c", "libx264", "-x", "yuv420p", "-p", "preset=veryfast", "-p", "crf=20"]),
    }
    if let Some(from) = sound {
        with(&[&format!("--audio={from}"), "-C", if vp9 { "libopus" } else { "aac" }]);
    }
    a
}

/// Where sound comes from, by PipeWire's names. wf-recorder takes one of them; the
/// microphone beside the desktop is recorded on its own.
#[derive(Clone, PartialEq, Debug, Default)]
pub struct Ears {
    pub first: Option<String>,
    pub second: Option<String>,
}

pub fn ears(sound: Sound) -> Result<Ears, String> {
    let ask = |what: &str| {
        let said = crate::run("pactl", &[what]).map_err(|e| format!("the sound cannot be found: {e}. Without sound it works"))?;
        Ok::<_, String>(String::from_utf8_lossy(&said).trim().to_owned())
    };
    let desktop = if sound.desktop { Some(ask("get-default-sink")?).filter(|s| !s.is_empty() && !s.starts_with('@')).map(|s| format!("{s}.monitor")) } else { None };
    let microphone = if sound.microphone {
        // Without one PipeWire gives what is played instead.
        let from = ask("get-default-source")?;
        if from.is_empty() || from.starts_with('@') || from.ends_with(".monitor") {
            return Err("there is no microphone".into());
        }
        Some(from)
    } else {
        None
    };
    Ok(match desktop {
        Some(d) => Ears { first: Some(d), second: microphone },
        None => Ears { first: microphone, second: None },
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn screen(name: &str, x: f64, scale: f64) -> Screen {
        Screen { name: name.into(), place: Place { x, y: 0.0, w: 1000.0, h: 600.0 }, scale, focused: false, rate: 60.0 }
    }

    #[test]
    fn pieces_have_even_sizes_on_every_screen() {
        let desk = Desk { screens: vec![screen("A", -1000.0, 1.0), screen("B", 0.0, 1.5), screen("C", 1000.0, 1.25)], ..Desk::default() };
        let p = |x, y, w, h| pieces(&desk, Place { x, y, w, h });
        assert_eq!(p(-999.5, 10.0, 101.7, 33.0).unwrap()[0].place, Place { x: -999.0, y: 10.0, w: 100.0, h: 32.0 });
        for piece in p(-100.0, 3.0, 1777.0, 333.0).unwrap().iter().chain(&p(1001.0, 5.0, 99.0, 77.0).unwrap()) {
            let (w, h) = piece.pixels();
            assert!(w % 2 == 0 && h % 2 == 0 && w > 80 && h > 80, "{piece:?}");
        }
        let all = p(-1000.0, 0.0, 3000.0, 600.0).unwrap();
        assert!(all.len() == 3 && all.iter().all(|p| p.whole));
        assert!(!arguments(&all[0], Path::new("/x"), &Way::Processor, Video::Mp4, 30, None).contains(&"-g".into()));
        assert!(p(5000.0, 0.0, 100.0, 100.0).is_err() && p(10.0, 10.0, 5.0, 500.0).is_err());
        // Where a corner of the next screen is touched, that corner is left away.
        assert_eq!(p(-500.0, 0.0, 504.0, 100.0).unwrap().len(), 1);
    }

    #[test]
    fn what_the_recorder_is_told() {
        let piece = Piece { screen: "DP-1; rm".into(), place: Place { x: -5.0, y: 7.0, w: 100.0, h: 50.0 }, scale: 1.0, whole: false };
        let a = arguments(&piece, Path::new("/w/0-0.mkv"), &Way::Chip("/dev/dri/renderD128".into(), true), Video::Mp4, 60, Some("sink.monitor"));
        assert_eq!(a.join("|"), "-y|-f|/w/0-0.mkv|-m|matroska|-o|DP-1; rm|-g|-5,7 100x50|-D|-r|60|-F|scale_vaapi=format=nv12:out_range=limited:out_color_matrix=bt709:out_color_primaries=bt709:out_color_transfer=bt709|-p|color_range=tv|-p|colorspace=bt709|-p|color_primaries=bt709|-p|color_trc=bt709|-c|h264_vaapi|-d|/dev/dri/renderD128|-b|0|-p|low_power=1|--audio=sink.monitor|-C|aac");
        let a = arguments(&piece, Path::new("/w/0-0.mkv"), &Way::Processor, Video::Webm, 0, None);
        assert!(a.contains(&"libvpx-vp9".into()) && !a.contains(&"-r".into()) && !a.iter().any(|a| a.starts_with("--audio")));
        assert_eq!(ways(&[piece], Video::Mp4), [Way::Processor], "too low for a chip");
    }
}
