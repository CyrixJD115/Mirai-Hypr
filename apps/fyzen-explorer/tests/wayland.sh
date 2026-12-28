#!/usr/bin/env bash
# Run the built app on a real (nested) Wayland display with no live session access.
# Usage: tests/wayland.sh [path-to-fyzen-explorer] <empty-output-directory>
set -euo pipefail

if [[ $0 != /tmp/fyzen-explorer-wayland-test || ${HOME:-} != /home/tester || ${FYZEN_SANDBOX:-} != 1 ]]; then
    [[ $# == 1 || $# == 2 ]] || { echo "Usage: $0 [binary] <output-directory>" >&2; exit 2; }
    here=$(cd "$(dirname "$0")" && pwd)
    if [[ $# == 2 ]]; then bin=$(bash "$here/find-binary.sh" "$1"); shift
    else bin=$(bash "$here/find-binary.sh"); fi
    out=$(realpath -m "$1")
    mkdir -p "$out"
    [[ -z $(ls -A "$out") ]] || { echo "Output directory must be empty" >&2; exit 1; }
    for cmd in bwrap kwin_wayland Hyprland hyprctl gdbus dbus-run-session jq grim \
        kwriteconfig6 systemctl desktop-file-validate update-desktop-database gio xdg-open xdg-mime; do
        command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }
    done
    # No input devices, home directories, display sockets, session services,
    # network or writable host data (apart from this test's empty output dir).
    # Only expose render nodes to the nested compositors.
    # Optional real Den CLI. Mount only the executable and stock color packs,
    # while all Den settings, processes and IPC stay inside the sandbox.
    den_mounts=()
    if [[ -n ${FYZEN_DEN:-} ]]; then
        den_mounts+=(--ro-bind "$(realpath "$FYZEN_DEN")" /tmp/den)
        for pack in ember aurora; do
            for name in colors.toml theme.json; do
                den_mounts+=(--ro-bind "$here/../assets/themes/furarchy-$pack/$name" "/tmp/packs/furarchy-$pack/$name")
            done
        done
    fi
    gpu=()
    for node in /dev/dri/renderD*; do
        [[ ! -c $node ]] || gpu+=(--dev-bind "$node" "$node")
    done
    exec timeout --kill-after=3 90 bwrap --ro-bind / / --dev /dev "${gpu[@]}" \
        --unshare-all --proc /proc --die-with-parent --tmpfs /tmp --tmpfs /home --tmpfs /run \
        --ro-bind-try /run/udev /run/udev --dir /home/tester --dir "/run/user/$UID" \
        "${den_mounts[@]}" --bind "$out" /tmp/result --ro-bind "$bin" /tmp/fyzen-explorer \
        --ro-bind "$here/../install.sh" /tmp/install.sh \
        --ro-bind "$here/../fyzen-filemanager.service" /tmp/fyzen-filemanager.service \
        --ro-bind "$here/../org.furarchy.FyzenExplorer.desktop" /tmp/org.furarchy.FyzenExplorer.desktop \
        --ro-bind "$here/../assets/org.furarchy.FyzenExplorer.svg" /tmp/assets/org.furarchy.FyzenExplorer.svg \
        --ro-bind "$here/test.lua" /tmp/test.lua \
        --ro-bind "$here/wayland.sh" /tmp/fyzen-explorer-wayland-test \
        --chdir /tmp --clearenv --setenv PATH /usr/bin:/bin --setenv HOME /home/tester --setenv FYZEN_SANDBOX 1 \
        --setenv USER "$(id -un)" --setenv LANG C.UTF-8 --setenv XDG_RUNTIME_DIR "/run/user/$UID" \
        dbus-run-session -- bash /tmp/fyzen-explorer-wayland-test 2>"$out/session.log"
fi

out=/tmp/result
chmod 700 "$XDG_RUNTIME_DIR"
declare -a pids=()
cleanup() {
    for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT
trap 'echo "Wayland smoke failed at line $LINENO" >&2' ERR
export FYZEN_TRASH=home FYZEN_DEVICES=/tmp/devices.json
echo '[]' >/tmp/devices.json
mkdir -p "$HOME"/{Pictures,Downloads,Documents/{Projects,Notes}}
printf 'Data\n' >"$HOME/Documents/first.txt"
printf '# Nested Wayland\n' >"$HOME/Documents/second.md"
printf 'D-Bus test\n' >"$HOME/Downloads/data #1.txt"

# Distinct titles let us synchronize with each frame change through D-Bus
# even when the fine, heavy and plain variants share an identical palette.
den=$HOME/.config/furarchy
mkdir -p "$den"/themes/test-{fine,heavy,plain,amber}
for variant in fine heavy plain; do
    printf '{"title":"Ion %s"}\n' "$variant" >"$den/themes/test-$variant/theme.json"
    cat >"$den/themes/test-$variant/colors.toml" <<'TOML'
accent = "#00E0F0"
blue = "#60A8F0"
background = "#081020"
darker_background = "#000010"
TOML
done
printf '{"title":"Amber"}\n' >"$den/themes/test-amber/theme.json"
cat >"$den/themes/test-amber/colors.toml" <<'TOML'
accent = "#FFB34D"
blue = "#FF846E"
red = "#FB5869"
background = "#1F111D"
darker_background = "#100A15"
foreground = "#FFF1E3"
dark_foreground = "#C2989A"
muted = "#694251"
TOML
den_theme() {
    printf '{"theme":"test-%s","hologram":%s,"holoFrame":"%s","holoLine":%s}\n' \
        "$1" "$2" "$3" "$4" >"$den/hypr-shell.json.next"
    mv "$den/hypr-shell.json.next" "$den/hypr-shell.json"
}
den_theme fine true fine 1

kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts \
    --socket wl-host >"$out/kwin.log" 2>&1 &
kwin=$!
pids+=("$kwin")
for _ in {1..150}; do
    [[ -S $XDG_RUNTIME_DIR/wl-host ]] && break
    kill -0 "$kwin"
    sleep .1
done
test -S "$XDG_RUNTIME_DIR/wl-host"
WAYLAND_DISPLAY=wl-host Hyprland --config /tmp/test.lua >"$out/hypr.log" 2>&1 &
hypr=$!
pids=("$hypr" "$kwin")
for _ in {1..150}; do
    kill -0 "$hypr"
    for sig in "$XDG_RUNTIME_DIR"/hypr/*; do
        [[ -d $sig ]] || continue
        export HYPRLAND_INSTANCE_SIGNATURE=${sig##*/}
    done
    for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        [[ -S $socket ]] || continue
        export WAYLAND_DISPLAY=${socket##*/}
    done
    if [[ -n ${WAYLAND_DISPLAY:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] &&
        hyprctl version >"$out/version.log" 2>&1; then break; fi
    sleep .1
done
test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
hyprctl -j monitors >"$out/monitors.json"
hyprctl dismissnotify -1 >/dev/null
export QT_QPA_PLATFORM=wayland QT_FORCE_STDERR_LOGGING=1 SHELL=/bin/bash HISTFILE=/dev/null

# Stretch Fyzen's own reveal to 8 s. At the script's 1.2 s sample only
# Hyprland should have a fully drawn window. Keep the same Den configuration
# and inherited Hyprland environment when connecting to the outer KWin.
mkdir -p /tmp/reveal/furarchy
echo '{"motion":true,"holoDuration":1200,"motionSpeed":0.15}' >/tmp/reveal/furarchy/hypr-shell.json
cat >/tmp/reveal.js <<'JS'
const progress = janela.revealProgress
if (!(progress > 0 && progress <= 1)) throw Error("Unexpected launch progress " + progress)
if (!Qt.colorEqual(janela.color, arquivos.paleta.fundo)) throw Error("Startup palette still fading")
janela.replayReveal()
janela.depois(180, () => {
    if (!(janela.revealProgress > 0 && janela.revealProgress < 1)) {
        console.error("Manual preview did not animate")
        Qt.exit(1)
        return
    }
    janela.close()
    console.log("REVEAL", progress === 1 ? "complete" : "animating",
                janela.visible ? "closing" : "closed")
})
JS
for display in "$WAYLAND_DISPLAY" wl-host; do
    XDG_CONFIG_HOME=/tmp/reveal XDG_CURRENT_DESKTOP=Hyprland WAYLAND_DISPLAY="$display" \
        timeout 8 /tmp/fyzen-explorer --no-dbus --script /tmp/reveal.js "$HOME/Documents" \
        >"$out/reveal-$display.log" 2>&1
done
grep -q 'REVEAL complete closed' "$out/reveal-$WAYLAND_DISPLAY.log"
grep -q 'REVEAL animating closing' "$out/reveal-wl-host.log"
echo "Verified Hyprland window transitions, standalone reveal and explicit previews."

/tmp/fyzen-explorer --service --view list "$HOME/Documents" >"$out/app.log" 2>&1 &
app=$!
pids=("$app" "$hypr" "$kwin")
for _ in {1..140}; do
    kill -0 "$app"
    hyprctl -j clients >"$out/clients.json"
    if addr=$(jq -er --argjson pid "$app" 'first(.[] | select(.pid == $pid and .mapped and (.xwayland|not)
        and .class == "org.furarchy.FyzenExplorer" and (.title | contains("Documents")) and (.title | [scan("Fyzen Explorer")] | length == 1)) | .address)' "$out/clients.json"); then
        break
    fi
    sleep .1
done
[[ -n $addr ]] || { echo 'Expected a native Fyzen Explorer client' >&2; cat "$out/clients.json" >&2; exit 1; }

state() {
    gdbus call --session --timeout 3 --dest org.furarchy.FyzenExplorer \
        --object-path /org/furarchy/FyzenExplorer --method org.furarchy.FyzenExplorer.State |
        sed -E "s/^\\('(.+)',\\)$/\\1/"
}
expect_state() {
    local label=$1 expression=$2
    for _ in {1..35}; do
        state >"$out/$label.json"
        jq -e "$expression" "$out/$label.json" >/dev/null && return 0
        sleep .1
    done
    echo "Unexpected state in $label" >&2
    cat "$out/$label.json" >&2
    return 1
}
fm() {
    gdbus call --session --timeout 3 --dest org.freedesktop.FileManager1 \
        --object-path /org/freedesktop/FileManager1 --method "org.freedesktop.FileManager1.$1" \
        "['file://$2']" "" >>"$out/dbus.log"
}
shot() {
    sleep .65
    grim "$out/$1.png"
    test -s "$out/$1.png"
}
key() {
    hyprctl eval "hl.dispatch(hl.dsp.send_shortcut({ mods = '$1', key = '$2', window = 'address:$addr' }))" >>"$out/keys.log" 2>&1
    sleep .15
}

expect_state list '.tabs[.active] == "/home/tester/Documents"'
shot list
key CTRL k
shot commands
key '' Down
key '' Return
shot menu-editor
key '' Escape
key CTRL comma
shot settings
key '' Escape
sleep .25
if command -v wl-copy >/dev/null; then
    # Use the same shortcut and paste path as an interactive terminal user.
    term_command() {
        printf '%s' "$1" | wl-copy
        key 'CTRL SHIFT' v
        key '' Return
        for _ in {1..40}; do [[ -s $2 ]] && return 0; sleep .05; done
        echo "The terminal did not write $2" >&2
        grim "$out/failed-terminal.png"
        return 1
    }
    key '' F4
    sleep .45
    term_command 'pwd > /tmp/cwd && stty size > /tmp/initial && echo "$$" > /tmp/first' /tmp/first
    grep -Fxq "$HOME/Documents" /tmp/cwd
    shot terminal
    key 'CTRL SHIFT' F4
    sleep .48
    term_command 'stty size > /tmp/expanded' /tmp/expanded
    [[ $(cut -d' ' -f1 /tmp/expanded) -gt $(cut -d' ' -f1 /tmp/initial) ]]
    key '' F4
    sleep .45
    key '' F4
    sleep .45
    term_command 'echo "$$" > /tmp/second' /tmp/second
    cmp /tmp/first /tmp/second
    # A hidden shell must still protect an active foreground process.
    term_command 'echo running > /tmp/job && sleep 20' /tmp/job
    key '' F4
    sleep .6
    hyprctl dispatch "hl.dsp.window.close({window='address:$addr'})"
    shot busy-terminal
    expect_state protected '.tabs[.active] == "/home/tester/Documents"'
    key '' Escape
    sleep .45
    key CTRL c
    term_command 'echo "$$" > /tmp/after' /tmp/after
    cmp /tmp/first /tmp/after
    key '' F4
    sleep .45
    echo "Verified F4, shell working directory, terminal paste, maximize, session retention and close protection."
fi
key CTRL a
expect_state select '(.selection | length) == 4'
shot select
key '' Escape
key CTRL 1
expect_state stacks '.view == "stacks"'
shot stacks
key CTRL 3
expect_state grid '.view == "grid"'
shot grid
key '' F3
expect_state split '.split'
shot split
key '' F3
fm ShowItems "$HOME/Documents/Projects"
expect_state show_directory '.selection == ["/home/tester/Documents/Projects"] and (.split | not)'
theme_shot() {
    local label=$1 title=$2 accent=$3
    expect_state "$label" ".theme == \"$title\" and .accent == \"$accent\""
    jq -e '.selection == ["/home/tester/Documents/Projects"] and
        .tabs[.active] == "/home/tester/Documents" and .view == "grid"' "$out/$label.json" >/dev/null
    shot "$label"
}
theme_shot hologram-on 'ION FINE' '#00E0F0'
den_theme heavy true heavy 1.8
theme_shot hologram-heavy 'ION HEAVY' '#00E0F0'
den_theme plain false fine 1
theme_shot hologram-off 'ION PLAIN' '#00E0F0'
den_theme amber true fine 1
theme_shot alternate-theme AMBER '#FFB34D'
if [[ -x /tmp/den ]]; then
    cp -r /tmp/packs/* "$den/themes/"
    /tmp/den theme furarchy-ember >"$out/den.log" 2>&1
    theme_shot den-ember EMBER '#FF8A3C'
    /tmp/den theme furarchy-aurora >>"$out/den.log" 2>&1
    theme_shot den-aurora AURORA '#3CF0B0'
    echo 'Verified Ember and Aurora through Den itself.'
fi
den_theme fine true fine 1
expect_state restored '.theme == "ION FINE" and .accent == "#00E0F0"'

# Exercise the directory watcher from outside Qt. Select All reads the
# current model and never triggers a rescan. No refresh shortcut is sent.
echo 'created outside Fyzen Explorer' >"$HOME/Documents/external.txt"
for _ in {1..15}; do
    key CTRL a
    state >"$out/external-create.json"
    jq -e '.selection | length == 5' "$out/external-create.json" >/dev/null && break
done
jq -e '.selection | index("/home/tester/Documents/external.txt") != null' "$out/external-create.json" >/dev/null
mv "$HOME/Documents/external.txt" "$HOME/Documents/renamed.txt"
expect_state external-rename '(.selection | length) == 4 and (.selection | index("/home/tester/Documents/external.txt") == null)'
key CTRL a
expect_state renamed '.selection | index("/home/tester/Documents/renamed.txt") != null'
rm "$HOME/Documents/renamed.txt"
expect_state external-remove '(.selection | length) == 4'
fm ShowFolders "$HOME/Downloads"
expect_state folder '.tabs[.active] == "/home/tester/Downloads"'
fm ShowItems "$HOME/Downloads/data%20%231.txt"
expect_state item '.selection == ["/home/tester/Downloads/data #1.txt"]'
shot item
key CTRL c
if command -v wl-paste >/dev/null; then
    timeout 3 wl-paste --type text/uri-list >"$out/clipboard.txt"
    grep -Fq "file://$HOME/Downloads/data%20%231.txt" "$out/clipboard.txt"
fi
timeout 6 /tmp/fyzen-explorer "$HOME/Pictures" >>"$out/app.log" 2>&1
expect_state forwarded '.tabs[.active] == "/home/tester/Pictures" and (.tabs | length) == 3'
hyprctl -j clients | jq -e '[.[] | select(.class == "org.furarchy.FyzenExplorer")] | length == 1' >/dev/null
key CTRL v
for _ in {1..40}; do [[ -f "$HOME/Pictures/data #1.txt" ]] && break; sleep .1; done
cmp "$HOME/Downloads/data #1.txt" "$HOME/Pictures/data #1.txt"
shot paste
key CTRL z
for _ in {1..40}; do [[ ! -e "$HOME/Pictures/data #1.txt" ]] && break; sleep .1; done
test ! -e "$HOME/Pictures/data #1.txt"
test -f "$HOME/.local/share/Trash/files/data #1.txt"
fm ShowItemProperties "$HOME/Downloads/data%20%231.txt"
expect_state properties '.tabs[.active] == "/home/tester/Downloads"'
shot properties
kill -0 "$app"
if grep -E 'qrc:|TypeError|ReferenceError|panicked|failed to load component' "$out/app.log"; then exit 1; fi
echo "Verified Fyzen Explorer Wayland identity, live Den themes, file watching, keyboard selection, copy/paste, undo, D-Bus methods and single-instance forwarding."

# Query the private bus daemon directly. Checking for a missing owner must
# never activate the system's default file manager.
fm_name=org.freedesktop.FileManager1
gui_name=org.furarchy.FyzenExplorer
bus_query() {
    gdbus call --session --timeout 3 --dest org.freedesktop.DBus \
        --object-path /org/freedesktop/DBus --method "org.freedesktop.DBus.$1" "$2"
}
owner_pid() {
    bus_query GetConnectionUnixProcessID "$1" | sed -En 's/^\(uint32 ([0-9]+),\)$/\1/p'
}
wait_for_gui() {
    local expected=$1 label=$2
    for _ in {1..60}; do
        hyprctl -j clients >"$out/$label-clients.json"
        if [[ $expected == none ]]; then
            if [[ $(bus_query NameHasOwner "$gui_name") == '(false,)' ]] &&
                jq -e 'all(.[]; .class != "org.furarchy.FyzenExplorer" or (.mapped | not))' \
                    "$out/$label-clients.json" >/dev/null; then return 0; fi
        elif [[ $(bus_query NameHasOwner "$gui_name") == '(true,)' ]]; then
            gui_pid=$(owner_pid "$gui_name")
            if addr=$(jq -er --argjson pid "$gui_pid" '
                [.[] | select(.class == "org.furarchy.FyzenExplorer" and .mapped)] |
                select(length == 1 and .[0].pid == $pid and (.[0].xwayland | not)) | .[0].address
            ' "$out/$label-clients.json"); then return 0; fi
        fi
        sleep .1
    done
    echo "Unexpected GUI state in $label" >&2
    cat "$out/$label-clients.json" >&2
    return 1
}
close_gui() {
    hyprctl dispatch "hl.dsp.window.close({ window = 'address:$addr' })" >>"$out/keys.log"
    wait_for_gui none "$1"
}

# A running --service instance must keep its name until its window closes.
export XDG_CURRENT_DESKTOP=Hyprland
mkdir -p "$HOME/.local/share/applications"
printf '[Desktop Entry]\nType=Application\nName=Other\nExec=/bin/true %%U\nMimeType=inode/directory;\n' \
    >"$HOME/.local/share/applications/other.desktop"
printf '[Default Applications]\ninode/directory=other.desktop;\n' >"$out/original.list"
cp "$out/original.list" "$HOME/.config/mimeapps.list"
printf '[Default Applications]\ntext/plain=other.desktop;\n' >"$HOME/.config/hyprland-mimeapps.list"
for _ in 1 2; do
    /tmp/install.sh --binary /tmp/fyzen-explorer --hyprland-default >>"$out/install.log" 2>&1
done
desktop-file-validate "$HOME/.local/share/applications/org.furarchy.FyzenExplorer.desktop"
test -L "$HOME/.config/systemd/user/hyprland-session.target.wants/fyzen-filemanager.service"
cmp "$out/original.list" "$HOME/.config/mimeapps.list"
grep -Fxq 'text/plain=other.desktop;' "$HOME/.config/hyprland-mimeapps.list"
[[ $(xdg-mime query default inode/directory) == org.furarchy.FyzenExplorer.desktop ]]
[[ $(gio mime inode/directory | head -1) == *org.furarchy.FyzenExplorer.desktop ]]
for desktop in KDE GNOME; do
    [[ $(XDG_CURRENT_DESKTOP=$desktop gio mime inode/directory | head -1) == *other.desktop ]]
done
"$HOME/.local/bin/fyzen-explorer" --hyprland-service >"$out/helper.log" 2>&1 &
helper=$!
pids=("$helper" "$app" "$hypr" "$kwin")
for _ in {1..40}; do
    kill -0 "$helper"
    bus_query ListQueuedOwners "$fm_name" >"$out/queued-owners.txt"
    mapfile -t owners < <(grep -oE ':[0-9]+\.[0-9]+' "$out/queued-owners.txt")
    [[ ${#owners[@]} == 2 ]] && break
    sleep .1
done
[[ ${#owners[@]} == 2 && $(owner_pid "${owners[0]}") == "$app" && $(owner_pid "${owners[1]}") == "$helper" ]]
wait_for_gui one queued
[[ $gui_pid == "$app" ]]
close_gui handoff
wait "$app"
pids=("$helper" "$hypr" "$kwin")
[[ $(owner_pid "$fm_name") == "$helper" ]]

# ShowItems on a directory must select it in its parent on a cold launch.
fm ShowItems "$HOME/Documents/Projects"
wait_for_gui one cold
first_gui=$gui_pid
[[ $first_gui != "$helper" ]]
expect_state cold '.tabs[.active] == "/home/tester/Documents" and .selection == ["/home/tester/Documents/Projects"]'
fm ShowFolders "$HOME/Pictures"
expect_state warm-folder '.tabs[.active] == "/home/tester/Pictures"'
fm ShowItemProperties "$HOME/Downloads/data%20%231.txt"
expect_state warm-properties '.tabs[.active] == "/home/tester/Downloads" and .selection == ["/home/tester/Downloads/data #1.txt"]'
wait_for_gui one warm
[[ $gui_pid == "$first_gui" ]]
shot warm-properties
close_gui hidden
[[ $(owner_pid "$fm_name") == "$helper" ]]
fm ShowFolders "$HOME/Documents/Notes"
wait_for_gui one relaunched
[[ $gui_pid != "$first_gui" && $gui_pid != "$helper" ]]
expect_state relaunched '.tabs[.active] == "/home/tester/Documents/Notes"'
close_gui stopped

xdg-open "$HOME" >>"$out/install.log" 2>&1 &
opener=$!
wait_for_gui one xdg
expect_state xdg '.tabs[.active] == "/home/tester"'
mkdir "$HOME/Space #1"
gio open "$HOME/Space #1" >>"$out/install.log" 2>&1
expect_state gio '.tabs[.active] == "/home/tester/Space #1"'
close_gui folders
wait "$opener"
echo "Verified installation twice, xdg-open and GIO, and preserved the other desktops' defaults."

# A stale Hyprland signature alone must not enable the helper in KDE.
kill "$helper"
wait "$helper" || [[ $? == 143 ]]
pids=("$hypr" "$kwin")
XDG_CURRENT_DESKTOP=KDE timeout 3 /tmp/fyzen-explorer --hyprland-service >>"$out/helper.log" 2>&1
[[ $(bus_query NameHasOwner "$fm_name") == '(false,)' ]]
env -u HYPRLAND_INSTANCE_SIGNATURE timeout 3 /tmp/fyzen-explorer --hyprland-service >>"$out/helper.log" 2>&1
[[ $(bus_query NameHasOwner "$fm_name") == '(false,)' ]]
wait_for_gui none guarded
if grep -E 'qrc:|TypeError|ReferenceError|panicked|failed to load component|Could not launch' "$out/helper.log"; then exit 1; fi
echo "Verified Hyprland service queue, handoff, cold reveal, single-window forwarding, relaunch and session guards."
