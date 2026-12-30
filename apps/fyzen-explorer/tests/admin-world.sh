#!/usr/bin/env bash
# The inside of admin.sh: root of a namespace, with a user called tester.
set -euo pipefail
tmp=$1 w=$1/world
mount -t tmpfs -o mode=755 none "$w"
mkdir -p "$w"/{bin,home,rt,outside}
printf 'root:x:0:0::/root:/bin/sh\ntester:x:1000:1000::%s:/bin/sh\nother:x:1001:1001::%s:/bin/sh\n' \
    "$w/home" "$w/people/other" > "$w/passwd"
printf 'root:x:0:\ntester:x:1000:\nother:x:1001:\n' > "$w/group"
mount --bind "$w/passwd" /etc/passwd
mount --bind "$w/group" /etc/group
install -m 755 "$tmp/fyzen-explorer" "$tmp/admin.js" "$w/bin/"
install -m 4755 "$tmp/pkexec" "$w/bin/pkexec"
base="$w/home/fyzen-admin-fixture"
mkdir -p "$base"/{backup/switch/deep,vault,old/inner} "$w/people/other/files"
touch "$base/backup/switch/one.bin" "$base/backup/switch/deep/two.bin" "$base/vault/"{keep,gone}.txt
echo 'root was here' > "$base/vault/secret.txt"
echo mine > "$base/note.txt"
touch "$base/old/a.txt" "$base/old/inner/b.txt" "$base/old/program" "$w/outside/safe.txt"
chmod 400 "$base/old/a.txt"; chmod 4755 "$base/old/program"
ln -s "$w/outside" "$base/old/link"
chown -R 1000:1000 "$w/home" "$w/rt"
# What a restored backup looks like: the user's folder with root's files.
chown -R -h root:root "$base/backup/switch" "$base/vault" "$base/old"
chmod 4755 "$base/old/program"
chown -R 1001:1001 "$w/people/other"
chmod 700 "$base/vault" "$w/rt"; chmod 600 "$base/vault/secret.txt"

cd "$w/home"
code=0
# --clear-groups because this root has no other groups to give.
setpriv --reuid 1000 --regid 1000 --clear-groups env -i \
    PATH="$w/bin:/usr/bin" LANG=C.UTF-8 HOME="$w/home" XDG_RUNTIME_DIR="$w/rt" \
    FYZEN_TRASH=home FYZEN_DEVICES="$w/devices.json" FYZEN_TEST_REFUSE="$base/refuse" \
    QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 \
    timeout 60 "$w/bin/fyzen-explorer" --no-dbus --view list --width 1440 --height 900 \
    --script "$w/bin/admin.js" "$base" > "$w/log" 2>&1 || code=$?
cat "$w/log"
fail() { echo "ADMIN_FAILED: $*" >&2; exit 1; }
[[ $code == 0 ]] && grep -q ADMIN_OK "$w/log" || fail "script ended with $code"
if grep -Eq 'qrc:|Error:|panicked' "$w/log"; then fail "errors in the log"; fi

is() { local got; got=$(stat -c '%u %a' "$base/$1") || fail "$1 is missing"; [[ $got == "$2" ]] || fail "$1 is $got, not $2"; }
[[ ! -e $base/backup ]] || fail "the backup is still there"
# New things belong to the owner of the folder they are in.
[[ $(stat -c %u "$base/made") == 1000 ]] || fail "root owns a folder made in the user's"
[[ $(stat -c %u "$base/vault/made") == 0 ]] || fail "the user got a folder in root's"
is secret.txt "1000 600"
is vault/secret.txt "0 600"
is note.txt "1000 644"
is moved.txt "0 644"
# Taken, given back by undo and taken again.
for f in old old/inner; do is "$f" "1000 755"; done
is old/a.txt "1000 600"
is old/inner/b.txt "1000 644"
is old/program "1000 755"
is old/link "1000 777"
[[ $(stat -c %u "$w/outside" "$w/outside/safe.txt" | sort -u) == 0 ]] || fail "ownership followed a link"
[[ $(stat -c %u "$w/people/other/files") == 1001 ]] || fail "another account lost its files"
bin=$w/home/.local/share/Trash
[[ -e $bin/files/gone.txt && $(stat -c %u "$bin/info/gone.txt.trashinfo" "$bin" "$bin/files" | sort -u) == 1000 ]] || fail "root's trash was used"
left=$(find "$w/home" -path "$base" -prune -o ! -uid 1000 ! -name gone.txt -print)
[[ -z $left ]] || fail "root left files in the home folder: $left"
sleep 0.3
if pgrep -f -- --admin-helper > /dev/null; then fail "a helper is still running"; fi
echo "ADMIN_WORLD_OK"
