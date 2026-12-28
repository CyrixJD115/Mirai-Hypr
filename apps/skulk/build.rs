// As in Fyzen Explorer: QML to bytecode, and all of it into the executable.
// The globe is the same one that the desktop widget draws.
use std::{env, fs, path::{Path, PathBuf}, process::Command};

fn run(c: &mut Command) {
    assert!(c.status().unwrap_or_else(|e| panic!("{c:?}: {e}")).success(), "{c:?}");
}
fn main() {
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let query = Command::new("qmake6").args(["-query", "QT_HOST_LIBEXECS"]).output().expect("install Qt 6 development tools");
    let tools = PathBuf::from(String::from_utf8(query.stdout).unwrap().trim());
    let mut build = cxx_build::bridge("src/qt.rs");
    build.std("c++17").flag_if_supported("-fPIC").include(&out).include("src")
        .includes(pkg_config::Config::new().atleast_version("6.8").probe("Qt6Quick").expect("install Qt 6.8 or newer with Quick development files").include_paths);
    let (mut paths, mut qrc, mut cache) = (Vec::new(), String::from("<RCC><qresource prefix=\"/\">\n"), String::new());
    for (dir, to) in [("qml", "qml"), ("../../shell/widgets/skulk/globe", "globe"), ("assets", "assets"), ("../fyzen-explorer/assets/fonts", "fonts"), ("../fyzen-explorer/assets/shaders", "shaders")] {
        println!("cargo:rerun-if-changed={dir}");
        let mut files: Vec<_> = fs::read_dir(dir).unwrap().map(|e| e.unwrap().path()).collect();
        files.sort();
        for file in files {
            println!("cargo:rerun-if-changed={}", file.display());
            let (name, end) = (file.file_name().unwrap().to_str().unwrap(), file.extension().and_then(|e| e.to_str()).unwrap_or_default());
            let code = matches!(end, "qml" | "js");
            if !code && !matches!(end, "qsb" | "png" | "svg" | "ttf") && name != "qmldir" {
                continue;
            }
            let abs = fs::canonicalize(&file).unwrap().display().to_string().replace('&', "&amp;").replace('<', "&lt;");
            qrc += &format!("<file alias=\"{to}/{name}\">{abs}</file>\n");
            if code {
                let (unit, path) = (format!("unit{}.cpp", paths.len()), format!("/{to}/{name}"));
                run(Command::new(tools.join("qmlcachegen")).args(["--only-bytecode", "--resource-path", &path, "-o"]).arg(out.join(&unit)).arg(&file));
                cache += &format!("#include \"{unit}\"\n");
                paths.push(path);
            }
        }
    }
    fs::write(out.join("data.qrc"), qrc + "</qresource></RCC>").unwrap();
    run(Command::new(tools.join("rcc")).args(["-name", "assets", "-o"]).arg(out.join("assets.cpp")).arg(out.join("data.qrc")));
    run(Command::new(tools.join("qmlcachegen")).arg("-o").arg(out.join("qmlcache_loader.cpp")).args(["--resource-name", "skulk"]).args(paths));
    fs::write(out.join("units.cpp"), cache + "#include \"qmlcache_loader.cpp\"\n").unwrap();
    for file in ["qt.rs", "qt.hpp", "qt.cpp"] {
        println!("cargo:rerun-if-changed=src/{file}");
    }
    run(Command::new(tools.join("moc")).arg(Path::new("src/qt.cpp")).arg("-o").arg(out.join("qt.cpp.moc")));
    build.file(out.join("units.cpp")).file(out.join("assets.cpp")).file("src/qt.cpp").compile("skulk_ui");
}
