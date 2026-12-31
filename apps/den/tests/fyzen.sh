#!/usr/bin/env bash
# Exercise the actual Den and Fyzen UIs in a private nested desktop.
# cargo build --release --locked --manifest-path apps/Cargo.toml -p den -p fyzen-explorer
# cargo build --release --locked --manifest-path tests/mouse/Cargo.toml --target-dir build/mouse
# bash apps/den/tests/fyzen.sh <empty screenshot directory>
# The shortcut test uses wtype to send Super+E to the nested compositor.
set -euo pipefail

if [[ $0 != /tmp/den-fyzen-test || ${HOME:-} != /home/tester || ${DEN_SANDBOX:-} != 1 ]]; then
    out=$(realpath -m "${1:?pass an empty output directory}")
    mkdir -p "$out"
    [[ -z $(ls -A "$out") ]] || { echo "Output directory must be empty" >&2; exit 1; }
    cd "$(dirname "$0")/../../.."
    for bin in apps/target/release/{den,fyzen-explorer} build/mouse/release/mouse; do
        [[ -x $bin ]] || { echo "Build $bin first" >&2; exit 1; }
    done
    # Hide user files, sockets, input devices and the network. Only the
    # screenshots and logs directory is writable outside this sandbox.
    gpu=()
    for node in /dev/dri/renderD*; do [[ ! -c $node ]] || gpu+=(--dev-bind "$node" "$node"); done
    exec timeout --kill-after=3 65 bwrap --ro-bind / / --dev /dev "${gpu[@]}" \
        --unshare-all --proc /proc --die-with-parent --tmpfs /tmp --tmpfs /home --tmpfs /run \
        --ro-bind-try /run/udev /run/udev --dir /home/tester --dir "/run/user/$UID" \
        --bind "$out" /tmp/result --ro-bind "$PWD/apps/target/release/den" /tmp/den \
        --ro-bind "$PWD/build/mouse/release/mouse" /tmp/mouse \
        --ro-bind "$PWD/apps/target/release/fyzen-explorer" /tmp/fyzen-explorer \
        --ro-bind "$PWD/tests/test.lua" /tmp/test.lua \
        --ro-bind "$PWD/apps/den/tests/fyzen.sh" /tmp/den-fyzen-test \
        --chdir /tmp --clearenv --setenv PATH /usr/bin:/bin --setenv HOME /home/tester \
        --setenv USER "$(id -un)" --setenv LANG C.UTF-8 --setenv XDG_RUNTIME_DIR "/run/user/$UID" \
        --setenv DEN_SANDBOX 1 dbus-run-session -- bash /tmp/den-fyzen-test 2>"$out/session.log"
fi

trap 'echo "Den and Fyzen test failed at line $LINENO" >&2' ERR
chmod 700 "$XDG_RUNTIME_DIR"
export FURARCHY_QUIET=1 QT_QPA_PLATFORM=wayland QT_FORCE_STDERR_LOGGING=1 FYZEN_TRASH=home FYZEN_DEVICES=/tmp/devices.json
mkdir -p "$HOME"/{Desktop,Documents,Downloads,Pictures,Music,Videos}
echo "[]" >/tmp/devices.json
out=/tmp/result
mkdir -p "$HOME/.local/bin" "$HOME/.config/furarchy"
# Record launch arguments and verify discovery outside PATH.
cat >"$HOME/.local/bin/fyzen-explorer" <<'FI'
#!/bin/bash
echo "<$*>" >>/tmp/result/launch.log
exec /tmp/fyzen-explorer "$@"
FI
chmod +x "$HOME/.local/bin/fyzen-explorer"
echo '{"theme":"furarchy-vortex","motion":false,"voice":"off","startup":"none"}' >"$HOME/.config/furarchy/hypr-shell.json"
/tmp/den search fyzen explorer --json | jq -e '[.[] | select(.page=="fyzen")] | length==11'
/tmp/den set desktop:fyzenScrollSpeed 1.75
/tmp/den set desktop:fyzenFileStyle native
/tmp/den set desktop:fyzenFolderStyle native
/tmp/den set desktop:fyzenThumbnails icons
/tmp/den set desktop:fyzenView grid
/tmp/den set desktop:fyzenSpeed 1.25
/tmp/den set desktop:fyzenTheme furarchy-synth
/tmp/den set desktop:fyzenMotion subtle
/tmp/den set desktop:fyzenPlaces false
/tmp/den set desktop:fyzenDetails false
/tmp/den set desktop:fyzenTerminalFont 16
test "$(/tmp/den get desktop:fyzenView)" = grid
/tmp/den reset desktop:fyzenView
test "$(/tmp/den get desktop:fyzenView)" = last
/tmp/den undo

kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts --socket wl-host >"$out/kwin.log" 2>&1 &
kwin=$!
for _ in {1..130}; do [[ -S $XDG_RUNTIME_DIR/wl-host ]] && break; kill -0 "$kwin"; sleep .1; done
test -S "$XDG_RUNTIME_DIR/wl-host"
cp /tmp/test.lua /tmp/test-private.lua
echo 'hl.window_rule({ name = "fyzen", match = {class = "^org.furarchy.FyzenExplorer$"}, float = true, center = true })' >> /tmp/test-private.lua
WAYLAND_DISPLAY=wl-host Hyprland --config /tmp/test-private.lua >"$out/hypr.log" 2>&1 &
hypr=$!
for _ in {1..130}; do
    kill -0 "$hypr"
    for sig in "$XDG_RUNTIME_DIR"/hypr/*; do [[ -d $sig ]] || continue; export HYPRLAND_INSTANCE_SIGNATURE=${sig##*/}; done
    for socket in "$XDG_RUNTIME_DIR"/wayland-*; do [[ -S $socket ]] || continue; export WAYLAND_DISPLAY=${socket##*/}; done
    if [[ -n ${WAYLAND_DISPLAY:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl version >/dev/null 2>&1; then break; fi
    sleep .1
done
test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
hyprctl dismissnotify -1 >/dev/null
/tmp/den legacy 'Fyzen Explorer' >"$out/den.log" 2>&1 &
den=$!
for _ in {1..100}; do
    hyprctl -j clients | jq -e 'any(.[]; .class == "den" and .at == [360,130] and .size == [1200,820])' >/dev/null && break
    kill -0 "$den"
    sleep .1
done

state() {
    gdbus call --session --timeout 3 --dest org.furarchy.FyzenExplorer \
        --object-path /org/furarchy/FyzenExplorer --method org.furarchy.FyzenExplorer.State 2>/dev/null |
        sed -E "s/^\\('(.+)',\\)$/\\1/"
}
expect_state() {
    for _ in {1..40}; do
        if state >"$out/$1.json" && jq -e "$2" "$out/$1.json" >/dev/null; then return 0; fi
        sleep .1
    done
    cat "$out/$1.json" >&2
    return 1
}
click() { /tmp/mouse click "$@"; sleep .3; }
shot() { sleep .8; grim "$out/$1.png"; }
# Move Fyzen aside so Den receives the next pointer events.
expose_den() {
    w=$(hyprctl -j clients | jq -er 'first(.[]|select(.class=="org.furarchy.FyzenExplorer" and (.xwayland|not))|.address)')
    hyprctl dispatch "hl.dsp.window.move({workspace=2, follow=false, window='address:$w'})"
    hyprctl dispatch "hl.dsp.focus({workspace=1})"
    sleep .7
}

# Launch from Den directly into Fyzen's settings.
shot den
click 1265 300
expect_state settings '.view=="grid" and .theme=="SYNTH" and .accent=="#F45CD0"'
shot settings

# Drag the title and use a swatch at its new position. Recenter by dragging
# back before checking the remaining controls in their original positions.
/tmp/mouse drag 680 374 800 444
shot moved
click 1136 492
expect_state override '.theme=="EMBER"'
/tmp/mouse drag 800 444 680 374
# Changing a local value takes priority until Follow Den is selected.
/tmp/den set desktop:fyzenTheme furarchy-vortex
sleep .8
expect_state preserve '.theme=="EMBER"'
jq -e '.theme=="furarchy-ember"' "$HOME/.config/furarchy/fyzen-explorer/appearance.json"
shot local-override
click 961 729
expect_state restored '.theme=="FURARCHY"'
jq -e '.=={}' "$HOME/.config/furarchy/fyzen-explorer/appearance.json"
shot restored
/tmp/den set desktop:fyzenTheme furarchy-synth
expect_state following '.theme=="SYNTH"'

click 1312 730
expose_den
click 935 468
expect_state live '.theme=="AURORA" and .accent=="#3CF0B0"'
click 1462 525
click 1225 754
click 1470 813
click 1470 874
click 1238 580
click 1268 641
shot den-aurora
jq -e '.theme=="furarchy-vortex" and .fyzenMotion=="off" and .fyzenView=="stacks" and
    .fyzenTheme=="furarchy-aurora" and .fyzenPlaces and .fyzenDetails and
    .fyzenScrollSpeed==1.75 and .fyzenFileStyle=="native" and .fyzenFolderStyle=="native" and
    .fyzenThumbnails=="icons" and .fyzenSpeed==0.95 and .fyzenTerminalFont==15' "$HOME/.config/furarchy/hypr-shell.json"

# Open Fyzen normally after closing it, then open settings in that window.
hyprctl dispatch "hl.dsp.window.close({window='address:$w'})"
for _ in {1..40}; do if ! state >/dev/null; then break; fi; sleep .1; done
if state >/dev/null; then echo "Fyzen did not exit" >&2; exit 1; fi
sleep .7
click 1422 300
expect_state normal '.view=="stacks" and .theme=="AURORA"'
shot normal
expose_den
click 1265 300
sleep .5
hyprctl dispatch "hl.dsp.focus({workspace=2})"
shot settings-again
test "$(hyprctl -j clients | jq -er 'first(.[]|select(.class=="org.furarchy.FyzenExplorer")|.address)')" = "$w"
diff -u <(printf '%s\n' '<--version>' '<--settings>' '<>' '<--settings>') "$out/launch.log"

# Use Den's actual generated binding in a running compositor. Each press
# must create a separate window while the original D-Bus owner stays put.
XDG_CONFIG_HOME=/tmp/defaults /tmp/den setup
files=$(grep -F 'hl.bind("SUPER + E",' /tmp/defaults/hypr/den.lua)
hyprctl eval "(function() hl.unbind(\"SUPER + E\") $files end)()"
hyprctl -j binds | jq -e '[.[] | select(.modmask==64 and .key=="E")] | length==1'
hyprctl dispatch "hl.dsp.window.close({window='address:$w'})"
for _ in {1..40}; do if ! state >/dev/null; then break; fi; sleep .1; done
if state >/dev/null; then echo "Fyzen did not exit" >&2; exit 1; fi
/tmp/fyzen-explorer "$HOME/Documents" >>"$out/den.log" 2>&1 &
primary=$!
expect_state primary '.tabs==["/home/tester/Documents"]'
windows() {
    hyprctl -j clients | jq '[.[] | select(.class=="org.furarchy.FyzenExplorer" and .mapped and (.xwayland|not))]'
}
# wtype assigns consecutive evdev codes. Hyprland resolves shortcut keys
# with its US keymap, so reserve codes 1–17 using releases before KEY_E (18).
reserve=()
for key in {a..d} {f..r}; do reserve+=(-p "$key"); done
for total in 2 3; do
    wtype "${reserve[@]}" -M logo -s 60 -k e -s 60 -m logo
    for _ in {1..60}; do
        windows >"$out/windows-$total.json"
        [[ $(jq length "$out/windows-$total.json") == "$total" ]] && break
        sleep .1
    done
    jq -e --argjson primary "$primary" --argjson total "$total" '
        length==$total and ([.[].pid] | unique | length)==$total and
        any(.[]; .pid==$primary) and all(.[]; .pid==$primary or (.title|startswith("HOME ")))
    ' "$out/windows-$total.json"
    expect_state "shortcut-$total" '.tabs==["/home/tester/Documents"]'
done
test "$(grep -Fxc "<--no-dbus $HOME>" "$out/launch.log")" = 2
timeout 6 /tmp/fyzen-explorer "$HOME/Pictures"
expect_state forwarded '.tabs[.active]=="/home/tester/Pictures"'
windows | jq -e 'length==3'
kill "$den" "$hypr" "$kwin"
echo 'Den and Fyzen checks passed'
