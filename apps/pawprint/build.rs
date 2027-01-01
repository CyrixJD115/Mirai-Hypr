use std::path::Path;

// Den's pieces, one file each and never a copy: all of `apps/mirai/qml` but its
// window and its pages. `import "../den"` finds them.
fn main() {
    let den = Path::new("../mirai/qml");
    println!("cargo:rerun-if-changed={}", den.display());
    let mut app = rt_build::App::new()
        .file("../../shell/shaders/holo.frag.qsb", "art/holo.frag.qsb")
        .file("../../shell/shaders/icon.frag.qsb", "art/icon.frag.qsb")
        .file("../../shell/assets/mirai-mark.svg", "art/mirai.svg")
        .file("icon.png", "art/pawprint.png");
    // The font for reading comes with the shell. `Look` loads it when the style needs
    // it: as .ttf Rt would do so at once, and Qt then smooths all letters in grey.
    for cut in ["Light", "Regular", "Medium", "Bold"] {
        app = app.file(format!("../../shell/assets/fonts/SpaceGrotesk-{cut}.ttf"), &format!("art/SpaceGrotesk-{cut}.font"));
    }
    let mut all: Vec<_> = den.read_dir().expect("Den's window").flatten().filter(|f| f.path().is_file()).collect();
    all.sort_by_key(|f| f.file_name());
    for f in all {
        let name = f.file_name().into_string().expect("a plain name");
        if name.ends_with(".frag") {
            app = app.file(f.path(), &format!("art/{name}"));
        } else if name != "Main.qml" && (name.ends_with(".qml") || name == "qmldir") {
            // Two of one name, and QML takes the other one.
            assert!(!Path::new("qml").join(&name).exists(), "qml/{name} is a name that Den's pieces have already");
            app = app.file(f.path(), &format!("den/{name}"));
        }
    }
    app.build();
}
