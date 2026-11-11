#!/bin/sh
# Run headless Godot on game/ under a timeout, and fail when its output has a script error.
# The Makefile runs every headless Godot step through it.
#
#   tools/godot.sh [-t seconds] [-n tries] <godot args...>
#   tools/godot.sh -t 300 -n 3 --script res://tools/build_resort_scene.gd -- crystal
#
# A tool script that throws keeps Godot running (AGENTS.md), so each try ends after -t
# seconds (default 600). A scene build now and then hangs at startup and passes when run
# again, so builds pass -n 3; a ride keeps the default of one try, since its failures are
# real. The output streams as it runs and is kept in a log under $TMPDIR. GODOT picks the
# binary, as for tools/validate.sh.
set -eu

limit=600 tries=1
while [ $# -gt 1 ]; do
	case $1 in
	-t) limit=$2 ;;
	-n) tries=$2 ;;
	*) break ;;
	esac
	shift 2
done

cd "$(git rev-parse --show-toplevel)"   # the checkout it is run from
[ -r .tools/windows.env ] && . ./.tools/windows.env   # Windows: temp files and caches on this drive (README)
godot=${GODOT:-}
for c in godot /Applications/Godot_mono.app/Contents/MacOS/Godot /Applications/Godot.app/Contents/MacOS/Godot; do
	[ -n "$godot" ] && break
	if command -v "$c" >/dev/null 2>&1; then godot=$(command -v "$c"); elif [ -x "$c" ]; then godot=$c; fi
done
[ -n "$godot" ] || { echo "godot.sh: no Godot found; set GODOT=" >&2; exit 2; }

log=$(mktemp "${TMPDIR:-/tmp}/skiattle-godot.XXXXXX")
try=1
while :; do
	t0=$(date +%s)
	# perl alarm: portable timeout on macOS without coreutils.
	{ rc=0
		perl -e 'alarm shift; exec @ARGV' "$limit" "$godot" --headless --audio-driver Dummy --path game "$@" 2>&1 || rc=$?
		echo "$rc" >"$log.rc"; } | tee "$log"
	rc=$(cat "$log.rc")
	secs=$(($(date +%s) - t0))
	if [ "$rc" = 0 ] && ! grep -qE 'SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script' "$log"; then
		echo "godot.sh: ok in $secs s (try $try of $tries; log $log)"
		exit 0
	fi
	if [ "$rc" = 142 ] || [ "$rc" = 14 ]; then why="timed out after $limit s"; elif [ "$rc" = 0 ]; then why="script error"; else why="exit $rc"; fi
	echo "godot.sh: $why (try $try of $tries, $secs s; log $log)" >&2
	[ "$try" -ge "$tries" ] && exit 1
	try=$((try + 1))
done
