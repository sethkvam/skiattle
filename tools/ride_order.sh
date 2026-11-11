#!/bin/sh
# Whether a run's result depends on what rode before it (task T4). On skis and on the board, rides High Point,
# Interlaken and Kinnear Park each alone in a new scene, and each straight after Lumen Field's big air and after
# Red Square, then compares them: the tick hash and the whole result must match in every order.
#
#   tools/ride_order.sh <dir>     rides into <dir>, then compares; exit 0 when every order matches
#
# Why these: on main before T4 every one of the 12 comparisons parted at tick 1, since the first tick after place()
# read the floor the last ride ended on. Those three runs are the three that showed it (the board's Colman Pool on High
# Point, the falls on the ravine, Kai's on Kinnear), and the two before them are the two orders that sank the board:
# one ends on the big air's level run-out, one on a 10° slope, so they leave different floors and speeds behind.
# The hash folds the rider's state on every tick, so a leak that never reaches a fall still shows.
#
# Each process rides one list, and each after-list rides its run before every target, so a target is always straight after
# it; ORDER_JOBS rides at once (default 4). Under 2 min at a quiet load. test_rider_physics.gd checks the variables place()
# clears directly; this checks what no list of variables shows, such as the engine's own floor.
#
# What it doesn't cover: the two before-runs leave a floor and a speed behind, and neither holds a grind, a wall ride, a web or a
# skins change-over, so "12 of 12" says nothing of what those leave. Those rest on test_rider_physics.gd's reset test alone.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
self=$root/tools/${0##*/}   # $0 can be relative to the directory it was run from
cd "$root"
godot=${GODOT:-}
for c in godot /Applications/Godot_mono.app/Contents/MacOS/Godot /Applications/Godot.app/Contents/MacOS/Godot; do
	[ -n "$godot" ] && break
	if command -v "$c" >/dev/null 2>&1; then godot=$(command -v "$c"); elif [ -x "$c" ]; then godot=$c; fi
done

high="High Point to the Fauntleroy ferry"
ravine="Interlaken ravine"
kinnear="Kinnear Park to Elliott Avenue"
lumen="Lumen Field big air"
red="Red Square to Husky Stadium"

case ${1:-} in
"" | -h | --help)
	sed -n 2,6p "$self" >&2
	exit 2
	;;
one) # one <dir> <rider> <list>: what the step runs for each pair
	dir=$2 rider=$3 list=$4
	case $list in
	alone_high) set -- "$high" ;;
	alone_ravine) set -- "$ravine" ;;
	alone_kinnear) set -- "$kinnear" ;;
	after_lumen) set -- "$lumen" "$high" "$lumen" "$ravine" "$lumen" "$kinnear" ;;
	after_red) set -- "$red" "$high" "$red" "$ravine" "$red" "$kinnear" ;;
	*)
		echo "ride_order: no list $list" >&2
		exit 255
		;;
	esac
	base="$dir/${rider}_$list"
	t0=$(date +%s)
	perl -e 'alarm shift; exec @ARGV' "${ORDER_LIMIT:-600}" "$godot" --headless --audio-driver Dummy --fixed-fps 60 --path game \
		--script res://tools/test_runs.gd -- --rider "$rider" --trace "$base.trace" --out "$base.json" --order "$@" >"$base.log" 2>&1 || true
	if tail -1 "$base.trace" 2>/dev/null | grep -q '^done ' && ! grep -Eq 'SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script' "$base.log"; then
		echo "$rider $list: $(tail -1 "$base.trace") in $(($(date +%s) - t0)) s"
	else
		echo "ride_order: $rider $list left no whole trace after $(($(date +%s) - t0)) s (see $base.log)" >&2
		tail -20 "$base.log" >&2
		exit 255 # xargs stops at 255
	fi
	;;
*)
	dir=$1
	mkdir -p "$dir"
	case $dir in /*) ;; *) dir="$PWD/$dir" ;; esac
	t0=$(date +%s)
	for rider in ski snowboard; do
		for list in alone_high alone_ravine alone_kinnear after_lumen after_red; do
			echo "$rider $list"
		done
	done | xargs -P "${ORDER_JOBS:-4}" -L 1 sh "$self" one "$dir"
	python3 -I tools/ride_compare.py --orders "$dir"
	echo "ride_order: every order the same, in $(($(date +%s) - t0)) s"
	;;
esac
