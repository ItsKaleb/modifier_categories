#!/usr/bin/env bash
# Runs the GUT tests headless against a decompiled Sushiamo project.
#
#   scripts/run-tests.sh [--debug] [test name filter]
#
#   --debug   test the mod as a debug build: the debug-only lines in scripts/debug-flags.sh (TEST_LOADOUT) are
#             switched on in the copy that is tested, as `build.sh --debug` does. The source never changes.
#
# Settings (environment variables):
#   GODOT              Godot 4.6.1 console executable. Default: `godot` on PATH, else
#                      .tools/godot/Godot_v4.6.1-stable_win64_console.exe in this repository.
#   SUSHIAMO_PROJECT   The decompiled game project (the folder with project.godot). Default: decompiled/ in this
#                      repository. Both default folders are gitignored; nothing from the game is ever committed.
#
# What it does:
#   1. If the project has no GUT (addons/gut), downloads GUT $GUT_VERSION with curl, unpacks it with bsdtar
#      (Windows' built-in tar.exe) or unzip, and runs one `--import` so Godot registers GUT's classes.
#   2. COPIES the mod to res://mods-unpacked/ItsKaleb-ModifierCategories and tests/ to res://modcat_tests
#      (copies, not links: Git Bash's ln -s silently copies anyway). The copies carry a marker file, and an existing
#      folder without the marker is never touched: the script stops instead.
#   3. Runs GUT. The ModLoader in the project loads the mod like the game does.
#   4. Removes the copies again (also on failure or Ctrl+C), so the project is left as it was found.
# Exit code 0 only if GUT passed, ran at least one test, and printed no SCRIPT ERROR.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOD_ID="ItsKaleb-ModifierCategories"
GUT_VERSION="v9.6.1"   # GUT release for Godot 4.6.x
MARKER=".modcat-test-copy"

fail() { echo "run-tests.sh: $*" >&2; exit 1; }
# shellcheck source=debug-flags.sh
source "$REPO/scripts/debug-flags.sh"

debug=""
filter=""
for arg in "$@"; do
	case "$arg" in
		--debug) debug=1 ;;
		-*) fail "unknown option: $arg (usage: scripts/run-tests.sh [--debug] [test name filter])" ;;
		*) [ -z "$filter" ] || fail "only one test name filter can be given"; filter="$arg" ;;
	esac
done

# --- settings ---------------------------------------------------------------------------------------------------
if [ -z "${GODOT:-}" ]; then
	if command -v godot >/dev/null 2>&1; then GODOT="godot"
	else GODOT="$REPO/.tools/godot/Godot_v4.6.1-stable_win64_console.exe"; fi
fi
command -v "$GODOT" >/dev/null 2>&1 || [ -x "$GODOT" ] || fail "Godot not found: $GODOT (set GODOT)"
PROJECT="${SUSHIAMO_PROJECT:-$REPO/decompiled}"
[ -f "$PROJECT/project.godot" ] || fail "no project.godot in $PROJECT (set SUSHIAMO_PROJECT to a decompiled Sushiamo project)"
PROJECT="$(cd "$PROJECT" && pwd)"

# --- GUT --------------------------------------------------------------------------------------------------------
if [ ! -f "$PROJECT/addons/gut/gut_cmdln.gd" ]; then
	echo "GUT not found in the project: installing GUT $GUT_VERSION into $PROJECT/addons/gut"
	tmp="$(mktemp -d)"
	curl -fsSL -o "$tmp/gut.zip" "https://github.com/bitwes/Gut/archive/refs/tags/$GUT_VERSION.zip"
	if [ -x /c/Windows/System32/tar.exe ]; then (cd "$tmp" && /c/Windows/System32/tar.exe -x -f gut.zip)
	elif command -v bsdtar >/dev/null 2>&1; then (cd "$tmp" && bsdtar -x -f gut.zip)
	elif command -v unzip >/dev/null 2>&1; then (cd "$tmp" && unzip -q gut.zip)
	else fail "need bsdtar or unzip to unpack GUT"; fi
	mkdir -p "$PROJECT/addons"
	cp -r "$tmp"/Gut-*/addons/gut "$PROJECT/addons/gut"
	rm -rf "$tmp"
	echo "Importing the project once (registers GUT's classes)..."
	"$GODOT" --headless --path "$PROJECT" --import >/dev/null 2>&1 || true
fi

# --- copy the mod and the tests in ------------------------------------------------------------------------------
MOD_DEST="$PROJECT/mods-unpacked/$MOD_ID"
TESTS_DEST="$PROJECT/modcat_tests"

remove_copy() {   # removes $1 only if it is one of our marked copies
	if [ -f "$1/$MARKER" ] && [ ! -L "$1" ]; then rm -rf "$1"; fi
}
cleanup() { remove_copy "$MOD_DEST"; remove_copy "$TESTS_DEST"; }

for dest in "$MOD_DEST" "$TESTS_DEST"; do
	if [ -e "$dest" ] || [ -L "$dest" ]; then
		if [ -f "$dest/$MARKER" ] && [ ! -L "$dest" ]; then
			rm -rf "$dest"                      # left over from an interrupted run
		else
			fail "$dest already exists and was not made by this script (a link, or your own files). Remove it first."
		fi
	fi
done
trap cleanup EXIT INT TERM

mkdir -p "$PROJECT/mods-unpacked"
cp -r "$REPO/mods-unpacked/$MOD_ID" "$MOD_DEST"
cp -r "$REPO/tests" "$TESTS_DEST"
touch "$MOD_DEST/$MARKER" "$TESTS_DEST/$MARKER"
if [ -n "$debug" ]; then
	apply_debug_flags "$MOD_DEST" || fail "could not switch the debug lines"
	echo "DEBUG: debug-only lines switched on in the tested copy (scripts/debug-flags.sh)"
fi

# --- run --------------------------------------------------------------------------------------------------------
args=(--headless --path "$PROJECT" -s res://addons/gut/gut_cmdln.gd -gdir=res://modcat_tests -gexit -gdisable_colors -gconfig=)
[ -n "$filter" ] && args+=("-gunit_test_name=$filter")

log="$(mktemp)"
set +e
"$GODOT" "${args[@]}" > "$log" 2>&1
code=$?
set -e
tr -d '\r' < "$log" > "$log.clean"; mv "$log.clean" "$log"

# GUT's part of the output (from its first test script header), plus any script errors anywhere.
script_errors="$(grep -E 'SCRIPT ERROR|Parse Error' "$log" || true)"
sed -n '/^res:\/\/modcat_tests\//,$p' "$log"
if [ -n "$script_errors" ]; then echo; echo "Script errors:"; echo "$script_errors"; fi

passing="$(sed -n 's/^Passing Tests[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$log" | tail -n 1)"
rm -f "$log"
if [ "$code" -ne 0 ] || [ -z "$passing" ] || [ "$passing" -eq 0 ] || [ -n "$script_errors" ]; then
	echo "FAILED (godot exit $code, passing tests: ${passing:-0})" >&2
	exit 1
fi
echo "OK: $passing tests passed"
