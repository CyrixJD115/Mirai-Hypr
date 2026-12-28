#!/bin/bash
# Install Fyzen Explorer for the current user. Desktop integration is opt-in.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
id=org.furarchy.FyzenExplorer
dest="$HOME/.local/bin/fyzen-explorer"
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
config=${XDG_CONFIG_HOME:-"$HOME/.config"}

usage() {
    echo "Usage: $0 [--binary PATH] [--hyprland-default] [--hyprland-portal]"
    echo "Build and install Fyzen Explorer, or install an existing executable."
    echo "--hyprland-default sets this user's folder handler only in Hyprland."
    echo "--hyprland-portal sets up Hyprland file dialogs and adds a client settings include"
    echo "to an existing hyprland.lua. Undo with portal.sh remove."
}

hyprland=false
portal=false
binary=
while (( $# )); do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --binary) [[ -n ${2-} && -z $binary ]] || { usage >&2; exit 2; }; binary=$2; shift ;;
        --hyprland-default) hyprland=true ;;
        --hyprland-portal) portal=true ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
if $portal && [[ ! -x $root/portal.sh ]]; then
    echo "Missing portal.sh beside install.sh" >&2
    exit 1
fi
if $hyprland; then
    for tool in kwriteconfig6 systemctl update-desktop-database; do
        command -v "$tool" >/dev/null || { echo "Missing integration tool: $tool" >&2; exit 1; }
    done
    [[ -s $root/fyzen-filemanager.service ]] || { echo "Missing Hyprland unit" >&2; exit 1; }
fi
if [[ -z $binary ]]; then
    for tool in cargo jq; do
        command -v "$tool" >/dev/null || { echo "Missing build tool: $tool" >&2; exit 1; }
    done
    # Cargo reports the executable path even with a custom target directory.
    binary=$(cargo build --manifest-path "$root/Cargo.toml" --release \
        --bin fyzen-explorer --message-format=json-render-diagnostics |
        jq -r 'select(.reason == "compiler-artifact" and .target.name == "fyzen-explorer" and .executable) | .executable')
fi

for file in "$binary" "$root/$id.desktop" "$root/assets/$id.svg"; do
    [[ -f $file && -s $file ]] || { echo "Missing or empty file: $file" >&2; exit 1; }
done
if [[ ! $binary -ef $dest ]]; then
    install -Dm755 "$binary" "$dest"
fi
install -Dm644 "$root/assets/$id.svg" "$data/icons/hicolor/scalable/apps/$id.svg"

# xdg-utils reads the first word literally, including quotes. Keep simple
# absolute paths unquoted, and escape special paths for desktop launchers.
exe=$dest
if [[ ! $dest =~ ^[a-zA-Z0-9_./+-]+$ ]]; then
    quoted=$(printf '%s' "$dest" | sed 's/["$`\\]/\\&/g; s/\\/\\\\/g; s/%/%%/g')
    exe="\"$quoted\""
    # GLib looks up the executable before expanding %% in field codes.
    if [[ $dest == *%* ]]; then exe="env -- $exe"; fi
fi
while IFS= read -r line; do
    if [[ $line == Exec=fyzen-explorer\ * ]]; then
        printf 'Exec=%s%s\n' "$exe" "${line#Exec=fyzen-explorer}"
    else
        printf '%s\n' "$line"
    fi
done <"$root/$id.desktop" | install -Dm644 /dev/stdin "$data/applications/$id.desktop"
echo "installed: fyzen-explorer"

if $hyprland; then
    update-desktop-database "$data/applications"
    # xdg-mime default writes the cross-desktop mimeapps.list. Scope this
    # association to Hyprland and preserve all other handler choices.
    kwriteconfig6 --file "$config/hyprland-mimeapps.list" \
        --group 'Default Applications' --key inode/directory "$id.desktop;"
    unit=fyzen-filemanager.service
    install -Dm644 "$root/$unit" "$config/systemd/user/$unit"
    # Enable on disk even when installing outside a running desktop session.
    systemctl --user --root=/ enable "$unit"
    if [[ -S ${XDG_RUNTIME_DIR:-}/systemd/private ]]; then
        systemctl --user daemon-reload
        if systemctl --user is-active --quiet hyprland-session.target; then
            systemctl --user start "$unit"
        fi
    fi
    echo "Hyprland folder default: Fyzen Explorer"
fi

if $portal; then
    "$root/portal.sh" install
fi
