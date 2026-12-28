// Compile QML to Qt bytecode, link its registry and the resource tree into the Rust executable.
use std::{
    env, fs,
    path::{Path, PathBuf},
    process::Command,
};

fn run(cmd: &mut Command) {
    assert!(
        cmd.status()
            .unwrap_or_else(|e| panic!("{cmd:?}: {e}"))
            .success(),
        "{cmd:?}"
    );
}
fn main() {
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let query = Command::new("qmake6")
        .args(["-query", "QT_HOST_LIBEXECS"])
        .output()
        .expect("install Qt 6 development tools");
    let tools = PathBuf::from(String::from_utf8(query.stdout).unwrap().trim());
    let mut build = cxx_build::bridge("src/qt.rs");
    build
        .std("c++17")
        .flag_if_supported("-fPIC")
        .include(&out)
        .include("src");
    for lib in ["Qt6Quick", "Qt6DBus"] {
        build.includes(
            pkg_config::Config::new()
                .atleast_version("6.7")
                .probe(lib)
                .expect("install Qt 6.7 or newer with Quick and D-Bus development files")
                .include_paths,
        );
    }
    build.includes(
        pkg_config::Config::new()
            .atleast_version("0.3")
            .probe("vterm")
            .expect("install libvterm 0.3 development files")
            .include_paths,
    );
    // Optional XDG Foreign support for parenting dialogs to Wayland clients.
    if let Ok(kf) = pkg_config::Config::new().probe("KF6WindowSystem") {
        build
            .includes(kf.include_paths)
            .define("FYZEN_WINDOWSYSTEM", None);
    }
    let mut paths = Vec::new();
    let mut qrc = String::from("<RCC><qresource prefix=\"/\">\n");
    let mut cache = String::new();
    for dir in [
        "qml/views",
        "qml/components",
        "assets",
        "assets/fonts",
        "assets/shaders",
    ] {
        println!("cargo:rerun-if-changed={dir}");
        let mut files: Vec<_> = fs::read_dir(dir)
            .unwrap()
            .map(|e| e.unwrap().path())
            .collect();
        files.sort();
        for file in files {
            let name = file.to_str().unwrap();
            let qml = name.ends_with(".qml");
            if !qml
                && !name.ends_with(".qsb")
                && !name.ends_with(".svg")
                && !name.ends_with("qmldir")
                && !name.ends_with(".ttf")
                && !name.ends_with(".txt")
            {
                continue;
            }
            let path = format!("/{name}");
            let abs = fs::canonicalize(&file)
                .unwrap()
                .display()
                .to_string()
                .replace('&', "&amp;")
                .replace('<', "&lt;");
            qrc += &format!("<file alias=\"{name}\">{abs}</file>\n");
            if qml {
                let unit = format!("unit{}.cpp", paths.len());
                run(Command::new(tools.join("qmlcachegen"))
                    .args(["--only-bytecode", "--resource-path", &path, "-o"])
                    .arg(out.join(&unit))
                    .arg(&file));
                cache += &format!("#include \"{unit}\"\n");
                paths.push(path);
            }
        }
    }
    let manifest = out.join("data.qrc");
    fs::write(&manifest, qrc + "</qresource></RCC>").unwrap();
    run(Command::new(tools.join("rcc"))
        .args(["-name", "assets", "-o"])
        .arg(out.join("assets.cpp"))
        .arg(manifest));
    run(Command::new(tools.join("qmlcachegen"))
        .arg("-o")
        .arg(out.join("qmlcache_loader.cpp"))
        .args(["--resource-name", "fyzen"])
        .args(paths));
    fs::write(
        out.join("units.cpp"),
        cache + "#include \"qmlcache_loader.cpp\"\n",
    )
    .unwrap();
    for file in [
        "qt.rs",
        "qt.hpp",
        "qt.cpp",
        "model.hpp",
        "bus.hpp",
        "portal.hpp",
        "portal.cpp",
        "images.hpp",
        "terminal.hpp",
        "terminal.cpp",
    ] {
        let src = Path::new("src").join(file);
        println!("cargo:rerun-if-changed={}", src.display());
        if matches!(
            file,
            "model.hpp" | "qt.cpp" | "bus.hpp" | "portal.hpp" | "terminal.hpp"
        ) {
            run(Command::new(tools.join("moc"))
                .arg(src)
                .arg("-o")
                .arg(out.join(format!("{file}.moc"))));
        }
    }
    build
        .file(out.join("units.cpp"))
        .file(out.join("assets.cpp"))
        .file("src/qt.cpp")
        .file("src/portal.cpp")
        .file("src/terminal.cpp")
        .compile("fyzen_ui");
}
