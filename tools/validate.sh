#!/bin/sh
# The merge gate: every headless check in one command, with a timeout on each Godot run
# and a scan of its log for script errors (a tool script that throws keeps the process
# alive, so a hang is the usual symptom of a bug).
#
#   tools/validate.sh            everything: tracker, physics, city runs, ride mode, bus, ski areas
#   tools/validate.sh quick      tracker, physics, ride mode (about a minute)
#   tools/validate.sh city       + the ten city runs (about 80 s more)
#   GODOT=/path/to/godot tools/validate.sh
#
# Needs the generated data (game/seattle.tscn, game/resorts/...). In a worktree run
# tools/link_main_data.sh first. Exit 1 on the first failure; the failing log is printed.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
mode=${1:-all}

godot=${GODOT:-}
for c in godot /Applications/Godot_mono.app/Contents/MacOS/Godot /Applications/Godot.app/Contents/MacOS/Godot; do
	[ -n "$godot" ] && break
	if command -v "$c" >/dev/null 2>&1; then godot=$(command -v "$c"); elif [ -x "$c" ]; then godot=$c; fi
done
[ -n "$godot" ] || { echo "validate: no Godot found; set GODOT=" >&2; exit 2; }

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

echo "==> tracker"
tools/tracker.sh check

run_godot physics 300 --script res://tools/test_rider_physics.gd
run_godot ride_mode 300 --script res://tools/test_ride_mode.gd

if [ "$mode" = city ] || [ "$mode" = all ]; then
	run_godot city_runs 900 --script res://tools/test_runs.gd
fi
if [ "$mode" = all ]; then
	run_godot bus 300 --script res://tools/test_bus.gd
	run_godot tree_collision 300 --script res://tools/test_tree_collision.gd
	for k in baker stevens crystal; do
		run_godot "runs_$k" 900 --script res://tools/test_runs.gd -- --scene "res://resorts/$k/$k.tscn"
	done
fi

echo "validate: ok ($mode) in $(elapsed "$started")"
