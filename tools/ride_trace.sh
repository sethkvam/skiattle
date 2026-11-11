#!/bin/sh
# Full-precision ride traces (AGENTS.md: record one before refactoring rider code, and diff it after).
# Rides every run of the city and the three ski areas on all three profiles, with test_runs.gd's
# --trace, and writes one file per area and profile.
#
#   tools/ride_trace.sh record <dir> [area ...]    area: city baker stevens crystal (default all)
#   tools/ride_trace.sh diff <dir-a> <dir-b>       exit 0 when every trace in both is byte for byte equal;
#                                                  one that differs shows where each run first parted
#   tools/ride_trace.sh compare <dir-a> <dir-b>    what moved, run by run: time, falls, speed, pass (ride_compare.py)
#
# Each ride also keeps its results beside its trace, as <area>_<rider>.json, since the next ride
# overwrites ride_test_out.json. TRACE_JOBS sets how many ride at once (default 3), and TRACE_RIDERS
# which profiles (default "ski snowboard snowskate"). A run on any profile can fail its ride test (the
# snowskate isn't in the gate) and still leave a whole trace, so a trace counts once it reaches its
# "done" line. Each ride prints its elapsed time. Needs the generated data, as validate.sh does.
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
	# shellcheck disable=SC2086
	perl -e 'alarm shift; exec @ARGV' "${TRACE_LIMIT:-5400}" "$godot" --headless --audio-driver Dummy --fixed-fps 60 --path game \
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
	dir=$2
	shift 2
	[ $# -gt 0 ] || set -- city baker stevens crystal
	mkdir -p "$dir"
	t0=$(date +%s)
	for area in "$@"; do
		for rider in ${TRACE_RIDERS:-ski snowboard snowskate}; do
			echo "$area $rider"
		done
	done | xargs -P "${TRACE_JOBS:-3}" -L 1 sh "$self" one "$dir"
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
	sed -n 2,15p "$self" >&2
	exit 2
	;;
esac
