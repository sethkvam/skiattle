#!/bin/sh
# Verify that ride physics results do not depend on which run rode immediately before.
#
#   tools/ride_order.sh <dir>     Ride the orders into <dir> as traces and compare them.
#
# Rides High Point, Interlaken, and Kinnear Park on skis and snowboard, each first in a
# fresh scene and, in the scenes the other two are first in, immediately after Lumen Field
# big air and after Red Square. Every tick's rider state is hashed into a SHA-256 digest, and
# every later ride must match the hash and result of the one that rode first. Three scenes a
# rider give all of it. Set ORDER_JOBS to tune parallelism (default 4).
#
# Scope note: the two preceding runs exercise leftover floor contacts and velocity, not
# grinds, wall rides, webs, or skins change-overs (covered by test_rider_physics.gd).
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
	sed -n 2,4p "$self" >&2
	exit 2
	;;
one) # one <dir> <rider> <list>: what the step runs for each pair
	dir=$2 rider=$3 list=$4
	case $list in
	from_high) set -- "$high" "$lumen" "$ravine" "$red" "$kinnear" ;;
	from_ravine) set -- "$ravine" "$lumen" "$kinnear" "$red" "$high" ;;
	from_kinnear) set -- "$kinnear" "$lumen" "$high" "$red" "$ravine" ;;
	*)
		echo "ride_order: no list $list" >&2
		exit 255
		;;
	esac
	base="$dir/${rider}_$list"
	t0=$(date +%s)
	: >"$base.trace"  # A failed launch must not inherit a previous trace's done line.
	GODOT=$godot tools/headless.sh "${ORDER_LIMIT:-600}" \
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
	jobs=$(sh tools/ride_jobs.sh ORDER_JOBS)
	dir=$1
	mkdir -p "$dir"
	case $dir in /*) ;; *) dir="$PWD/$dir" ;; esac
	t0=$(date +%s)
	for rider in ski snowboard; do
		for list in from_high from_ravine from_kinnear; do
			echo "$rider $list"
		done
	done | xargs -P "$jobs" -L 1 sh "$self" one "$dir"
	python3 -I tools/ride_compare.py --orders "$dir"
	echo "ride_order: every order the same, in $(($(date +%s) - t0)) s"
	;;
esac
