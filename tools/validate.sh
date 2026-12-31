#!/bin/sh
# Run the headless validation gate with per-step timeouts and Godot script-error checks.
#
#   tools/validate.sh              Run every step (use --list to inspect step names).
#   tools/validate.sh quick        Fast subset for local iteration (about 1 minute).
#   tools/validate.sh city         Quick steps plus all Seattle checks.
#   GODOT=/path/to/godot tools/validate.sh
#   tools/gate.sh                  Every step side by side, as memory allows: the nightly gate.
#   RIDE_JOBS=4 tools/validate.sh  Max concurrent ride steps (default 8, 1 for serial).
#
#   --list                         Print the selected mode's steps without running them.
#   --keep-going                   Continue after failures and report all failing steps.
#   --from <step>                  Start execution at <step>.
#   --only <step>[,<step>]         Run only the listed steps.
#
# Full modes end with "validate: ok (<mode>)". Filtered runs (--from or --only) end with
# "validate: partial". Requires generated scene data on disk (run tools/link_main_data.sh
# first in a git worktree). Exits 1 on failure and prints the failing step's log tail.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
self=$root/tools/${0##*/}   # $0 can be relative to the directory it was run from
cd "$root"
[ -r .tools/windows.env ] && . ./.tools/windows.env   # Windows: temp files, caches and python3 (README)
mode=all listing=0 keep_going=0 from= only= reached=0 failed= ran=0
usage() { sed -n 2,18p "$self" >&2; exit 2; }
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

same_ride() { # same_ride <trace> <what>: the rides with and without it, <trace>_on.trace and <trace>_off.trace, frame for frame
	if ! cmp "$logdir/$1_on.trace" "$logdir/$1_off.trace"; then
		echo "validate: $2 moved the ride: $logdir/$1_on.trace against $1_off.trace"
		return 1
	fi
	echo "ride trace the same with and without $2: $(wc -l <"$logdir/$1_on.trace" | tr -d ' ') frames"
}

run_godot() { # run_godot <name> <timeout-s> <args...>
	name=$1 limit=$2
	shift 2
	begin "$name" || return 0
	t0=$(date +%s)
	if RIDE_THREADS=0 GODOT=$godot tools/headless.sh "$limit" "$@" >"$logdir/$name.log" 2>&1; then
		rc=0
	else
		rc=$?
	fi
	judge_godot "$name" "$limit" "$rc" $(($(date +%s) - t0))
}

judge_godot() { # judge_godot <name> <timeout-s> <exit code> <seconds>: a Godot step's verdict, from its log
	name=$1 limit=$2 rc=$3 secs=$4
	log="$logdir/$name.log"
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
	sed -n 's/^headless.sh: /    &/p' "$log"   # its time holds any wait for a slot
	echo "    $name in $secs s$(load_now)"
}

# Ride steps run test_runs.gd for each map and plank. Each runs in its own Godot process
# writing its own ride_test_out*.json, so the first ride step reached launches all selected
# ride steps concurrently (up to RIDE_JOBS at once, default 8, or 1 for serial) and waits
# before continuing so timing-sensitive steps like survival do not compete with them.
# A ride starts as soon as another ends, the longest first, so no slot sits empty behind a slow one.
rides() { # this mode's ride steps, in the gate's order
	[ "$mode" != quick ] || return 0
	echo city_runs_ski city_runs_snowboard
	[ "$mode" = all ] || return 0
	for rider in ski snowboard; do
		for key in baker stevens crystal; do echo "runs_${key}_$rider"; done
	done
}

rides_longest_first() { # rides, by how long each takes: the city's about 280 s, Crystal's 150, Stevens' 100, Baker's 60
	for map in city crystal stevens baker; do rides | tr ' ' '\n' | grep "$map" || true; done
}

ride_limit() { case $1 in city_runs_*) echo 1800 ;; *) echo 900 ;; esac; }

ride_cmd() { # ride_cmd <name>: rides one ride step into its log
	case $1 in
	city_runs_*) set -- "$1" --rider "${1#city_runs_}" ;;
	*) k=${1#runs_}; set -- "$1" --scene "res://resorts/${k%_*}/${k%_*}.tscn" --rider "${k##*_}" ;;
	esac
	n=$1
	shift
	GODOT=$godot tools/headless.sh "$(ride_limit "$n")" \
		--script res://tools/test_runs.gd -- "$@" >"$logdir/$n.log" 2>&1
}

will_run() { # will_run <name>: whether this run takes the step, as selected() decides, without its side effect
	if [ -n "$only" ]; then
		case ",$only," in *",$1,"*) return 0 ;; *) return 1 ;; esac
	fi
	[ -n "$from" ] || return 0
	printf '%s\n' "$steps" | awk -v f="$from" -v n="$1" '$0 == f { on = 1 } on && $0 == n { hit = 1 } END { exit !hit }'
}

rides_started=0
ride_together() { # starts every ride step this run takes, RIDE_JOBS at once, and waits for them all
	[ "$rides_started" = 0 ] || return 0
	rides_started=1
	jobs=${RIDE_JOBS:-8} running=0 names= t_all=$(date +%s)
	case $jobs in *[!0-9]*|0*) echo "RIDE_JOBS must be a positive integer without leading zeros" >&2; exit 2 ;; esac
	mkfifo "$logdir/ride_ends"
	exec 3<>"$logdir/ride_ends"   # each ride writes a line as it ends; both ends open here, so no side waits for the other
	for r in $(rides_longest_first); do
		will_run "$r" || continue
		names="$names $r"
		if [ "$running" -ge "$jobs" ]; then
			read -r _ <&3
			running=$((running - 1))
		fi
		(
			s=$(date +%s) rc=0
			ride_cmd "$r" || rc=$?
			echo "$rc $(($(date +%s) - s))" >"$logdir/$r.rc"
			echo "$r" >&3
		) &
		running=$((running + 1))
	done
	wait
	exec 3>&-
	echo "    side by side, $jobs at once:$names in $(elapsed "$t_all")"
}

run_ride() { # run_ride <name>: a ride step, from the ride it took beside the others
	name=$1
	begin "$name" || return 0
	ride_together
	read -r rc secs <"$logdir/$name.rc"
	case $name in
	city_runs_*) judge_godot "$name" "$(ride_limit "$name")" "$rc" "$secs" ;;
	*) k=${name#runs_}; eval "want=\$baseline_${k%_*}"; judge_resort "$name" "$want" "$secs" ;;
	esac
}

judge_resort() { # judge_resort <name> <baseline> <seconds>: test_runs.gd exits 1 on any failure, so count instead
	name=$1 want=$2 secs=$3
	log="$logdir/$name.log"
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
	sed -n 's/^headless.sh: /    &/p' "$log"   # its time holds any wait for a slot
	echo "    $passed/$total ride (baseline $want) in $secs s$(load_now)"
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
# The models of the rider (the autopilot's lips, braking and turns, its hop, the rivals' table, the pipeline's climb
# costs) against the rider on made-up ground (task I9): 10 s alone, 15 s at a load of 15.
run_godot contracts 120 --script res://tools/test_contracts.gd
run_godot rider_figure 120 --script res://tools/test_rider_figure.gd
run_godot ride_mode 300 --script res://tools/test_ride_mode.gd
# The near-detail cells round the camera on a made-up provider, with no map loaded (task V12): about 1 s.
run_godot visual_cells 120 --script res://tools/test_visual_cells.gd

if [ "$mode" = city ] || [ "$mode" = all ]; then
	# Every city course must pass (test_runs.gd exits 1 on any failure): 12 hand-picked runs,
	# 3 event courses, and 6 fall lines. The 1800 s timeout leaves headroom under heavy load.
	run_ride city_runs_ski
	run_ride city_runs_snowboard
	run_godot start_check 300 --script res://tools/test_start_check.gd
	run_step ride_order sh tools/ride_order.sh "$logdir/ride_order"
	run_godot features 300 --script res://tools/test_features.gd
	run_godot wall_rides 300 --script res://tools/test_wall_rides.gd
	run_godot grinds 300 --script res://tools/test_grinds.gd
	run_godot web 300 --script res://tools/test_web.gd
	run_godot events 600 --script res://tools/test_events.gd
	# Multiplayer (task M1): a host and two clients as three Godot processes on 127.0.0.1, each with Seattle loaded (3.3 GB
	# each), racing two heats of the Admiral Way cross in real time: about 5 min, most of it the two heats' 2 min each.
	run_godot net 900 --script res://tools/test_net.gd
	run_godot spot_book 600 --script res://tools/test_spot_book.gd
	run_godot career 300 --script res://tools/test_career.gd
	run_godot career_quit 300 --script res://tools/test_career.gd -- --quit "$logdir/career_quit"
	run_godot career_after_quit 60 --script res://tools/test_career.gd -- --after-quit "$logdir/career_quit"
	# The goals (task Q2) on a new career, then a new process on the files it left: about 10 s each, most of it the load.
	run_godot progression 300 --script res://tools/test_progression.gd -- "$logdir/progression"
	run_godot progression_restart 120 --script res://tools/test_progression.gd -- --after-restart "$logdir/progression"
	run_godot biathlon 600 --script res://tools/test_biathlon.gd
	# 165 to 245 s alone, 621 s beside 24 busy processes on 12 cores, and past 600 s at load 77 and 83 (G5): the limit
	# catches a script that throws and hangs, so it has room for that load and reports a hang in 15 minutes.
	run_godot survival 900 --script res://tools/test_survival.gd
	# The cost of a survival's tick against its budget, on the clock: a step of its own, so tools/gate.sh can run it alone.
	run_godot survival_budget 300 --script res://tools/test_survival.gd -- budget
	run_step library_built sh -c '[ -f game/assets/central_library_interior.glb ] || { echo "validate: the Central Library interior is not built (make library)"; exit 1; }'
	run_step suzzallo_built sh -c '[ -f game/assets/suzzallo_interior.glb ] || { echo "validate: Suzzallo'"'"'s Reading Room is not built (make suzzallo)"; exit 1; }'
	run_step underground_built sh -c '[ -f game/assets/underground_interior.glb ] || { echo "validate: the Seattle Underground is not built (make underground)"; exit 1; }'
	run_step needle_built sh -c '[ -f game/assets/needle_interior.glb ] || { echo "validate: the Space Needle'"'"'s deck is not built (make needle)"; exit 1; }'
	run_godot secrets 600 --script res://tools/test_secrets.gd -- "$logdir/secrets_save.json"
	run_godot secrets_restart 300 --script res://tools/test_secrets.gd -- --after-restart "$logdir/secrets_save.json"
	run_godot rivals 1500 --script res://tools/test_rivals.gd
	run_godot capture_riders 300 --script res://tools/capture.gd -- --riders
	run_godot free_ride 600 --script res://tools/test_free_ride.gd
	# The free-ride map's names on Seattle and each ski area and clear of the you-are-here mark at four roots (tasks U4, U7): about 20 s, most of it Seattle's load.
	run_godot map_labels 300 --script res://tools/test_map_labels.gd
	run_godot puget_sound 300 --script res://tools/test_puget_sound.gd
	run_godot walker 600 --script res://tools/test_walker.gd
	# Every building's class and ID, and the window layout the shader, the walker and the street kits share (task V5).
	run_godot facades 300 --script res://tools/test_facades.gd
	# The streamed winter crowns on Seattle's own tree tiles (task V13): who draws each tree, the hand-over on a ride through
	# Interlaken, the presets and leaving with tasks running: about 25 s, most of it Seattle's load.
	run_godot winter_trees 300 --script res://tools/test_winter_trees.gd
	# The street kits on V14's sites (task V7): what each site gets, four places in Seattle against the drawn windows, the cap on
	# the lamps, the lights both ways, and leaving in the middle of builds: about 17 s, 5 s of it Seattle's load.
	run_godot street_detail 300 --script res://tools/test_street_detail.gd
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
	# The notes the owner sends an agent from inside the game (task G18): about 14 s, most of it Seattle's load.
	run_godot dev_chat 180 --script res://tools/test_dev_chat.gd
	# Seattle's snow surface (task V10): the mask on the exporters' colours, the splice, its teardown and its fallbacks,
	# and the preset switch: about 20 s, most of it loading Seattle and Baker. The timeout leaves room for a loaded machine.
	run_godot snow 300 --script res://tools/test_snow.gd
	# The player's tracks and powder (task V11): the six profiles, the ring and the settings on a rider set by hand, the
	# cut on Seattle's slopes, bridges, piers, roofs and a kicker, then the same two rides through the Ride node with the
	# tracks gone: about 20 s each. The ride runs can't see the tracks: test_runs.gd takes the Ride node out.
	run_godot snow_contact 300 --script res://tools/test_snow_contact.gd -- --trace "$logdir/snow_contact_on.trace"
	run_godot snow_contact_off 300 --script res://tools/test_snow_contact.gd -- --off --trace "$logdir/snow_contact_off.trace"
	run_step snow_contact_same same_ride snow_contact "the tracks"
	# Seattle's light (task V6): every light on every preset, the snowfall under four cameras, the V3 study over each light,
	# and the environment the maps share left alone by Seattle and Baker: about 20 s, half of it loading them.
	run_godot city_light 300 --script res://tools/test_city_light.gd
	# Every layer of the look at once (task V8): the trees and the street kits streaming together on both V3 routes, the
	# order things fade in, every preset in every light, and Seattle, Baker and Seattle again with nothing left over: about 47 s.
	run_godot one_look 300 --script res://tools/test_one_look.gd
	# The winter pass on the ski areas (task V16): the ground, the trees, the tracks and the presets of each, on a round of
	# Seattle, Baker, Stevens, Crystal and Seattle with nothing left over: about 40 s. Then its six rides again on Low, which
	# has none of the pass. The ride runs can't compare the two: test_runs.gd takes out only the Ride node, and the tracks with
	# it, while resort.gd still attaches the snow's surface and the crowns on the preset the run has.
	run_godot resort_winter 300 --script res://tools/test_resort_winter.gd -- --trace "$logdir/resort_winter_on.trace"
	run_godot resort_winter_off 300 --script res://tools/test_resort_winter.gd -- --off --trace "$logdir/resort_winter_off.trace"
	run_step resort_winter_same same_ride resort_winter "the winter pass"
	# The sound layer's checks, then the same ride with the layer gone: it reads the rider and writes
	# nothing to it, so frame for frame the two must be the same (test_runs.gd has no Ride node to hear).
	run_godot sound 300 --script res://tools/test_sound.gd -- --trace "$logdir/sound_on.trace"
	run_godot sound_off 300 --script res://tools/test_sound.gd -- --no-sound --trace "$logdir/sound_off.trace"
	run_step sound_same same_ride sound "the sound layer"
	run_godot banked_slalom 300 --script res://tools/test_banked_slalom.gd
	run_godot resort_events 900 --script res://tools/test_resort_events.gd
	run_godot heli 600 --script res://tools/test_heli.gd
	for rider in ski snowboard; do
		for key in baker stevens crystal; do run_ride "runs_${key}_$rider"; done
	done
fi

[ "$listing" = 0 ] || exit 0
if [ -n "$failed" ]; then
	echo "validate: FAILED:$failed, in $(elapsed "$started")" >&2
	exit 1
fi
if [ -n "$from$only" ]; then
	echo "validate: partial: $ran steps passed in $(elapsed "$started")"
else
	echo "validate: ok ($mode) in $(elapsed "$started")"
fi
