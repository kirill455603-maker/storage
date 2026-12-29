#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
log=$(mktemp)
trap 'rm -f "$log"' EXIT

# Godot can log a resource or script error and still exit successfully.
run_godot() {
    godot --headless --path . "$@" 2>&1 | tee "$log"
    if grep -Eq 'ERROR:|^FAIL:' "$log"; then
        exit 1
    fi
}

run_godot --import
run_godot --quit-after 5
run_godot --script res://tests/run.gd
grep -Eq '^[1-9][0-9]* tests, [1-9][0-9]* checks, 0 failures$' "$log"
