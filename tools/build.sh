#!/usr/bin/env bash
# Builds the single-file programs for Linux and Windows into build/.
# Usage: tools/build.sh <godot program> <folder with the export templates of the same version>
set -euo pipefail

godot=$1
templates=$2
project=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)

# Gives Godot a settings folder of its own that points to the templates.
prepare() {
	mkdir -p "$work/godot/export_templates" "$project/build"
	touch "$project/build/.gdignore"
	ln -s "$templates" "$work/godot/export_templates/$(cat "$templates/version.txt")"
}

# Builds one preset from export_presets.cfg.
build() {
	XDG_DATA_HOME=$work XDG_CONFIG_HOME=$work XDG_CACHE_HOME=$work \
		"$godot" --headless --path "$project" --export-release "$1" "build/$2" 2>&1 | tee "$work/log"
	# Godot reports success even when a part of the program is missing.
	if grep -q "ERROR" "$work/log"; then
		echo "Building for $1 failed" >&2
		exit 1
	fi
}

prepare
build Linux ShogoKai.x86_64
build Windows ShogoKai.exe
ls -l "$project/build"
