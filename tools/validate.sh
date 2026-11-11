#!/bin/sh
# The merge gate: every headless check in one command, with a timeout on each Godot run
# and a scan of its log for script errors (a tool script that throws keeps the process
# alive, so a hang is the usual symptom of a bug).
#
#   tools/validate.sh            every step; --list names them, so this comment needn't
#   tools/validate.sh quick      the steps a worker runs often (about a minute)
#   tools/validate.sh city       quick, plus the city's (about 25 min more)
#   GODOT=/path/to/godot tools/validate.sh
#
#   --list                       the mode's steps in order, running nothing
#   --keep-going                 go on past a failure and name every step that failed; exit 1 if any did
#   --from <step>                start at that step, after a failure
#   --only <step>[,<step>]       only those steps
#
# Only a whole mode prints "validate: ok". A run with --from or --only ends "validate: partial"; it is
# a PR's gate when its steps are the ones tools/gate_steps.py printed (AGENTS.md, "The gate"). A step
# that isn't Godot goes through run_step, so that --list doesn't run it. Each step's line gives the
# load average, to tell a real failure from a busy machine.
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
self=$root/tools/${0##*/}   # $0 can be relative to the directory it was run from
cd "$root"
[ -r .tools/windows.env ] && . ./.tools/windows.env   # Windows: temp files, caches and python3 (README)
mode=all listing=0 keep_going=0 from= only= reached=0 failed= ran=0
usage() { sed -n 2,28p "$self" >&2; exit 2; }
while [ $# -gt 0 ]; do
	case $1 in
	quick | city | all) mode=$1 ;;
	--list) listing=1 ;;
	--keep-going) keep_going=1 ;;
	--from) [ $# -gt 1 ] || usage; from=$2; shift ;;
	--only) [ $# -gt 1 ] || usage; only=$2; shift ;;
	*) echo "validate: unknown argument: $1" >&2; usage ;;
	esac
	shift
done
[ -z "$from" ] || [ -z "$only" ] || { echo "validate: --from or --only, not both" >&2; exit 2; }
if [ "$listing" = 0 ]; then
	steps=$(sh "$self" --list "$mode")
	for step in $from $(printf '%s' "$only" | tr ',' ' '); do
		printf '%s\n' "$steps" | grep -qx "$step" || { echo "validate: no step \"$step\" in $mode; --list names them" >&2; exit 2; }
	done
fi

godot=${GODOT:-}
for c in godot /Applications/Godot_mono.app/Contents/MacOS/Godot /Applications/Godot.app/Contents/MacOS/Godot; do
	[ -n "$godot" ] && break
	if command -v "$c" >/dev/null 2>&1; then godot=$(command -v "$c"); elif [ -x "$c" ]; then godot=$c; fi
done
[ -n "$godot" ] || [ "$listing" = 1 ] || { echo "validate: no Godot found; set GODOT=" >&2; exit 2; }

# Runs that must pass per ski area: all of them on main at 9815b02 (2026-10-23), Baker's six from K2, and K3's race.
baseline_baker=45
baseline_stevens=75
baseline_crystal=139

logdir=   # empty under --list, where the steps' arguments are expanded but never run
if [ "$listing" = 0 ]; then
	logdir=$(mktemp -d "${TMPDIR:-/tmp}/skiattle-validate.XXXXXX")
	started=$(date +%s)
	echo "Godot: $("$godot" --version 2>/dev/null | head -1)  logs: $logdir"
fi

load_now() { uptime 2>/dev/null | sed -n 's/.*load averages*: *\([0-9.]*\).*/, load \1/p'; }
elapsed() { echo "$(($(date +%s) - $1)) s$(load_now)"; }

selected() { # selected <name>: should this run take the step? Once --from reaches its step, every later one too.
	[ "$listing" = 0 ] || return 1
	[ "$1" != "$from" ] || reached=1
	if [ -n "$only" ]; then
		case ",$only," in *",$1,"*) ;; *) return 1 ;; esac
	elif [ -n "$from" ] && [ "$reached" = 0 ]; then
		return 1
	fi
}

begin() { # begin <name>: true when the step runs now. Every step starts with it, or --list runs the step.
	if [ "$listing" = 1 ]; then
		echo "$1"
		return 1
	fi
	selected "$1" || return 1
	ran=$((ran + 1))
	printf '==> %s\n' "$1"
}

fail() { # fail <name>: stop the gate, or with --keep-going note it and let the next step run
	failed="$failed $1"
	echo "validate: $1 failed$(load_now)" >&2
	[ "$keep_going" = 1 ] || exit 1
}

run_step() { # run_step <name> <command...>: a step that isn't Godot
	name=$1
	shift
	begin "$name" || return 0
	t0=$(date +%s)
	log="$logdir/$name.log"
	if ! "$@" >"$log" 2>&1; then
		tail -60 "$log" >&2
		fail "$name"
		return 0
	fi
	tail -1 "$log" | cut -c1-150 | sed 's/^/    /'
	echo "    $name in $(elapsed "$t0")"
}

sound_same() { # the rides with and without the sound layer, frame for frame
	if ! cmp "$logdir/sound_on.trace" "$logdir/sound_off.trace"; then
		echo "validate: the sound layer moved the ride: $logdir/sound_on.trace against sound_off.trace"
		return 1
	fi
	echo "ride trace the same with and without sound: $(wc -l <"$logdir/sound_on.trace" | tr -d ' ') frames"
}

run_godot() { # run_godot <name> <timeout-s> <args...>
	name=$1 limit=$2
	shift 2
	begin "$name" || return 0
	t0=$(date +%s)
	log="$logdir/$name.log"
	# perl alarm: portable timeout on macOS without coreutils.
	if perl -e 'alarm shift; exec @ARGV' "$limit" "$godot" --headless --audio-driver Dummy --fixed-fps 60 --path game "$@" >"$log" 2>&1; then
		rc=0
	else
		rc=$?
	fi
	if grep -Eq 'SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script' "$log"; then
		echo "validate: $name logged a script error" >&2
		tail -60 "$log" >&2
		fail "$name"
		return 0
	fi
	if [ $rc -eq 142 ] || [ $rc -eq 14 ]; then
		echo "validate: $name hung past ${limit}s (a tool script that throws keeps Godot alive)" >&2
		tail -60 "$log" >&2
		fail "$name"
		return 0
	fi
	if [ $rc -ne 0 ]; then
		echo "validate: $name failed (exit $rc)" >&2
		tail -60 "$log" >&2
		fail "$name"
		return 0
	fi
	grep -E 'PASS|FAIL|finish|/[0-9]+ ' "$log" | tail -8 | sed 's/^/    /' || true
	echo "    $name in $(elapsed "$t0")"
}

run_resort() { # run_resort <key> <baseline> <rider>: test_runs.gd exits 1 on any failure, so count instead
	key=$1 want=$2 rider=$3
	name="runs_${key}_$rider"
	begin "$name" || return 0
	t0=$(date +%s)
	log="$logdir/$name.log"
	perl -e 'alarm shift; exec @ARGV' 900 "$godot" --headless --audio-driver Dummy --fixed-fps 60 --path game \
		--script res://tools/test_runs.gd -- --scene "res://resorts/$key/$key.tscn" --rider "$rider" >"$log" 2>&1 || true
	if grep -Eq 'SCRIPT ERROR:|Parse Error:|Compile Error:|Failed to load script' "$log"; then
		echo "validate: $name logged a script error" >&2
		tail -60 "$log" >&2
		fail "$name"
		return 0
	fi
	total=$(sed -n 's/^\([0-9]*\) runs,.*/\1/p' "$log" | tail -1)
	if [ -z "$total" ]; then
		echo "validate: $name did not finish (hung or crashed)" >&2
		tail -60 "$log" >&2
		fail "$name"
		return 0
	fi
	passed=$(grep -c ' PASS ' "$log" || true)
	grep ' FAIL ' "$log" | cut -c1-70 | sed 's/^/    /' || true
	echo "    $passed/$total ride (baseline $want) in $(elapsed "$t0")"
	if [ "$passed" -lt "$want" ]; then
		echo "validate: $name rode $passed/$total, under the baseline of $want" >&2
		fail "$name"
	fi
}

run_step tracker sh -c 'tools/tracker.sh check && tools/test_tracker.sh'
run_step tools tools/test_tools.sh
run_step returnkit .tools/env/bin/python -I pipeline/test_returnkit.py

run_step scenes sh -c 'python3 -I tools/test_check_scenes.py && python3 -I tools/check_scenes.py'

run_godot physics 300 --script res://tools/test_rider_physics.gd
run_godot rider_figure 120 --script res://tools/test_rider_figure.gd
run_godot ride_mode 300 --script res://tools/test_ride_mode.gd

if [ "$mode" = city ] || [ "$mode" = all ]; then
	# Every city course must pass (test_runs.gd exits 1 on any failure): the 12 hand-picked runs, the 3 event courses
	# and, since F2, the 6 fall lines. The 21 took 539 s a profile at a load of 30, two at once; the limit has room
	# for twice that load.
	run_godot city_runs_ski 1800 --script res://tools/test_runs.gd -- --rider ski
	run_godot city_runs_snowboard 1800 --script res://tools/test_runs.gd -- --rider snowboard
	run_godot start_check 300 --script res://tools/test_start_check.gd
	run_step ride_order sh tools/ride_order.sh "$logdir/ride_order"
	run_godot features 300 --script res://tools/test_features.gd
	run_godot wall_rides 300 --script res://tools/test_wall_rides.gd
	run_godot grinds 300 --script res://tools/test_grinds.gd
	run_godot web 300 --script res://tools/test_web.gd
	run_godot events 600 --script res://tools/test_events.gd
	run_godot spot_book 600 --script res://tools/test_spot_book.gd
	run_godot career 300 --script res://tools/test_career.gd
	run_godot career_quit 300 --script res://tools/test_career.gd -- --quit "$logdir/career_quit"
	run_godot career_after_quit 60 --script res://tools/test_career.gd -- --after-quit "$logdir/career_quit"
	run_godot biathlon 600 --script res://tools/test_biathlon.gd
	# 165 to 245 s alone, 621 s beside 24 busy processes on 12 cores, and past 600 s at load 77 and 83 (G5): the limit
	# catches a script that throws and hangs, so it has room for that load and reports a hang in 15 minutes.
	run_godot survival 900 --script res://tools/test_survival.gd
	run_step library_built sh -c '[ -f game/assets/central_library_interior.glb ] || { echo "validate: the Central Library interior is not built (make library)"; exit 1; }'
	run_godot secrets 600 --script res://tools/test_secrets.gd -- "$logdir/secrets_save.json"
	run_godot secrets_restart 300 --script res://tools/test_secrets.gd -- --after-restart "$logdir/secrets_save.json"
	run_godot rivals 1500 --script res://tools/test_rivals.gd
	run_godot capture_riders 300 --script res://tools/capture.gd -- --riders
	run_godot free_ride 600 --script res://tools/test_free_ride.gd
	run_godot puget_sound 300 --script res://tools/test_puget_sound.gd
	run_godot walker 600 --script res://tools/test_walker.gd
fi
if [ "$mode" = all ]; then
	run_godot bus 300 --script res://tools/test_bus.gd
	# The trunk, gap and small conifer the collision test probes, picked from each map's tiles each run.
	for area in city baker stevens crystal; do
		if selected "tree_collision_$area" && ! python3 tools/tree_probe.py "$logdir/tree_probe_$area.json" "$area" >"$logdir/tree_probe_$area.log" 2>&1; then
			echo "validate: tools/tree_probe.py $area failed" >&2
			cat "$logdir/tree_probe_$area.log" >&2
			fail "tree_collision_$area"   # the step --from and --only know
			continue
		fi
		run_godot "tree_collision_$area" 300 --script res://tools/test_tree_collision.gd -- "$logdir/tree_probe_$area.json"
	done
	run_godot settings 300 --script res://tools/test_settings.gd
	# The sound layer's checks, then the same ride with the layer gone: it reads the rider and writes
	# nothing to it, so frame for frame the two must be the same (test_runs.gd has no Ride node to hear).
	run_godot sound 300 --script res://tools/test_sound.gd -- --trace "$logdir/sound_on.trace"
	run_godot sound_off 300 --script res://tools/test_sound.gd -- --no-sound --trace "$logdir/sound_off.trace"
	run_step sound_same sound_same
	run_godot banked_slalom 300 --script res://tools/test_banked_slalom.gd
	run_godot resort_events 900 --script res://tools/test_resort_events.gd
	run_godot heli 600 --script res://tools/test_heli.gd
	for rider in ski snowboard; do
		run_resort baker "$baseline_baker" "$rider"
		run_resort stevens "$baseline_stevens" "$rider"
		run_resort crystal "$baseline_crystal" "$rider"
	done
fi

[ "$listing" = 0 ] || exit 0
if [ -n "$failed" ]; then
	echo "validate: FAILED:$failed, in $(elapsed "$started")" >&2
	exit 1
fi
if [ -n "$from$only" ]; then
	echo "validate: partial: $ran steps passed in $(elapsed "$started") (a PR's gate when they are the steps tools/gate_steps.py printed)"
else
	echo "validate: ok ($mode) in $(elapsed "$started")"
fi
