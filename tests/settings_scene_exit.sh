#!/bin/sh
# Godot can exit zero after a GDScript runtime error.
set -eu
project=${1:-$(dirname "$0")/..}
test_script=$(realpath "$(dirname "$0")/settings_scene_exit.gd")
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
status=0
XDG_DATA_HOME="$scratch/data" godot --headless --path "$project" --script "$test_script" > "$scratch/log" 2>&1 || status=$?
cat "$scratch/log"
[ "$status" -eq 0 ] && ! grep -q 'SCRIPT ERROR:' "$scratch/log" && grep -qx 'Settings owner closed during relayout' "$scratch/log"
