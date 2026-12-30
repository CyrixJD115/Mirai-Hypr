#!/usr/bin/env bash
# Check administrator access with two real users and a root that is only root
# in a private namespace. Nothing outside the temporary folder can change, and
# no password is asked for.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=$(bash "$here/find-binary.sh" "${1:-}")
if ! unshare --user --map-root-user --map-auto --mount true 2>/dev/null; then
    echo "SKIPPED: this needs user namespaces and an entry in /etc/subuid" >&2
    exit 0
fi
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
chmod 755 "$tmp"
mkdir "$tmp/world"
cp "$bin" "$tmp/fyzen-explorer"
cp "$here/admin.js" "$tmp/"
cc -Wall -Werror -o "$tmp/pkexec" "$here/pkexec.c"
unshare --user --map-root-user --map-auto --mount --pid --fork --mount-proc \
    bash "$here/admin-world.sh" "$tmp"
