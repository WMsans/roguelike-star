#!/bin/sh
# The playtest CLI (README.md, PLAYTESTER.md), always with the flags that make fights reproduce.
#   tools/playtest/play.sh <run_dir> <command> [args...]
exec godot --headless --fixed-fps 60 --path "$(dirname "$0")/../.." -s res://tools/playtest/play.gd -- "$@"
