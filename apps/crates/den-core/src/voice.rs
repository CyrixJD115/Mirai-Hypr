//! A voice for the desktop, made on this computer by a program that is there
//! already: eSpeak NG, or Piper with a model of the user's.

use crate::settings::Store;
use std::path::PathBuf;
use std::process::{Command, Stdio};

fn on_path(name: &str) -> Option<PathBuf> {
    std::env::split_paths(&std::env::var_os("PATH")?).map(|d| d.join(name)).find(|p| p.is_file())
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Engine {
    Espeak,
    Piper,
}

fn piper() -> Option<PathBuf> {
    // Plain `piper` is also the name of a program for mice.
    on_path("piper-tts")
}

/// The one to use, or why there is none.
pub fn engine(wanted: &str, name: &str, espeak: bool, piper: bool) -> Result<Engine, String> {
    let model = name.ends_with(".onnx");
    match wanted {
        "off" => Err("the voice is switched off".into()),
        "piper" if !piper => Err("Piper is not installed; the package is piper-tts, from the AUR".into()),
        "piper" if !model => Err("Piper needs a voice: put the path of a .onnx file under 'Which voice'".into()),
        "piper" => Ok(Engine::Piper),
        "auto" if piper && model => Ok(Engine::Piper),
        _ if espeak => Ok(Engine::Espeak),
        _ => Err("no voice is installed yet. In a terminal: sudo pacman -S espeak-ng".into()),
    }
}

pub fn found(s: &Store) -> Result<Engine, String> {
    let text = |id| s.get(id).as_str().unwrap_or_default().trim().to_owned();
    engine(&text("desktop:voice"), &text("desktop:voiceName"), on_path("espeak-ng").is_some(), piper().is_some())
}

/// A file that goes away again.
struct Kept(PathBuf);

impl Drop for Kept {
    fn drop(&mut self) {
        let _ = std::fs::remove_file(&self.0);
    }
}

/// Says it, and waits until it is said.
pub fn say(s: &Store, words: &str) -> Result<(), String> {
    use std::io::Write;
    let speed = s.get("desktop:voiceSpeed").as_f64().unwrap_or(1.0).clamp(0.5, 2.0);
    let name = s.get("desktop:voiceName").as_str().unwrap_or_default().trim().to_owned();
    let volume = s.get("desktop:soundVolume").as_f64().unwrap_or(0.5).clamp(0.0, 1.0);
    let engine = found(s)?;
    let dir = std::env::var_os("XDG_RUNTIME_DIR").map_or_else(std::env::temp_dir, PathBuf::from);
    let file = Kept(dir.join(format!("furarchy-voice-{}.wav", std::process::id())));
    let file = &file.0;
    let mut make = match engine {
        Engine::Espeak => {
            let mut c = Command::new("espeak-ng");
            let name = if name.is_empty() || name.ends_with(".onnx") { "en-gb" } else { &name };
            c.args(["-v", name, "-p", "38", "-s", &format!("{:.0}", 158.0 * speed), "-w"]).arg(file).arg("--stdin");
            c
        }
        Engine::Piper => {
            let mut c = Command::new(piper().ok_or("Piper is gone")?);
            let model = name.strip_prefix("~/").map_or_else(|| PathBuf::from(&name), |r| PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(r));
            c.arg("--model").arg(model).args(["--length_scale", &format!("{:.2}", 1.0 / speed)]).arg("--output_file").arg(file);
            c
        }
    };
    let mut child = make.stdin(Stdio::piped()).stdout(Stdio::null()).stderr(Stdio::piped()).spawn().map_err(|e| format!("the voice: {e}"))?;
    child.stdin.take().ok_or("no way in")?.write_all(words.as_bytes()).map_err(|e| e.to_string())?;
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if !out.status.success() || !file.is_file() {
        return Err(format!("the voice said: {}", String::from_utf8_lossy(&out.stderr).lines().last().unwrap_or("nothing")));
    }
    let played = Command::new("pw-play").arg(format!("--volume={volume:.2}")).arg(file).status().map_err(|e| format!("pw-play: {e}"))?;
    if played.success() { Ok(()) } else { Err("the sound could not be played".into()) }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn takes_the_voice_there_is() {
        assert_eq!(engine("auto", "", true, true), Ok(Engine::Espeak));
        assert_eq!(engine("auto", "a.onnx", true, true), Ok(Engine::Piper));
        assert_eq!(engine("espeak", "a.onnx", true, true), Ok(Engine::Espeak));
        assert!(engine("piper", "", true, true).is_err_and(|e| e.contains(".onnx")));
        assert!(engine("auto", "a.onnx", false, false).is_err_and(|e| e.contains("espeak-ng")));
        assert!(engine("off", "", true, true).is_err());
    }
}
