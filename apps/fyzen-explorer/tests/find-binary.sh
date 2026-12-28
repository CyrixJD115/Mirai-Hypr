#!/usr/bin/env bash
# Resolve an explicit binary or find a Cargo build in this crate or its workspace.
set -euo pipefail
crate=$(cd "$(dirname "$0")/.." && pwd)
if [[ -n ${1:-} ]]; then
    [[ -x $1 && -f $1 ]] || { echo "Missing executable $1" >&2; exit 1; }
    realpath "$1"
    exit
fi
targets=()
if [[ -n ${CARGO_TARGET_DIR:-} ]]; then targets+=("$CARGO_TARGET_DIR"); fi
targets+=("$crate/target" "$crate/../target")
for dir in "${targets[@]}"; do
    for profile in release debug; do
        candidate=$dir/$profile/fyzen-explorer
        if [[ -f $candidate && -x $candidate ]]; then
            realpath "$candidate"
            exit
        fi
    done
done
echo "Build Fyzen Explorer or pass the binary as the first test argument." >&2
exit 1
