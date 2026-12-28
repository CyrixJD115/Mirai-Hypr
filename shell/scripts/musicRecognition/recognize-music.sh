#!/bin/sh
# Keep the existing entry point and forward cancellation to the recognizer.
exec python3 -I "$(dirname "$0")/recognize.py" "$@"
