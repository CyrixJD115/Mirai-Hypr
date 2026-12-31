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
        .build();
}
