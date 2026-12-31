#!/bin/sh
# Record, diff, and compare full-precision headless ride traces across maps and profiles.
#
#   tools/ride_trace.sh record <dir> [area ...]  Record traces for city, baker, stevens, crystal (default all).
#   tools/ride_trace.sh diff <dir-a> <dir-b>     Exit 0 when all traces match byte for byte, else show first divergence.
#   tools/ride_trace.sh compare <dir-a> <dir-b>  Compare pass/fail, time, falls, speed, and margins via ride_compare.py.
#
# Each recorded area/profile pair writes <area>_<rider>.trace and copies its results to
# <area>_<rider>.json. Set TRACE_JOBS for parallelism (default 3) and TRACE_RIDERS for
# profiles (default "ski snowboard snowskate"). Requires generated scene data on disk.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
self=$root/tools/${0##*/}   # $0 can be relative to the directory it was run from
cd "$root"
[ -r .tools/windows.env ] && . ./.tools/windows.env   # Windows: temp files, caches and python3 (README)
godot=${GODOT:-}
for c in godot /Applications/Godot_mono.app/Contents/MacOS/Godot /Applications/Godot.app/Contents/MacOS/Godot; do
	[ -n "$godot" ] && break
	if command -v "$c" >/dev/null 2>&1; then godot=$(command -v "$c"); elif [ -x "$c" ]; then godot=$c; fi
done

case ${1:-} in
one) # one <dir> <area> <rider>: what record runs for each pair
	dir=$2 area=$3 rider=$4
	case $dir in /*) ;; *) dir="$root/$dir" ;; esac
	file="$dir/${area}_$rider.trace"
	log="$dir/${area}_$rider.log"
	if [ "$area" = city ]; then scene=; else scene="--scene res://resorts/$area/$area.tscn"; fi
	t0=$(date +%s)
	: >"$file"  # A failed launch must not inherit a previous trace's done line.
	# shellcheck disable=SC2086
	GODOT=$godot tools/headless.sh "${TRACE_LIMIT:-5400}" \
		--script res://tools/test_runs.gd -- $scene --rider "$rider" --trace "$file" >"$log" 2>&1 || true
	if tail -1 "$file" 2>/dev/null | grep -q '^done ' && ! grep -Eq 'SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script' "$log"; then
		echo "$area $rider: $(tail -1 "$file"), $(grep -c ' PASS ' "$log" || true) pass, in $(($(date +%s) - t0)) s"
		out=game/ride_test_out
		[ "$area" = city ] || out=game/resorts/$area/ride_test_out
		[ "$rider" = ski ] || out=${out}_$rider
		cp "$out.json" "$dir/${area}_$rider.json"
	else
		echo "$area $rider: NO WHOLE TRACE after $(($(date +%s) - t0)) s (see $log)" >&2
		exit 255  # xargs stops at 255
	fi
	;;
record)
	jobs=$(sh tools/ride_jobs.sh TRACE_JOBS)
	dir=$2
	shift 2
	[ $# -gt 0 ] || set -- city baker stevens crystal
	mkdir -p "$dir"
	t0=$(date +%s)
	for area in "$@"; do
		for rider in ${TRACE_RIDERS:-ski snowboard snowskate}; do
			echo "$area $rider"
		done
	done | xargs -P "$jobs" -L 1 sh "$self" one "$dir"
	echo "ride_trace: recorded in $(($(date +%s) - t0)) s"
	;;
diff)
	bad=0
	for a in "$2"/*.trace; do
		name=$(basename "$a")
		if cmp -s "$a" "$3/$name"; then
			echo "same: $name ($(grep -c '^run ' "$a") runs, $(grep -c '^[0-9]' "$a") seconds)"
		else
			echo "DIFFERS: $name"
			python3 -I tools/ride_compare.py --trace "$a" "$3/$name" | cut -c1-400 || true
			bad=1
		fi
	done
	exit $bad
	;;
compare)
	exec python3 -I tools/ride_compare.py "$2" "$3"
	;;
*)
	sed -n 2,10p "$self" >&2
	exit 2
	;;
esac
