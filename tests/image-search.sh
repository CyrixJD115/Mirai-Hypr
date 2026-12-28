#!/usr/bin/env bash
# Browser, file picker and clipboard are all stubs. Never post a real image.
set -euo pipefail
search=$(dirname "$0")/../shell/scripts/images/lens-search.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export XDG_RUNTIME_DIR="$work/run" PATH="$work:$PATH" OUT="$work" INPUT="$work/picture 'one'.png"
mkdir "$XDG_RUNTIME_DIR"
magick -size 80x48 xc:navy -set comment 'do-not-upload' "$INPUT"
cat > "$work/xdg-open" <<'SH'
#!/bin/bash
set -eu
[[ $(stat -c %a "$1") == 600 && $(stat -c %a "$(dirname "$1")") == 700 ]]
[[ ! -v OPEN_FAIL ]]
cp "$1" "$OUT/result"
SH
cat > "$work/wl-paste" <<'SH'
#!/bin/bash
case "$*" in
    --list-types) printf '%s\n' text/plain "${CLIP_TYPE:-image/png}";;
    '--no-newline --type image/png') cat "$INPUT";;
    *) exit 1;;
esac
SH
cat > "$work/zenity" <<'SH'
#!/bin/bash
[[ ! -v CANCEL ]] || exit 1
echo "$INPUT"
SH
printf '%s\n' '#!/bin/bash' 'echo "$*" >> "$OUT/errors"' > "$work/notify-send"
# Record the expiry command and run it synchronously after inspecting the page.
printf '%s\n' '#!/bin/bash' 'shift; printf "%q " "$@" > "$OUT/cleanup"' > "$work/setsid"
printf '%s\n' '#!/bin/bash' '[[ $1 == 60 ]]' > "$work/sleep"
chmod +x "$work"/{xdg-open,wl-paste,zenity,notify-send,setsid,sleep}

check_page() {
    local size=$1 endpoint=$2 field=$3
    grep -qF "$endpoint" "$work/result"
    grep -qF "type=\"file\" name=\"$field\"" "$work/result"
    grep '^const bin' "$work/result" | cut -d'"' -f2 | base64 -d > "$work/upload.png"
    [[ $(magick identify -format '%wx%h' "$work/upload.png") == "$size" ]]
    if grep -aqF 'do-not-upload' "$work/upload.png"; then exit 1; fi
    bash "$work/cleanup"
    [[ -z $(ls -A "$XDG_RUNTIME_DIR") ]]
    rm -f "$work/result"
}
"$search" --region 33x21+4+2 < "$INPUT"
check_page 33x21 lens.google.com/v3/upload encoded_image
"$search" --file
check_page 80x48 lens.google.com/v3/upload encoded_image
magick "$INPUT" -resize 3200x1920 "$work/large.jpeg"
"$search" "$work/large.jpeg"
check_page 2400x1440 lens.google.com/v3/upload encoded_image
"$search" --provider saucenao --clipboard
check_page 80x48 saucenao.com/search.php file

CANCEL=1 "$search" --file
[[ ! -e "$work/errors" ]]
if CLIP_TYPE=text/plain "$search" --clipboard; then exit 1; fi
if "$search" --provider unknown "$INPUT"; then exit 1; fi
if "$search" --region 0x0+0+0 < "$INPUT"; then exit 1; fi
if "$search" --region 22x21+9+3 <<< 'broken'; then exit 1; fi
if OPEN_FAIL=1 "$search" "$INPUT"; then exit 1; fi
[[ $(wc -l < "$work/errors") == 5 && ! -e "$work/result" && -s "$INPUT" ]]
[[ -z $(ls -A "$XDG_RUNTIME_DIR") ]]
echo 'PASS image search, provider forms, crop size, metadata removal, errors, cancellation and cleanup'
