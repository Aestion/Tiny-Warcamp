#!/usr/bin/env bash
# Run GUT headless tests.
#   GODOT=/path/to/godot_console.exe tools/run_tests.sh
#   tools/run_tests.sh /path/to/godot_console.exe
# On Windows use the _console.exe build so stdout is captured.
set -euo pipefail
GODOT="${1:-${GODOT:-}}"
if [ -z "$GODOT" ]; then
	echo "Usage: GODOT=/path/to/godot_console.exe tools/run_tests.sh" >&2
	echo "       tools/run_tests.sh /path/to/godot_console.exe" >&2
	exit 2
fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --headless --path "$ROOT" -s res://addons/gut/gut_cmdln.gd -gexit
