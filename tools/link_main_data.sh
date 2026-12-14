#!/bin/sh
# Populate a git worktree with untracked data and generated assets from the main checkout.
#
#   tools/link_main_data.sh    Run from anywhere inside a git worktree.
#
# Symlinks .tools (the conda environment) and uses copy-on-write APFS clones (cp -c) for
# data/, game/.godot, and generated game assets so rebuilds stay isolated without using
# extra disk space. Falls back to symlinks if cloning is unsupported. Existing paths in
# the worktree are left untouched. On Windows under Git Bash, creates NTFS junctions for
# .tools and data/ and copies generated game files.
set -eu

case $(uname -s) in
MINGW* | MSYS* | CYGWIN*) windows=1 ;;
*) windows=0 ;;
esac

symlink() { # symlink <target> <link>
	if [ "$windows" = 0 ]; then
		ln -s "$1" "$2"
	else
		MSYS2_ARG_CONV_EXCL='*' cmd /c mklink /J "$(cygpath -w "$2")" "$(cygpath -w "$1")" >/dev/null
	fi
}

here=$(git rev-parse --show-toplevel)
main=$(cd "$(git rev-parse --git-common-dir)/.." && pwd -P)
here=$(cd "$here" && pwd -P)
if [ "$here" = "$main" ]; then
	echo "This is the main checkout ($main); run it from a worktree." >&2
	exit 1
fi

cloned=0 linked=0 skipped=0 missing=0

link() {
	if [ -e "$here/$1" ] || [ -L "$here/$1" ]; then
		skipped=$((skipped + 1))
		return
	fi
	symlink "$main/$1" "$here/$1"
	echo "linked  $1"
	linked=$((linked + 1))
}

clone() {
	if [ ! -e "$main/$1" ]; then
		echo "missing $1 (not in $main; build it there, see README)"
		missing=$((missing + 1))
		return
	fi
	if [ -e "$here/$1" ] || [ -L "$here/$1" ]; then
		skipped=$((skipped + 1))
		return
	fi
	mkdir -p "$(dirname "$here/$1")"
	if [ "$windows" = 1 ] && [ "$1" != data ]; then
		cp -pR "$main/$1" "$here/$1"
		echo "copied  $1"
		cloned=$((cloned + 1))
	elif [ "$windows" = 0 ] && cp -cpR "$main/$1" "$here/$1" 2>/dev/null; then
		echo "cloned  $1"
		cloned=$((cloned + 1))
	else
		echo "warning: can't clone $1 on this volume; symlinked, so writes reach the main checkout" >&2
		symlink "$main/$1" "$here/$1"
		linked=$((linked + 1))
	fi
}

start=$(date +%s)
link .tools
clone data
# Godot's import cache: without it every glb and texture reimports (minutes).
clone game/.godot
# The generated files .gitignore lists under game/.
for f in terrain_data assets/buildings assets/trees assets/spots assets/features assets/street_sites seattle.tscn \
	manifest.json checkpoints.json captures.json resorts; do
	clone "game/$f"
done
for f in "$main"/game/assets/*.glb "$main"/game/assets/*.glb.import; do
	[ -e "$f" ] && clone "game/assets/${f##*/}"
done

echo "$cloned cloned, $linked linked, $skipped already present, $missing missing" \
	"in $(($(date +%s) - start)) s"
if [ ! -e "$here/data/out/street_spots.json" ]; then
	echo "note: data/out/street_spots.json isn't built yet:" \
		"(cd pipeline && ../.tools/env/bin/python 56_street_spots.py)"
fi
# Warn early if main's generated data lags behind a baseline or scene stamp expected by this branch's gate.
[ -r "$here/.tools/windows.env" ] && . "$here/.tools/windows.env"   # Windows: python3 (README)
python3 -I "$here/tools/count_courses.py" "$here" || true
python3 -I "$here/tools/check_scenes.py" || true
