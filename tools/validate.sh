#!/bin/sh
# The merge gate: every headless check in one command, with a timeout on each Godot run
# and a scan of its log for script errors (a tool script that throws keeps the process
# alive, so a hang is the usual symptom of a bug).
#
#   tools/validate.sh            everything: tracker, scenes, physics, city runs, features, wall rides and grinds, ride mode,
#                                events, the spot book, biathlon, survival, ghosts and rivals, free-ride, the secret buildings, bus, trees,
#                                settings, sound, the banked slalom, the ski areas' events, the heli, the walker, ski areas
#   tools/validate.sh quick      tracker, scenes, physics, the figure, ride mode (about a minute)
#   tools/validate.sh city       + the twelve city runs and the three event courses on skis and on the
#                                snowboard, the built features, wall rides, a grind down real rails,
#                                a web onto a roof, the events, the spot book, the biathlon, the survival, ghosts and rivals, free-ride, the walker and the secret buildings (about 15 min more)
#   GODOT=/path/to/godot tools/validate.sh
#
# Each ski area passes when it rides at least its baseline below, on skis and on the
# snowboard (D1). Since T1 and S3 every run rides, so the baselines are the run counts; a
# PR that adds runs raises them, and nothing lowers one.
#
# Needs the generated data (game/seattle.tscn, game/resorts/...). In a worktree run
# tools/link_main_data.sh first. tools/check_scenes.py fails before the first ride if a scene
# was not built from the files beside it, and prints the command that fixes it.
# Exit 1 on the first failure; the failing log is printed.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
[ -r .tools/windows.env ] && . ./.tools/windows.env   # Windows: temp files and caches on this drive (README)
mode=${1:-all}
# The gate's Python is stdlib only, so any python3 will do; on Windows that name is usually the Store's stub, which exits 49.
py=python3
python3 -c '' >/dev/null 2>&1 || py=.tools/env/bin/python

godot=${GODOT:-}
for c in godot /Applications/Godot_mono.app/Contents/MacOS/Godot /Applications/Godot.app/Contents/MacOS/Godot; do
	[ -n "$godot" ] && break
	if command -v "$c" >/dev/null 2>&1; then godot=$(command -v "$c"); elif [ -x "$c" ]; then godot=$c; fi
done
[ -n "$godot" ] || { echo "validate: no Godot found; set GODOT=" >&2; exit 2; }

# Runs that must pass per ski area: all of them on main at 9815b02 (2026-10-23), Baker's six from K2, and K3's race.
baseline_baker=45
baseline_stevens=75
baseline_crystal=139

logdir=$(mktemp -d "${TMPDIR:-/tmp}/skiattle-validate.XXXXXX")
started=$(date +%s)
echo "Godot: $("$godot" --version 2>/dev/null | head -1)  logs: $logdir"

elapsed() { echo "$(($(date +%s) - $1)) s"; }

run_godot() { # run_godot <name> <timeout-s> <args...>
	name=$1 limit=$2
	shift 2
	t0=$(date +%s)
	log="$logdir/$name.log"
	printf '==> %s\n' "$name"
	# perl alarm: portable timeout on macOS without coreutils.
	if perl -e 'alarm shift; exec @ARGV' "$limit" "$godot" --headless --audio-driver Dummy --fixed-fps 60 --path game "$@" >"$log" 2>&1; then
		rc=0
	else
		rc=$?
	fi
	if grep -Eq 'SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script' "$log"; then
		echo "validate: $name logged a script error" >&2
		tail -60 "$log" >&2
		exit 1
	fi
	if [ $rc -eq 142 ] || [ $rc -eq 14 ]; then
		echo "validate: $name hung past ${limit}s (a tool script that throws keeps Godot alive)" >&2
		tail -60 "$log" >&2
		exit 1
	fi
	if [ $rc -ne 0 ]; then
		echo "validate: $name failed (exit $rc)" >&2
		tail -60 "$log" >&2
		exit 1
	fi
	grep -E 'PASS|FAIL|finish|/[0-9]+ ' "$log" | tail -8 | sed 's/^/    /'
	echo "    $name in $(elapsed "$t0")"
}

run_resort() { # run_resort <key> <baseline> <rider>: test_runs.gd exits 1 on any failure, so count instead
	key=$1 want=$2 rider=$3
	t0=$(date +%s)
	name="runs_${key}_$rider"
	log="$logdir/$name.log"
	printf '==> %s\n' "$name"
	perl -e 'alarm shift; exec @ARGV' 900 "$godot" --headless --audio-driver Dummy --fixed-fps 60 --path game \
		--script res://tools/test_runs.gd -- --scene "res://resorts/$key/$key.tscn" --rider "$rider" >"$log" 2>&1 || true
	if grep -Eq 'SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script' "$log"; then
		echo "validate: $name logged a script error" >&2
		tail -60 "$log" >&2
		exit 1
	fi
	total=$(sed -n 's/^\([0-9]*\) runs,.*/\1/p' "$log" | tail -1)
	if [ -z "$total" ]; then
		echo "validate: $name did not finish (hung or crashed)" >&2
		tail -60 "$log" >&2
		exit 1
	fi
	passed=$(grep -c ' PASS ' "$log" || true)
	grep ' FAIL ' "$log" | cut -c1-70 | sed 's/^/    /'
	echo "    $passed/$total ride (baseline $want) in $(elapsed "$t0")"
	if [ "$passed" -lt "$want" ]; then
		echo "validate: $name rode $passed/$total, under the baseline of $want" >&2
		exit 1
	fi
}

echo "==> tracker"
tools/tracker.sh check
tools/test_tracker.sh

echo "==> scenes"
"$py" -I tools/test_check_scenes.py
"$py" -I tools/check_scenes.py

run_godot physics 300 --script res://tools/test_rider_physics.gd
run_godot rider_figure 120 --script res://tools/test_rider_figure.gd
run_godot ride_mode 300 --script res://tools/test_ride_mode.gd

if [ "$mode" = city ] || [ "$mode" = all ]; then
	run_godot city_runs_ski 900 --script res://tools/test_runs.gd -- --rider ski
	run_godot city_runs_snowboard 900 --script res://tools/test_runs.gd -- --rider snowboard
	run_godot features 300 --script res://tools/test_features.gd
	run_godot wall_rides 300 --script res://tools/test_wall_rides.gd
	run_godot grinds 300 --script res://tools/test_grinds.gd
	run_godot web 300 --script res://tools/test_web.gd
	run_godot events 600 --script res://tools/test_events.gd
	run_godot spot_book 600 --script res://tools/test_spot_book.gd
	run_godot biathlon 600 --script res://tools/test_biathlon.gd
	run_godot survival 600 --script res://tools/test_survival.gd
	[ -f game/assets/central_library_interior.glb ] || { echo "validate: the library's inside isn't built (make library)" >&2; exit 1; }
	run_godot secrets 600 --script res://tools/test_secrets.gd -- "$logdir/secrets_save.json"
	run_godot secrets_restart 300 --script res://tools/test_secrets.gd -- --after-restart "$logdir/secrets_save.json"
	run_godot rivals 1500 --script res://tools/test_rivals.gd
	run_godot capture_riders 300 --script res://tools/capture.gd -- --riders
	run_godot free_ride 600 --script res://tools/test_free_ride.gd
	run_godot walker 600 --script res://tools/test_walker.gd
fi
if [ "$mode" = all ]; then
	run_godot bus 300 --script res://tools/test_bus.gd
	# The trunk, gap and small conifer the collision test probes, picked from each map's tiles each run.
	for area in city baker stevens crystal; do
		if ! "$py" tools/tree_probe.py "$logdir/tree_probe_$area.json" "$area" >"$logdir/tree_probe_$area.log" 2>&1; then
			echo "validate: tools/tree_probe.py $area failed" >&2
			cat "$logdir/tree_probe_$area.log" >&2
			exit 1
		fi
		run_godot "tree_collision_$area" 300 --script res://tools/test_tree_collision.gd -- "$logdir/tree_probe_$area.json"
	done
	run_godot settings 300 --script res://tools/test_settings.gd
	# The sound layer's checks, then the same ride with the layer gone: it reads the rider and writes
	# nothing to it, so frame for frame the two must be the same (test_runs.gd has no Ride node to hear).
	run_godot sound 300 --script res://tools/test_sound.gd -- --trace "$logdir/sound_on.trace"
	run_godot sound_off 300 --script res://tools/test_sound.gd -- --no-sound --trace "$logdir/sound_off.trace"
	if ! cmp "$logdir/sound_on.trace" "$logdir/sound_off.trace"; then
		echo "validate: the sound layer moved the ride: $logdir/sound_on.trace against sound_off.trace" >&2
		exit 1
	fi
	echo "    ride trace the same with and without sound: $(wc -l <"$logdir/sound_on.trace" | tr -d ' ') frames"
	run_godot banked_slalom 300 --script res://tools/test_banked_slalom.gd
	run_godot resort_events 900 --script res://tools/test_resort_events.gd
	run_godot heli 600 --script res://tools/test_heli.gd
	for rider in ski snowboard; do
		run_resort baker "$baseline_baker" "$rider"
		run_resort stevens "$baseline_stevens" "$rider"
		run_resort crystal "$baseline_crystal" "$rider"
	done
fi

echo "validate: ok ($mode) in $(elapsed "$started")"
