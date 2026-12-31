//! What a window of ours does not need: another chip that has to wake up, and
//! the theme of another desktop with all its icons. Together they were more than
//! half of the memory. Programs that we start get everything as it was.

use std::collections::BTreeMap;
use std::ffi::OsString;
use std::path::Path;
use std::process::Command;
use std::sync::OnceLock;

static BEFORE: OnceLock<BTreeMap<&str, Option<OsString>>> = OnceLock::new();

/// Does the desktop draw with a built-in chip? Hyprland takes the first card that
/// it was given, else the one that the computer started with.
fn built_in() -> bool {
    let told = std::env::var("AQ_DRM_DEVICES").ok().and_then(|all| std::fs::canonicalize(all.split(':').next()?).ok()?.file_name().map(|n| n.to_owned()));
    let read = |card: &Path, what: &str| std::fs::read_to_string(card.join("device").join(what)).unwrap_or_default().trim().to_owned();
    let card = match told {
        Some(name) => Some(Path::new("/sys/class/drm").join(name)),
        None => std::fs::read_dir("/sys/class/drm").into_iter().flatten().flatten().map(|c| c.path()).find(|c| read(c, "boot_vga") == "1"),
    };
    card.is_some_and(|c| ["0x8086", "0x1002"].contains(&read(&c, "vendor").as_str()))
}

/// Call this first in `main`, while there is only one thread.
pub fn begin() {
    // Files are chosen in the desktop's own dialog, which is asked for over D-Bus.
    let bus = std::env::var_os("DBUS_SESSION_BUS_ADDRESS").is_some_and(|a| !a.is_empty());
    let mut want = vec![("QT_QPA_PLATFORMTHEME", if bus { "xdgdesktopportal" } else { "generic" })];
    // Then nobody needs NVIDIA's driver. Who chose a chip already knows better.
    let mesa = "/usr/share/glvnd/egl_vendor.d/50_mesa.json";
    let chosen = ["__EGL_VENDOR_LIBRARY_FILENAMES", "__NV_PRIME_RENDER_OFFLOAD", "DRI_PRIME"].iter().any(|k| std::env::var_os(k).is_some());
    if !chosen && built_in() && Path::new(mesa).exists() {
        want.push(("__EGL_VENDOR_LIBRARY_FILENAMES", mesa));
    }
    let _ = BEFORE.set(want.iter().map(|(k, _)| (*k, std::env::var_os(k))).collect());
    for (k, v) in want {
        // SAFETY: called before any other thread exists.
        unsafe { std::env::set_var(k, v) };
    }
}

/// Another program, in the surroundings we were started in.
pub fn child(program: impl AsRef<std::ffi::OsStr>) -> Command {
    let mut c = Command::new(program);
    for (k, v) in BEFORE.get().into_iter().flatten() {
        match v {
            Some(v) => c.env(k, v),
            None => c.env_remove(k),
        };
    }
    c
}
