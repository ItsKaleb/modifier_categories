#!/usr/bin/env bash
# Builds the mod zip: <out dir>/ItsKaleb-ModifierCategories-<version>.zip, or ...-<version>-debug.zip with --debug.
#
#   scripts/build.sh [--debug] [out dir]          (default out dir: build/ in the repository)
#
# - --debug switches on the debug-only lines listed in scripts/debug-flags.sh (the Sorted Pantry's TEST_LOADOUT) in
#   the copy that gets zipped; the source files never change. Without --debug, the build fails unless those lines are
#   in their release form, so a debug setting can't ship by accident.
# - The version comes from mods-unpacked/ItsKaleb-ModifierCategories/manifest.json (MAJOR.MINOR.PATCH), and the
#   manifest's namespace-name must match the mod folder name.
# - The zip's root holds mods-unpacked/ItsKaleb-ModifierCategories/**, file entries only, forward slashes (Godot
#   requires them), in byte order. Godot artefacts (*.import, *.uid, *.translation, .godot/) are left out.
# - Zipping uses `zip` when installed (Linux), otherwise bsdtar: Windows 10/11's built-in tar.exe, or macOS's tar.
#   No Python needed. The finished zip is re-opened and checked; any problem fails the build.
# - The last line printed is the zip's absolute path (dev-install.sh relies on it).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOD_ID="ItsKaleb-ModifierCategories"
MOD_REL="mods-unpacked/$MOD_ID"
MANIFEST="$REPO/$MOD_REL/manifest.json"

fail() { echo "build.sh: $*" >&2; exit 1; }
# shellcheck source=debug-flags.sh
source "$REPO/scripts/debug-flags.sh"

debug=""
out_arg=""
for arg in "$@"; do
	case "$arg" in
		--debug) debug=1 ;;
		-*) fail "unknown option: $arg (usage: scripts/build.sh [--debug] [out dir])" ;;
		*) [ -z "$out_arg" ] || fail "only one out dir can be given"; out_arg="$arg" ;;
	esac
done

# --- manifest ---------------------------------------------------------------------------------------------------
[ -f "$MANIFEST" ] || fail "manifest not found: $MANIFEST"
# First "key": "string value" in the manifest (top-level keys come first; no jq needed).
json_str() { sed -n "s/^[[:space:]]*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$2" | head -n 1; }
version="$(json_str version_number "$MANIFEST")"
namespace="$(json_str namespace "$MANIFEST")"
name="$(json_str name "$MANIFEST")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version_number must be MAJOR.MINOR.PATCH, got '$version'"
[ "$namespace-$name" = "$MOD_ID" ] || fail "manifest namespace-name is '$namespace-$name', expected '$MOD_ID'"

# --- zip tool ---------------------------------------------------------------------------------------------------
BSDTAR=""
if [ -x /c/Windows/System32/tar.exe ]; then BSDTAR=/c/Windows/System32/tar.exe
elif command -v bsdtar >/dev/null 2>&1; then BSDTAR=bsdtar
elif tar --version 2>/dev/null | grep -q bsdtar; then BSDTAR=tar
fi
HAVE_ZIP=""; command -v zip >/dev/null 2>&1 && HAVE_ZIP=1
[ -n "$HAVE_ZIP" ] || [ -n "$BSDTAR" ] || fail "need 'zip' or bsdtar (Windows: C:\\Windows\\System32\\tar.exe) to make the zip"

list_zip() {    # prints the entry names of zip $1
	if [ -n "$BSDTAR" ]; then "$BSDTAR" -t -f "$1"
	elif command -v unzip >/dev/null 2>&1; then unzip -Z1 "$1"
	else fail "need bsdtar or unzip to check the zip"; fi
}
cat_entry() {   # prints entry $2 of zip $1
	if [ -n "$BSDTAR" ]; then "$BSDTAR" -x -O -f "$1" "$2"
	else unzip -p "$1" "$2"; fi
}

# --- files ------------------------------------------------------------------------------------------------------
out_dir="${out_arg:-$REPO/build}"
mkdir -p "$out_dir"
out_dir="$(cd "$out_dir" && pwd)"
suffix=""; [ -n "$debug" ] && suffix="-debug"
zip_path="$out_dir/$MOD_ID-$version$suffix.zip"
stage="$out_dir/.stage-$MOD_ID"
list_file="$out_dir/.$MOD_ID-files.txt"
trap 'cd "$REPO"; rm -rf "$stage" "$list_file"' EXIT   # cd first: Windows can't delete the current folder

cd "$REPO"
find "$MOD_REL" -type f \
	! -name '*.import' ! -name '*.uid' ! -name '*.translation' ! -path '*/.godot/*' \
	| LC_ALL=C sort > "$list_file"
count="$(wc -l < "$list_file" | tr -d ' ')"
[ "$count" -gt 0 ] || fail "no files under $MOD_REL"

# The zip is made from a staging copy, so a debug build can switch lines without touching the source.
rm -rf "$stage"
while IFS= read -r f; do
	mkdir -p "$stage/$(dirname "$f")"
	cp "$f" "$stage/$f"
	echo "  + $f"
done < "$list_file"
if [ -n "$debug" ]; then
	apply_debug_flags "$stage/$MOD_REL" || fail "could not switch the debug lines"
	echo "DEBUG build: debug-only lines switched on (scripts/debug-flags.sh)"
else
	check_release_flags "$stage/$MOD_REL" || fail "release build refused"
fi
cd "$stage"

rm -f "$zip_path"
if [ -n "$HAVE_ZIP" ]; then
	zip -q -X -D "$zip_path" -@ < "$list_file"           # -D: no directory entries
else
	"$BSDTAR" --format zip -c -f "$zip_path" -n -T "$list_file"   # -n: only the listed files, no directory entries
fi

# --- verify -----------------------------------------------------------------------------------------------------
entries="$(list_zip "$zip_path" | tr -d '\r')"
n="$(printf '%s\n' "$entries" | grep -c .)"
[ "$n" -eq "$count" ] || fail "zip has $n entries, expected $count"
if printf '%s\n' "$entries" | grep -q '\\'; then fail "zip has backslashes in entry names"; fi
if printf '%s\n' "$entries" | grep -v "^$MOD_REL/" | grep -q .; then fail "zip has entries outside $MOD_REL/"; fi
for required in manifest.json mod_main.gd; do
	printf '%s\n' "$entries" | grep -qx "$MOD_REL/$required" || fail "zip is missing $MOD_REL/$required"
done
zipped_version="$(cat_entry "$zip_path" "$MOD_REL/manifest.json" | tr -d '\r' \
	| sed -n 's/^[[:space:]]*"version_number"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
[ "$zipped_version" = "$version" ] || fail "version inside the zip is '$zipped_version', expected '$version'"
# The zipped TEST_LOADOUT line must match the build type.
expected_loadout="const TEST_LOADOUT := false"; [ -n "$debug" ] && expected_loadout="const TEST_LOADOUT := true"
cat_entry "$zip_path" "$MOD_REL/sorted_pantry_res.gd" | tr -d '\r' | grep -qxF "$expected_loadout" \
	|| fail "zipped sorted_pantry_res.gd does not contain '$expected_loadout'"

echo "Built $count files, version $version${debug:+ (debug)}"
echo "$zip_path"
