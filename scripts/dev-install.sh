#!/usr/bin/env bash
# Builds the mod and installs the zip into the game's mods/ folder.
#
#   scripts/dev-install.sh [--debug] [--run]
#
#   --debug   install a debug build (`build.sh --debug`: the Sorted Pantry's test loadout is on).
#   --run     also start the game (with --log-debug) after installing.
#
# Settings (environment variable):
#   SUSHIAMO_GAME_DIR   The Sushiamo install folder (with Sushiamo.exe).
#                       Default: C:\Program Files (x86)\Steam\steamapps\common\Sushiamo
#
# The zip replaces any build of the same name; every other zip of this mod (other versions, and the debug/release
# variant) is removed from mods/, so the game never loads the mod twice.
# Zips are the only install that works in the exported game (it never loads a <game>/mods-unpacked folder).
# The game must be closed while installing, so the zip is not in use: the script stops if Sushiamo is running.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOD_ID="ItsKaleb-ModifierCategories"
GAME_DIR="${SUSHIAMO_GAME_DIR:-/c/Program Files (x86)/Steam/steamapps/common/Sushiamo}"

fail() { echo "dev-install.sh: $*" >&2; exit 1; }

run=""
build_args=()
for arg in "$@"; do
	case "$arg" in
		--run) run=1 ;;
		--debug) build_args+=(--debug) ;;
		*) fail "unknown option: $arg (usage: scripts/dev-install.sh [--debug] [--run])" ;;
	esac
done

[ -d "$GAME_DIR" ] || fail "game folder not found: $GAME_DIR (set SUSHIAMO_GAME_DIR)"

game_running() {
	if command -v tasklist >/dev/null 2>&1; then
		tasklist //FI "IMAGENAME eq Sushiamo.exe" 2>/dev/null | grep -qi "Sushiamo.exe"
	else
		pgrep -f Sushiamo >/dev/null 2>&1
	fi
}
if game_running; then fail "Sushiamo is running. Close the game first, then run this again."; fi

zip_path="$("$REPO/scripts/build.sh" ${build_args[@]+"${build_args[@]}"} | tee /dev/stderr | tail -n 1)"
[ -f "$zip_path" ] || fail "build did not produce a zip"
zip_name="$(basename "$zip_path")"

mods_dir="$GAME_DIR/mods"
mkdir -p "$mods_dir"
for old in "$mods_dir/$MOD_ID"-*.zip; do
	[ -e "$old" ] || continue
	[ "$(basename "$old")" = "$zip_name" ] && continue
	echo "Removing old build: $old"
	rm -f "$old"
done
cp -f "$zip_path" "$mods_dir/$zip_name"
echo "Installed: $mods_dir/$zip_name"

if [ -d "$GAME_DIR/mods-unpacked/$MOD_ID" ]; then
	echo "Note: $GAME_DIR/mods-unpacked/$MOD_ID exists. The exported game never loads it; you can delete it."
fi

if [ -n "$run" ]; then
	exe="$GAME_DIR/Sushiamo.exe"
	[ -f "$exe" ] || exe="$GAME_DIR/Sushiamo"
	[ -f "$exe" ] || fail "game executable not found in $GAME_DIR"
	echo "Starting the game..."
	# The whole background subshell is detached from this script's output too, not just the game: in Git Bash the
	# subshell stays alive as the game's parent, and if it kept the output open, `dev-install.sh --run | tail` (or
	# any caller reading the output) would wait until the game closed.
	( cd "$GAME_DIR" && nohup "$exe" --log-debug >/dev/null 2>&1 & ) </dev/null >/dev/null 2>&1
fi
