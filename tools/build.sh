#!/usr/bin/env bash
# Builds the single-file programs for Linux and Windows into build/.
# Usage: tools/build.sh <godot program> <folder with the export templates of the same version>
set -euo pipefail

godot=$1
templates=$(cd "$2" && pwd)
project=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Gives Godot a settings folder of its own that points to the templates. On Linux
# Godot looks for it where XDG_DATA_HOME says, on macOS under the home folder.
prepare() {
	local data="$work/godot"
	if [ "$(uname)" = Darwin ]; then
		data="$work/Library/Application Support/Godot"
	fi
	mkdir -p "$data/export_templates" "$project/build"
	touch "$project/build/.gdignore"
	ln -s "$templates" "$data/export_templates/$(cat "$templates/version.txt")"
}

# Builds one preset from export_presets.cfg.
build() {
	local home=$HOME
	if [ "$(uname)" = Darwin ]; then
		home=$work
	fi
	# The program from the build before goes first: if this one fails without
	# saying so, nothing old is left to be taken for new.
	rm -f "$project/build/$2"
	HOME=$home XDG_DATA_HOME=$work XDG_CONFIG_HOME=$work XDG_CACHE_HOME=$work \
		"$godot" --headless --path "$project" --export-release "$1" "build/$2" 2>&1 | tee "$work/log"
	# Godot reports success even when a part of the program is missing.
	if grep -q "ERROR" "$work/log" || [ ! -s "$project/build/$2" ]; then
		echo "Building for $1 failed" >&2
		exit 1
	fi
}

prepare
build Linux ShogoKai.x86_64
build Windows ShogoKai.exe
ls -l "$project/build"
