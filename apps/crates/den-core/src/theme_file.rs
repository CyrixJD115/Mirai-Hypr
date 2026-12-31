//! A portable, data-only theme for people, editors and external AI tools.
//! A file can refer to local artwork beside it. Clipboard JSON cannot read files.
use crate::{
    packs::{self, Colors, Draft, Pack},
    theme,
};
use serde::{Deserialize, Serialize};
use std::{
    fs,
    path::{Path, PathBuf},
};

pub const PROMPT: &str = include_str!("../../../../themes/create-with-ai.txt");
const MAX_JSON: u64 = 128 * 1024;
const MAX_PICTURES: usize = 32;

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Design {
    title: String,
    colors: Colors,
    #[serde(default = "still")]
    effect: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    logo: String,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    wallpapers: Vec<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    mark: Vec<f64>,
}

fn still() -> String {
    "none".into()
}

pub fn template() -> &'static str {
    include_str!("../../../../themes/example.mirai.json")
}

pub fn image_name(file: &str) -> bool {
    Path::new(file).extension().is_some_and(|e| {
        ["jpg", "jpeg", "webp", "png"]
            .iter()
            .any(|ext| e.eq_ignore_ascii_case(ext))
    })
}

/// Can this be a picture of a theme, or its logo?
pub fn check_image(path: &Path, logo: bool) -> Result<(), String> {
    let fail = |e: std::io::Error| format!("{} — {e}", path.display());
    let meta = path.metadata().map_err(fail)?;
    if !meta.is_file() || meta.len() > 64 * 1024 * 1024 || !image_name(path.to_str().unwrap_or(""))
    {
        return Err(format!(
            "Expected a PNG, JPEG or WebP up to 64 MiB at {}",
            path.display()
        ));
    }
    let reader = image::ImageReader::open(path)
        .map_err(fail)?
        .with_guessed_format()
        .map_err(fail)?;
    if image::ImageFormat::from_path(path).ok() != reader.format() {
        return Err(format!(
            "Image format does not match the file extension at {}",
            path.display()
        ));
    }
    let (w, h) = reader
        .into_dimensions()
        .map_err(|e| format!("{} — {e}", path.display()))?;
    let limit = if logo { 4096 } else { 16384 };
    if w == 0 || h == 0 || w > limit || h > limit || u64::from(w) * u64::from(h) > 50_000_000 {
        return Err(format!(
            "Unsupported image size {w} × {h} for {}",
            path.display()
        ));
    }
    Ok(())
}

fn asset(base: Option<&Path>, relative: &str, logo: bool) -> Result<String, String> {
    let base = base
        .ok_or("Paste colours and effects only. Add pictures in Studio or import a JSON file.")?;
    let name = Path::new(relative);
    if relative.is_empty()
        || relative.contains(['\\', ':'])
        || name
            .components()
            .any(|c| !matches!(c, std::path::Component::Normal(_)))
    {
        return Err(format!(
            "Use a relative image path inside the theme folder instead of {relative}"
        ));
    }
    let path = base
        .join(name)
        .canonicalize()
        .map_err(|e| format!("{relative} — {e}"))?;
    if !path.starts_with(base) {
        return Err(format!("{relative} points outside the theme folder"));
    }
    check_image(&path, logo)?;
    Ok(path.display().to_string())
}

pub fn from_file(file: &Path) -> Result<Draft, String> {
    let path = file
        .canonicalize()
        .map_err(|e| format!("{} — {e}", file.display()))?;
    let info = path.metadata().map_err(|e| e.to_string())?;
    if !info.is_file() || info.len() > MAX_JSON {
        return Err("Select a JSON file smaller than 128 KiB".into());
    }
    parse(
        &fs::read_to_string(&path).map_err(|e| e.to_string())?,
        path.parent(),
    )
}

pub fn from_text(text: &str) -> Result<Draft, String> {
    let text = text.trim();
    let text = text
        .strip_prefix("```json")
        .or_else(|| text.strip_prefix("```"))
        .and_then(|s| s.trim_end().strip_suffix("```"))
        .unwrap_or(text);
    parse(text, None)
}

fn parse(text: &str, base: Option<&Path>) -> Result<Draft, String> {
    if text.len() as u64 > MAX_JSON {
        return Err("Theme JSON exceeds 128 KiB".into());
    }
    let d: Design = serde_json::from_str(text).map_err(|e| format!("Theme JSON — {e}"))?;
    let title = d.title.trim();
    if !title.chars().any(char::is_alphanumeric)
        || title.chars().count() > 80
        || title.chars().any(char::is_control)
    {
        return Err("Give the theme a name of 1 to 80 characters".into());
    }
    if !packs::EFFECTS.contains(&d.effect.as_str()) {
        return Err(format!(
            "Unsupported effect. Choose {}",
            packs::EFFECTS.join(", ")
        ));
    }
    let keys = packs::complete(&Colors::new());
    for key in ["accent", "background", "foreground"] {
        if !d.colors.contains_key(key) {
            return Err(format!("Missing colour {key}"));
        }
    }
    for (k, v) in &d.colors {
        if !keys.contains_key(k) {
            return Err(format!("Unknown colour {k}"));
        }
        if (k == "mode" && v != "dark") || (k != "mode" && (!theme::is_color(v) || v.len() != 7)) {
            return Err(format!("Use #RRGGBB for {k} and dark for mode"));
        }
    }
    if d.wallpapers.len() > MAX_PICTURES {
        return Err("Up to 32 wallpapers per theme".into());
    }
    if !d.mark.is_empty()
        && (d.mark.len() != 3
            || d.mark.iter().any(|x| !(0.0..=1.0).contains(x))
            || d.mark[2] == 0.0
            || d.wallpapers.is_empty())
    {
        return Err("A halo needs a wallpaper and three fractions for x, y and radius".into());
    }
    let logo = if d.logo.is_empty() {
        String::new()
    } else {
        asset(base, &d.logo, true)?
    };
    let wallpapers = d
        .wallpapers
        .iter()
        .map(|p| asset(base, p, false))
        .collect::<Result<Vec<_>, _>>()?;
    Ok(Draft {
        name: String::new(),
        title: title.into(),
        effect: d.effect,
        colors: packs::complete(&d.colors),
        logo,
        wallpaper: wallpapers.first().cloned().unwrap_or_default(),
        wallpapers,
        mark: d.mark,
    })
}

// Never replace a user's existing image. Different sources with the same
// file name get distinct names, even when editing an existing collection.
fn copy_image(src: &Path, dir: &Path) -> Result<String, String> {
    if dir.is_symlink() {
        return Err("A theme directory cannot be a symbolic link".into());
    }
    fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    let ext = src
        .extension()
        .and_then(|s| s.to_str())
        .ok_or("Missing file extension")?;
    let stem = src
        .file_stem()
        .and_then(|s| s.to_str())
        .filter(|s| !s.starts_with('.') && !s.contains([':', '\\']))
        .unwrap_or("art");
    for i in 1.. {
        let file = if i == 1 {
            format!("{stem}.{ext}")
        } else {
            format!("{stem}-{i}.{ext}")
        };
        let dest = dir.join(&file);
        if src == dest {
            return Ok(file);
        }
        let mut source = fs::File::open(src).map_err(|e| e.to_string())?;
        let mut output = match fs::File::create_new(&dest) {
            Ok(file) => file,
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(e.to_string()),
        };
        std::io::copy(&mut source, &mut output).map_err(|e| e.to_string())?;
        return Ok(file);
    }
    unreachable!()
}

pub(crate) fn copy_assets(dir: &Path, d: &Draft) -> Result<(String, Vec<String>), String> {
    if dir.is_symlink() {
        return Err("A theme directory cannot be a symbolic link".into());
    }
    let mut files = Vec::new();
    for image in std::iter::once(&d.wallpaper)
        .chain(&d.wallpapers)
        .filter(|s| !s.is_empty())
    {
        if !files.contains(&image) {
            files.push(image)
        }
    }
    if files.len() > MAX_PICTURES {
        return Err("Up to 32 wallpapers per theme".into());
    }
    for path in &files {
        check_image(Path::new(path), false)?
    }
    let logo = if d.logo.is_empty() {
        String::new()
    } else {
        let path = Path::new(&d.logo);
        check_image(path, true)?;
        copy_image(path, dir)?
    };
    let walls = files
        .iter()
        .map(|p| copy_image(Path::new(p), &dir.join("backgrounds")))
        .collect::<Result<_, _>>()?;
    Ok((logo, walls))
}

pub fn export(pack: &Pack, dest: &Path) -> Result<PathBuf, String> {
    fs::create_dir(dest).map_err(|e| format!("Choose a new folder. {e}"))?;
    let draft = Draft::from(pack);
    let (logo, files) = copy_assets(dest, &draft)?;
    let design = Design {
        title: draft.title,
        colors: draft.colors,
        effect: draft.effect,
        logo,
        mark: draft.mark,
        wallpapers: files
            .into_iter()
            .map(|p| format!("backgrounds/{p}"))
            .collect(),
    };
    let path = dest.join("theme.mirai.json");
    fs::write(
        &path,
        serde_json::to_vec_pretty(&design).map_err(|e| e.to_string())?,
    )
    .map_err(|e| e.to_string())?;
    Ok(path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    fn home(id: &str) -> PathBuf {
        let path = std::env::temp_dir().join(format!("mirai-theme-{}-{id}", std::process::id()));
        fs::create_dir_all(&path).unwrap();
        path
    }

    #[test]
    fn clipboard_is_data_only_and_accepts_common_output_formats() {
        let d = from_text(&format!("```json\n{}\n```", template())).unwrap();
        assert_eq!(d.title, "Jade Rain");
        assert!(d.colors.contains_key("selection"));
        assert!(d.name.is_empty() && d.wallpapers.is_empty());
        for (key, bad) in [
            ("logo", json!("private.png")),
            ("wallpapers", json!(["image.png"])),
            ("name", json!("mirai")),
            ("run", json!("bad")),
            ("effect", json!("bad")),
            ("hologram", json!(false)),
            ("holoGlow", json!(0)),
            ("iconTheme", json!("force")),
            ("motion", json!(true)),
            ("mark", json!([0.5])),
        ] {
            let mut v: serde_json::Value = serde_json::from_str(template()).unwrap();
            v[key] = bad;
            assert!(from_text(&v.to_string()).is_err(), "{key}");
        }
        assert!(from_text(&template().replace("#96EDC2", "#INVALID")).is_err());
        assert!(from_text(&template().replace("accent", "acccent")).is_err());
    }

    #[test]
    fn import_cannot_leave_the_package_or_use_a_program_as_an_image() {
        let base = home("containment");
        let dir = base.join("input");
        fs::create_dir_all(&dir).unwrap();
        let outside = base.join("other.png");
        image::RgbaImage::new(8, 8).save(&outside).unwrap();
        std::os::unix::fs::symlink(&outside, dir.join("link.png")).unwrap();
        fs::write(dir.join("bad.png"), "this is not a picture").unwrap();
        fs::copy(&outside, dir.join("mismatch.jpg")).unwrap();
        let mut d: Design = serde_json::from_str(template()).unwrap();
        for name in [
            "../other.png",
            outside.to_str().unwrap(),
            "link.png",
            "bad.png",
            "mismatch.jpg",
            "https://example.test/cat.png",
        ] {
            d.logo = name.into();
            assert!(
                parse(&serde_json::to_string(&d).unwrap(), Some(&dir)).is_err(),
                "{name}"
            );
        }
        fs::remove_dir_all(base).unwrap();
    }

    #[test]
    fn portable_pack_round_trips_with_its_logo_cover_and_same_named_files() {
        let base = home("export");
        let at = [
            base.join("packs"),
            Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../themes"),
        ];
        let mut draft = from_text(template()).unwrap();
        for i in 0..3 {
            let dir = base.join(format!("src{i}"));
            fs::create_dir_all(&dir).unwrap();
            let file = dir.join("view.png");
            image::RgbaImage::new(8 + i, 8).save(&file).unwrap();
            if i == 0 {
                draft.logo = file.display().to_string()
            } else {
                draft.wallpapers.push(file.display().to_string())
            }
        }
        draft.wallpaper = draft.wallpapers[1].clone();
        let id = packs::save(&at, &draft).unwrap();
        let pack = packs::resolve(&at, &id).unwrap();
        assert_eq!(pack.wallpapers.len(), 2);
        assert_ne!(pack.wallpapers[0], pack.wallpapers[1]);
        assert_eq!(image::image_dimensions(&pack.wallpaper).unwrap(), (10, 8));
        let exported = export(&pack, &base.join("portable")).unwrap();
        assert!(export(&pack, &base.join("portable")).is_err());
        assert!(
            !fs::read_to_string(&exported)
                .unwrap()
                .contains(base.to_str().unwrap())
        );
        let imported = from_file(&exported).unwrap();
        let next = packs::save(&at, &imported).unwrap();
        assert_ne!(id, next);
        let copy = packs::resolve(&at, &next).unwrap();
        assert_eq!(copy.colors, pack.colors);
        assert_eq!(fs::read(copy.logo).unwrap(), fs::read(&pack.logo).unwrap());
        assert_eq!(copy.wallpapers.len(), 2);
        let mut edited = Draft::from(&pack);
        edited.wallpapers.clear();
        edited.wallpaper.clear();
        edited.logo.clear();
        packs::save(&at, &edited).unwrap();
        let edited = packs::resolve(&at, &id).unwrap();
        assert!(edited.wallpapers.is_empty() && edited.logo.is_empty());
        assert!(Path::new(&pack.wallpaper).exists());
        fs::remove_dir_all(base).unwrap();
    }
}
