#!/usr/bin/env bash
# Compatibility entry point for the existing apps-only workflow.
set -euo pipefail
exec "$(dirname -- "$0")/../install.sh" --apps-only --yes "$@"
