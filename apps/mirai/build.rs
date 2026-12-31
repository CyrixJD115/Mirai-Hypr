// The shader of the window effects is made from the plugin's own source.
#[allow(dead_code)]
#[path = "../crates/den-core/src/film.rs"]
mod film;

/// Written only when it is another one, or Cargo would build this again each time.
fn films() -> std::path::PathBuf {
    let to = std::path::PathBuf::from(std::env::var_os("OUT_DIR").expect("run from build.rs")).join("effect.frag");
    let new = film::for_qt();
    if std::fs::read(&to).ok().as_deref() != Some(new.as_bytes()) {
        std::fs::write(&to, new).expect("a place to write");
    }
    to
}

// The shell's own effects, emblem and font to read: one file each, never a copy.
fn main() {
    let mut app = rt_build::App::new();
    // The font to read. Not as .ttf, which Rt would load at once: with any font of its own Qt
    // smooths all letters in grey, also on a desktop that has only those of the instruments.
    for cut in ["Light", "Regular", "Medium", "Bold"] {
        app = app.file(format!("../../shell/assets/fonts/SpaceGrotesk-{cut}.ttf"), &format!("art/SpaceGrotesk-{cut}.font"));
    }
    // By a name that is the same in Pawprint, which has these pieces of `qml` too.
    for name in ["backdrop", "picture", "ring", "wave"] {
        app = app.file(format!("qml/{name}.frag"), &format!("art/{name}.frag"));
    }
    app.file("../../shell/shaders/holo.frag.qsb", "art/holo.frag.qsb")
        .file("../../shell/shaders/icon.frag.qsb", "art/icon.frag.qsb")
        .file("../../shell/assets/mirai-mark.svg", "art/mirai.svg")
        .file(films(), "films/effect.frag")
        .build();
}
