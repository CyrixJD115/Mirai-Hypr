#!/usr/bin/env bash
# Which window `den` opens. After building it: bash apps/den/tests/opens.sh. Opens none.
set -euo pipefail
cd "$(dirname "$0")/../../.."
at=$(mktemp -d); trap 'rm -rf "$at"' EXIT
mkdir -p "$at"/{both,alone,path,home}
cp apps/target/release/den "$at/both/"; cp apps/target/release/den "$at/alone/"
for d in both path; do printf '#!/bin/sh\necho "%s:$#:$*"\n' $d >"$at/$d/mirai-den"; chmod +x "$at/$d/mirai-den"; done
ln -s den "$at/both/mirai-den-legacy"
# Without a display the old window ends at once, and a page it does not know is said before that.
run() { env -i HOME="$at/home" PATH="${P:-/usr/bin}" timeout 10 "$@" 2>&1 || true; }
[[ $(run "$at/both/den") == both:0: ]]
[[ $(run "$at/both/den" open displays) == both:1:displays ]]
[[ $(run "$at/both/den" open 'Fyzen Explorer') == 'both:1:Fyzen Explorer' ]]
[[ $(P="$at/path:/usr/bin" run "$at/alone/den" open bar) == path:1:bar ]]
for old in "$at/alone/den open" "$at/both/den legacy" "$at/both/mirai-den-legacy"; do
    [[ $(run $old nowhere) == "den: there is no page 'nowhere'"* ]] || { echo "not the old window: $old"; exit 1; }
done
[[ $(run "$at/both/den" about) != both:* ]]
echo "den opens the right window"
