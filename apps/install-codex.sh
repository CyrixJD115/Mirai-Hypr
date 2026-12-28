#!/usr/bin/env bash
# Optional shared backend only. Plasma and kpackagetool are not required.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
src=${1:-"$root/../KDE-Plugins/Codex-Usage-Plasmoid"}
unit=codex-usage-helper.service
target="$root/build/codex-helper"
if [[ ! -f "$src/kde/helper/Cargo.toml" || ! -f "$src/kde/systemd/$unit" ]]; then
    echo "Usage: apps/install-codex.sh /path/to/Codex-Usage-Plasmoid" >&2
    exit 1
fi
cargo build --release --locked --manifest-path "$src/kde/helper/Cargo.toml" --target-dir "$target"
install -Dm755 "$target/release/codex-usage-helper" "$HOME/.local/libexec/codex-usage-helper"
install -Dm644 "$src/kde/systemd/$unit" "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$unit"
systemctl --user daemon-reload
systemctl --user enable "$unit"
systemctl --user restart "$unit"
systemctl --user is-active --quiet "$unit"
echo "Codex Usage is ready in the AI sidebar."
