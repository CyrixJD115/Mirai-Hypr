#!/usr/bin/env bash
# Keep the entry point usable on a minimal Arch install.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")" && pwd -P)
if ! command -v python3 >/dev/null; then
    printf '%s\n' 'Mirai needs Python 3. On an existing Arch Linux installation run sudo pacman -Syu --needed git python.' >&2
    exit 1
fi
exec python3 -EsB "$root/installer/mirai.py" "$@"
