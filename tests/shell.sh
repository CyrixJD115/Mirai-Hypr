#!/bin/bash
# Runs the shell in an invisible Hyprland and photographs each panel.
# usage: tests/shell.sh <output dir>
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${INNER:-}" ]; then
    OUT=$(realpath -m "$1")
    [ -e "$OUT/home" ] && { echo "$OUT holds an earlier run: remove it first" >&2; exit 1; }
    mkdir -p "$OUT/home"; RT=$(mktemp -d "$OUT/rt.XXXX")
    HIDE=(); for n in /dev/nvidia* $(readlink -e /dev/dri/by-path/pci-0000:01:00.0-{card,render}); do [ -c "$n" ] && HIDE+=(--bind /dev/null "$n"); done
    # The test gets its own copies of everything the shell or theme tool writes.
    PRIVATE=()
    for d in .config/furarchy .local/state/quickshell .cache/quickshell .config/hypr .config/btop/themes .config/gtk-3.0 .config/gtk-4.0 .config/vesktop/themes .local/share/color-schemes .local/state/furarchy .cache/den .local/share/furarchy/hypr-plugins Backups/den Pictures/Screenshots; do
        mkdir -p "$OUT/home/$d"
        if [ -d "$HOME/$d" ]; then cp -r "$HOME/$d/." "$OUT/home/$d/"; fi
        PRIVATE+=(--bind "$OUT/home/$d" "$HOME/$d")
    done
    mkdir -p "$OUT/home/.config/furarchy/shell"
    # Otherwise they are made from the config, like the first time.
    rm -f "$OUT/home/.config/furarchy/panels.json"
    if [ -n "${PANELS_JSON:-}" ]; then cp "$PANELS_JSON" "$OUT/home/.config/furarchy/panels.json"; fi
    [ -n "${SHELL_JSON:-}" ] && cp "$SHELL_JSON" "$OUT/home/.config/furarchy/shell/config.json"
    if [ -n "${DESKTOP_JSON:-}" ]; then cp "$DESKTOP_JSON" "$OUT/home/.config/furarchy/hypr-shell.json"; else echo '{}' >"$OUT/home/.config/furarchy/hypr-shell.json"; fi
    exec bwrap --dev-bind / / --tmpfs /dev/input "${HIDE[@]}" --bind "$RT" "/run/user/$UID" "${PRIVATE[@]}" ${AUDIO:+--bind "/run/user/$UID/pipewire-0" "/run/user/$UID/pipewire-0"} \
        --unshare-pid --proc /proc --die-with-parent --setenv INNER 1 --setenv OUT "$OUT" --setenv XDG_RUNTIME_DIR "/run/user/$UID" dbus-run-session -- "$0" 2>"$OUT/stderr.log"
fi
export PATH="${DEN_DIR:-$ROOT/apps/target/release}:$PATH" # the Den that was just built
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts --socket wl-host >"$OUT/kwin.log" 2>&1 & K=$!
for _ in $(seq 150); do [ -S "$XDG_RUNTIME_DIR/wl-host" ] && break; sleep .1; done
WAYLAND_DISPLAY=wl-host Hyprland --config "$ROOT/tests/test.lua" >"$OUT/hypr.log" 2>&1 & H=$!
for _ in $(seq 150); do HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1); export HYPRLAND_INSTANCE_SIGNATURE; hyprctl version >/dev/null 2>&1 && break; sleep .1; done
export WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E '^wayland-[0-9]+$' | head -1)
export FURARCHY_CODEX_PORT="${FURARCHY_CODEX_PORT:-0}" # keep the live usage helper outside the tests
export FURARCHY_ZCODE_DIR="$OUT/zcode" # isolate GLM history, settings and the desktop connection
export CLAUDE_CONFIG_DIR="$OUT/claude" # only the test's Claude Code catalog and chats
SH=${SHELL_DIR:-$ROOT/shell}; export FURARCHY_SHELL=$SH FURARCHY_QUIET=1 # nothing to be heard on the real speakers
qs -p "$SH" --no-color >"$OUT/shell.log" 2>&1 & Q=$!
ui() { qs -p "$SH" ipc call -- "$@" >/dev/null; }
press() { hyprctl dispatch "hl.dsp.global('$1')" >>"$OUT/keys.log" 2>&1; }
key() { hyprctl eval "hl.dispatch(hl.dsp.send_shortcut({ mods = '', key = '$1' }))" >>"$OUT/keys.log" 2>&1; }
part() { qs -p "$SH" ipc call panels places | jq -r --arg id "$1" '[.[].parts[] | select(.id == $id)][0] | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"'; } # its middle
shot() { sleep "${2:-1}"; grim "$OUT/$1.png"; }
for _ in $(seq 250); do grep -qE 'Configuration Loaded|Failed to load' "$OUT/shell.log" && break; sleep .1; done
if ! grep -q 'Configuration Loaded' "$OUT/shell.log"; then grep ERROR "$OUT/shell.log"; kill $Q $H $K; exit 1; fi
result=0
shot desktop 4
if [ "${PART:-main}" = main ]; then
press furarchy:launcher; shot launcher; ui ui grid true; shot grid .6
for k in k i t; do key $k; done; shot typed .6; ui ui close
press furarchy:themes; shot themes; ui ui close
notify-send -a Discord "Someone pounced" "Are you coming to the den tonight?"; notify-send -u critical -a Battery "Low battery" "Find a charger."
shot popups; press furarchy:control; shot right 1.5; ui ui close
press quickshell:sidebarLeftToggle; shot left 1.5; press quickshell:sidebarLeftToggle
hyprctl dispatch "hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0 btop')" >/dev/null; sleep 1.5
press quickshell:overviewWorkspacesToggle; shot overview 1.5; press quickshell:overviewWorkspacesToggle
press quickshell:cheatsheetToggle; shot cheatsheet; press quickshell:cheatsheetToggle
press quickshell:sessionToggle; shot session; press quickshell:sessionToggle; sleep .5
for t in ${THEMES:-ember aurora synth}; do ui ui theme furarchy-$t; hyprctl dispatch 'hl.dsp.focus({ workspace = 2 })' >/dev/null; shot theme-$t 1.5; done
elif [ "$PART" = extra ]; then
ticks() { awk '{print $14+$15}' /proc/$Q/stat; }
cost() { local a; a=$(ticks); sleep 8; echo "$1: $(( ($(ticks) - a) * 10 / 8 )) tenths of a percent"; }
cost "empty desktop, animated"
hyprctl dispatch "hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0 sleep 90')" >/dev/null; sleep 2; cost "window open, frozen"
press quickshell:mediaControlsToggle; shot media; press quickshell:mediaControlsToggle
press quickshell:overlayToggle; shot overlay; press quickshell:overlayToggle; sleep .5
press quickshell:cheatsheetToggle; shot cheatsheet; press quickshell:cheatsheetToggle
hyprctl dispatch 'hl.dsp.focus({ workspace = 2 })' >/dev/null
for t in navy twilight; do ui ui theme furarchy-$t; shot theme-$t 1.5; done
hyprctl dispatch "hl.dsp.exec_cmd('den')" >/dev/null; shot settings 4
elif [ "$PART" = run ]; then # any other program that needs this desktop: RUN="command"
eval "$RUN" >"$OUT/run.log" 2>&1; result=$?; echo "exit $result"; tail -30 "$OUT/run.log"
elif [ "$PART" = bar ]; then
hyprctl dispatch 'hl.dsp.cursor.move({ x = 1545, y = 20 })' >/dev/null; sleep 6; shot weather
for w in 1 3; do hyprctl dispatch "hl.dsp.focus({ workspace = $w })" >/dev/null; hyprctl dispatch "hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0 sleep 60')" >/dev/null; sleep 1.5; done
hyprctl dispatch 'hl.dsp.cursor.move({ x = 1000, y = 600 })' >/dev/null; shot bar
hyprctl dispatch "hl.dsp.exec_cmd('den')" >/dev/null; shot settings 3
else
ui lock preview; shot lock-preview 4
ui lock activate; shot lock 4
for k in n o p e Return; do key $k; done; shot lock-wrong 3
fi
kill -0 $Q && echo "shell alive" || result=1; ps -o rss= -p $Q
kill $Q $H; sleep .5; kill $K; wait
grep -E 'WARN|ERROR|Error' "$OUT/shell.log" | sort | uniq -c | sort -rn | head -40
exit "$result"
