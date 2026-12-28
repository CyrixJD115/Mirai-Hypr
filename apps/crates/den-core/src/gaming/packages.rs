//! Installed Arch packages and upgrades visible in the local sync databases.
//! Steam-managed Proton builds and remote AUR versions are outside pacman.

use serde::Serialize;
use std::process::Command;

#[derive(Debug, Serialize, Clone)]
pub struct Package {
    pub name: String,
    pub version: String,
    pub update: Option<String>,
}

fn relevant(name: &str) -> bool {
    let name = name.strip_prefix("lib32-").unwrap_or(name);
    matches!(
        name,
        "linux"
            | "linux-lts"
            | "linux-zen"
            | "linux-hardened"
            | "linux-cachyos"
            | "dkms"
            | "linux-headers"
            | "linux-lts-headers"
            | "linux-zen-headers"
            | "linux-cachyos-headers"
            | "linux-firmware"
            | "linux-firmware-amdgpu"
            | "linux-firmware-nvidia"
            | "linux-firmware-intel"
            | "amd-ucode"
            | "intel-ucode"
            | "amdvlk"
            | "mesa"
            | "mesa-git"
            | "nvidia"
            | "steam"
            | "steam-native-runtime"
            | "steam-devices"
            | "lutris"
            | "heroic-games-launcher"
            | "proton"
            | "protontricks"
            | "protonup-qt"
            | "protonplus"
            | "wine"
            | "wine-staging"
            | "winetricks"
            | "gamescope"
            | "mangohud"
            | "goverlay"
            | "gamemode"
            | "power-profiles-daemon"
            | "sdl2"
            | "sdl2-compat"
            | "sdl3"
            | "game-devices-udev"
            | "xboxdrv"
            | "joycond"
    ) || ["vulkan-", "nvidia-", "proton-ge", "ge-proton", "proton-cachyos", "proton-tkg", "dxvk", "vkd3d", "xpadneo", "xone-"]
        .iter()
        .any(|prefix| name.starts_with(prefix))
}

fn packages(installed: &str, upgrades: &str) -> Vec<Package> {
    let updates = crate::system::read_updates(upgrades, "Arch");
    installed
        .lines()
        .filter_map(|line| {
            let mut words = line.split_whitespace();
            let (name, version) = (words.next()?, words.next()?);
            if !relevant(name) || words.next().is_some() {
                return None;
            }
            let update = updates.iter().find(|u| u.name == name && u.from == version).map(|u| u.to.clone());
            Some(Package { name: name.into(), version: version.into(), update })
        })
        .collect()
}

pub fn check() -> Result<Vec<Package>, String> {
    let installed = crate::system::ask("pacman", &["-Q", "--color", "never"])?;
    let out =
        Command::new("pacman").args(["-Qu", "--color", "never"]).env("LC_ALL", "C").output().map_err(|e| format!("pacman: {e}"))?;
    // -Qu exits 1 with no output when there are no upgrades.
    let empty = out.status.code() == Some(1) && out.stdout.is_empty() && out.stderr.is_empty();
    if !out.status.success() && !empty {
        return Err(String::from_utf8_lossy(&out.stderr).lines().last().unwrap_or("pacman -Qu failed").into());
    }
    Ok(packages(&installed, &String::from_utf8_lossy(&out.stdout)))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn upgrades_match_the_installed_package_and_version() {
        let installed = "mesa 1:25-1\nlib32-mesa 1:25-1\nsteam 2-1\nsteamship 4\nlinux 7.2-1\nbad\n";
        let updates = "lib32-mesa 1:25-1 -> 1:26-1\nsteam 1-1 -> 2-1\nlinux 7.2-1 -> 7.3-1 [ignored]";
        let all = packages(installed, updates);
        assert_eq!(all.iter().map(|p| p.name.as_str()).collect::<Vec<_>>(), ["mesa", "lib32-mesa", "steam", "linux"]);
        assert_eq!(all.iter().map(|p| p.update.as_deref()).collect::<Vec<_>>(), [None, Some("1:26-1"), None, Some("7.3-1")]);
    }

    #[test]
    fn keep_installed_drivers_and_controller_support_without_updates() {
        for name in ["xpadneo-dkms", "lib32-vulkan-radeon", "lib32-nvidia-utils", "vulkan-intel", "proton-ge-custom-bin"] {
            let pkgs = packages(&format!("{name} 1"), "");
            assert_eq!(pkgs[0].version, "1");
            assert!(pkgs[0].update.is_none());
        }
    }
}
