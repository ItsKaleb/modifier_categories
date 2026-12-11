# Debug-build switches, shared by build.sh and run-tests.sh (sourced, not run).
#
# GDScript has no build flags, so a debug build edits the COPY of the mod it zips or tests: each entry below is
# [file in the mod folder] [line as committed] [line in a debug build]. The source files never change.
# A release build checks that every line is still exactly its committed (release) form.

DEBUG_SWITCHES=(
	"sorted_pantry_res.gd" "const TEST_LOADOUT := false" "const TEST_LOADOUT := true"
)

# check_release_flags <mod dir>: fails unless every switch line is in its release form.
check_release_flags() {
	local dir="$1" i file release
	for ((i = 0; i < ${#DEBUG_SWITCHES[@]}; i += 3)); do
		file="${DEBUG_SWITCHES[i]}"; release="${DEBUG_SWITCHES[i+1]}"
		if ! tr -d '\r' < "$dir/$file" | grep -qxF "$release"; then
			echo "$file must contain the line '$release' (debug builds switch it; don't edit it by hand)" >&2
			return 1
		fi
	done
}

# apply_debug_flags <copy of the mod dir>: switches every line to its debug form in that copy.
apply_debug_flags() {
	local dir="$1" i file release debug
	for ((i = 0; i < ${#DEBUG_SWITCHES[@]}; i += 3)); do
		file="${DEBUG_SWITCHES[i]}"; release="${DEBUG_SWITCHES[i+1]}"; debug="${DEBUG_SWITCHES[i+2]}"
		tr -d '\r' < "$dir/$file" | grep -qxF "$release" || { echo "$file: line '$release' not found" >&2; return 1; }
		# Whole-line replace via awk (no sed escaping of the line's text needed).
		awk -v from="$release" -v to="$debug" '{ line = $0; sub(/\r$/, "", line); print (line == from ? to : $0) }' \
			"$dir/$file" > "$dir/$file.tmp" && mv "$dir/$file.tmp" "$dir/$file"
		tr -d '\r' < "$dir/$file" | grep -qxF "$debug" || { echo "$file: switching to '$debug' failed" >&2; return 1; }
	done
}
