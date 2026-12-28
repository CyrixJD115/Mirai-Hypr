#!/bin/bash
# Builds the Mirai apps and installs them for this user.
set -euo pipefail
cd "$(dirname "$0")"
command -v cargo >/dev/null || { echo "needs cargo" >&2; exit 1; }
cargo build --release

entry() { # program, name, comment, categories, keywords
    install -Dm755 "target/release/$1" ~/.local/bin/"$1"
    install -Dm644 "$1/icon.png" ~/.local/share/icons/hicolor/256x256/apps/"$1".png
    mkdir -p ~/.local/share/applications
    printf '[Desktop Entry]\nType=Application\nName=%s\nComment=%s\nExec=%s\nIcon=%s\nCategories=%s\nKeywords=%s\nStartupWMClass=%s\n' \
        "$2" "$3" "$HOME/.local/bin/$1" "$1" "$4" "$5" "$1" >~/.local/share/applications/"$1".desktop
    echo "installed: $1"
}
entry den "Den" "Control the Mirai desktop" "Settings;" "settings;theme;wallpaper;colors;hub;mirai;furarchy;"
entry lupus-guard "Lupus Guard" "Offline 2FA codes" "Utility;Security;" "2fa;totp;otp;code;authenticator;mfa;"
entry pawprint "Pawprint" "Take a picture of the screen and mark it up" "Utility;Graphics;" "screenshot;capture;annotate;ocr;snip;"

fyzen-explorer/install.sh --binary target/release/fyzen-explorer

# Skulk: the window, its engine, and the helper for deep capture. The helper
# gets its one right (cap_net_raw) only when it is switched on in the window.
for p in skulk skulkd; do install -Dm755 "target/release/$p" ~/.local/bin/"$p"; done
cmp -s target/release/skulk-sniff ~/.local/bin/skulk-sniff || install -Dm755 target/release/skulk-sniff ~/.local/bin/skulk-sniff
install -Dm644 skulk/assets/org.furarchy.Skulk.svg ~/.local/share/icons/hicolor/scalable/apps/org.furarchy.Skulk.svg
install -Dm644 skulk/skulkd.service ~/.config/systemd/user/skulkd.service
mkdir -p ~/.local/share/applications
sed "s|^Exec=skulk|Exec=$HOME/.local/bin/skulk|" skulk/org.furarchy.Skulk.desktop >~/.local/share/applications/org.furarchy.Skulk.desktop
echo "installed: skulk"
