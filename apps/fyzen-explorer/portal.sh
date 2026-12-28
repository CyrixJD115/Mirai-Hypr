#!/bin/bash
# Opt-in per-user FileChooser integration for xdg-desktop-portal versions
# that discover backends in XDG_DATA_HOME (tested on 1.22.2).
set -euo pipefail
fail() { echo "$*" >&2; exit 1; }
[[ $# == 1 && ( $1 == install || $1 == remove ) ]] || {
    echo "Usage: $0 install|remove" >&2
    exit 2
}
config=${XDG_CONFIG_HOME:-"$HOME/.config"}
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
bin="$HOME/.local/bin/fyzen-explorer"
bus=org.freedesktop.impl.portal.desktop.fyzen
service="$data/dbus-1/services/$bus.service"
portal="$data/xdg-desktop-portal/portals/fyzen.portal"
picker="$data/applications/org.furarchy.FyzenExplorer.Picker.desktop"
dir="$config/xdg-desktop-portal"
conf="$dir/hyprland-portals.conf"
state="$dir/.fyzen-filechooser"
lua="$config/hypr/hyprland.lua"
include='pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/xdg-desktop-portal/.fyzen-filechooser/clients.lua")'

# Changing the first matching file changes every portal's defaults. Use
# portals.conf(5) search order to seed the desktop-specific copy.
seed() {
    local dir path
    local -a cfg_dirs data_dirs
    IFS=: read -ra cfg_dirs <<<"${XDG_CONFIG_DIRS:-/etc/xdg}"
    IFS=: read -ra data_dirs <<<"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for dir in "$config" "${cfg_dirs[@]}" /etc "$data" "${data_dirs[@]}" /usr/share; do
        [[ $dir == /* ]] || continue
        for path in "$dir/xdg-desktop-portal/"{hyprland-portals.conf,portals.conf}; do
            if [[ -f $path ]]; then cat -- "$path"; return; fi
        done
    done
    printf '[preferred]\ndefault=*\n'
}

if [[ $1 == remove && ! -e $state ]]; then
    echo "Fyzen's Hyprland file chooser is not installed."
    exit 0
fi
[[ $bin != *$'\n'* && $bin != *$'\r'* ]] || fail "Invalid home directory"
[[ ! -L $conf && ! -L $state ]] || fail "Refusing to replace a symlink in $dir"
mkdir -p "$dir"
exec 9<"$dir"
flock 9
tmp=$(mktemp -d "$dir/.fyzen-setup.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

# Clients launched by this compositor inherit these switches. Keep KDE's Qt
# platform theme, and leave the shared systemd/D-Bus environment alone.
cat >"$tmp/clients.lua" <<'EOF'
hl.env("GTK_USE_PORTAL", "1")
hl.env("PLASMA_INTEGRATION_USE_PORTAL", "1")
hl.window_rule({ name = "fyzen-picker", match = { class = "^org[.]furarchy[.]FyzenExplorer[.]Picker$" }, float = true, center = true })
EOF

# Escape the executable name for D-Bus and desktop-entry command lines.
# The desktop-entry format also treats percent signs as field codes.
quoted=$(printf %s "$bin" | sed 's/["`$\\]/\\&/g; s/\\/\\\\/g')
cat >"$tmp/desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Fyzen File Chooser
Icon=org.furarchy.FyzenExplorer
Exec="${quoted//%/%%}" --portal
NoDisplay=true
EOF
cat >"$tmp/service" <<EOF
[D-BUS Service]
Name=$bus
Exec="$quoted" --portal
EOF
cat >"$tmp/portal" <<EOF
[portal]
DBusName=$bus
Interfaces=org.freedesktop.impl.portal.FileChooser;
UseIn=Hyprland
EOF

for target in "$picker" "$service" "$portal"; do
    if [[ -e $target || -L $target ]]; then
        [[ -f $target && ! -L $target && -f $state/installed ]] &&
            cmp -s "$tmp/${target##*.}" "$target" || fail "Refusing to replace an unmanaged file: $target"
    fi
done

if [[ -e $state ]]; then
    [[ -f $state/installed ]] || fail "Incomplete portal backup in $state"
    # Never silently roll back someone's subsequent changes.
    if [[ -e $conf ]] && ! cmp -s "$state/installed" "$conf" && ! cmp -s "$state/original" "$conf"; then
        fail "$conf was edited after setup. Preserve your changes and compare it with $state/installed before retrying."
    fi
fi

if [[ $1 == install ]]; then
    [[ -x $bin ]] || fail "Install Fyzen Explorer first: $bin"
    if [[ ! -d $state ]]; then
        mkdir -m700 "$tmp/state"
        if [[ -e $conf ]]; then cp -p -- "$conf" "$tmp/state/original"; fi
        seed | awk '
            /^[[:space:]]*\[/ {
                preferred = ($0 ~ /^[[:space:]]*\[preferred\][[:space:]]*$/)
                print
                if (preferred && !set) { print "org.freedesktop.impl.portal.FileChooser=fyzen"; set=1 }
                next
            }
            preferred && /^[[:space:]]*org\.freedesktop\.impl\.portal\.FileChooser[[:space:]]*=/ { next }
            { print }
            END { if (!set) print "[preferred]\norg.freedesktop.impl.portal.FileChooser=fyzen" }
        ' >"$tmp/state/installed"
        mv -T "$tmp/state" "$state"
    fi
    # Register the picker ID before D-Bus activation can open any dialogs.
    for target in "$picker" "$service" "$portal"; do
        if [[ ! -e $target ]]; then install -Dm644 "$tmp/${target##*.}" "$target"; fi
    done
    if ! cmp -s "$state/installed" "$conf"; then
        cp "$state/installed" "$tmp/config"
        mv -T "$tmp/config" "$conf"
    fi
    install -m644 "$tmp/clients.lua" "$state/clients.lua"
    if [[ -f $lua && ! -L $lua && -w $lua ]]; then
        if ! grep -Fqx -- "$include" "$lua"; then
            cp -p -- "$lua" "$tmp/hyprland.lua"
            if [[ -s $lua && -n $(tail -c 1 "$lua") ]]; then printf '\n' >>"$tmp/hyprland.lua"; fi
            printf '%s\n' "$include" >>"$tmp/hyprland.lua"
            mv -T "$tmp/hyprland.lua" "$lua"
        fi
    else
        echo "To opt GTK 3 and KDE Qt clients into the portal, source $state/clients.lua in Hyprland."
    fi
    echo "Hyprland file chooser: Fyzen Explorer"
else
    if [[ -f $lua && ! -L $lua ]] && grep -Fqx -- "$include" "$lua"; then
        cp -p -- "$lua" "$tmp/hyprland.lua"
        awk -v line="$include" '$0 != line' "$lua" >"$tmp/hyprland.lua"
        mv -T "$tmp/hyprland.lua" "$lua"
    fi
    if [[ -f $state/original ]]; then
        cp -p "$state/original" "$tmp/config"
        mv -T "$tmp/config" "$conf"
    else
        rm -f -- "$conf"
    fi
    rm -f -- "$portal" "$service" "$picker" "$state/original" "$state/installed" "$state/clients.lua"
    rmdir "$state"
    echo "Restored Hyprland file chooser preferences."
fi
echo "Changes apply at next login or after restarting xdg-desktop-portal.service in Hyprland."

