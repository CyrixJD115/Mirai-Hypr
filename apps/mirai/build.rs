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

// The shell's own effects and emblem: one file each, never a copy.
fn main() {
    rt_build::App::new()
        .file("../../shell/shaders/holo.frag.qsb", "art/holo.frag.qsb")
        .file("../../shell/shaders/icon.frag.qsb", "art/icon.frag.qsb")
        .file("../../shell/assets/mirai-mark.svg", "art/mirai.svg")
        .file(films(), "films/effect.frag")
        .build();
}
