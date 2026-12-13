#!/bin/sh
# Run the Seattle or ski-area data pipeline steps in order, optionally from a named step.
# Invoked by `make city` and `make resorts`.
#
#   tools/pipeline.sh city [--from <step>] [--dry-run]
#   tools/pipeline.sh resorts [--from <step>] [--dry-run] [area ...]
#
# <step> matches the start of a step name (for example 51, r48, import, or scene).
# Exits 2 and prints all valid steps if <step> matches nothing. Prints elapsed time and
# remaining free disk space after each step.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
self=$root/tools/${0##*/}   # $0 can be relative to the directory it was run from
cd "$root"

city_steps() {
	cat <<-'EOF'
		-I 05_sources.py
		10_lidar_tiles.py 8
		20_merge_dem.py
		30_buildings.py
		25_water_levels.py
		35_trees.py
		36_tree_kinds.py
		40_courses.py
		45_space_needle.py
		47_backdrop.py 3 2
		50_export_engine.py 3 2
		51_runs.py
		50_export_engine.py 3 2
		51_runs.py
		55_snow_textures.py
		56_street_spots.py
		features.py
		free_ride_streets.py
		walk_stairs.py
		secret_underground.py
		secret_needle.py
		import
		scene
		57_street_sites.py
	EOF
}

resorts_steps() {
	cat <<-'EOF'
		-I r20_lidar.py
		r30_trees.py
		-I r48_lodges.py
		r40_runs.py
		r41_banked_slalom.py
		r45_backdrop.py
		r50_export.py
		import
		scene
	EOF
}

what=${1:-}
case $what in
city | resorts) shift ;;
*) sed -n 2,10p "$self" >&2; exit 2 ;;
esac
from= dry=0
while [ $# -gt 0 ]; do
	case $1 in
	--from) from=${2:?--from needs a step}; shift ;;
	--dry-run) dry=1 ;;
	-*) sed -n 2,10p "$self" >&2; exit 2 ;;
	*) break ;;
	esac
	shift
done
# Remaining arguments are resort area keys (the city pipeline takes none).
[ "$what" = resorts ] || [ $# -eq 0 ] || { echo "pipeline: the city takes no areas: $*" >&2; exit 2; }

name_of() { [ "$1" = -I ] && echo "$2" || echo "$1"; }

run_step() { # run_step <words of the step...>; the areas are in $areas
	case $1 in
	import) set -- tools/godot.sh -t 300 -n 3 --import ;;
	scene)
		if [ "$what" = city ]; then
			set -- tools/godot.sh -t 900 -n 3 --script res://tools/build_scene.gd
		else
			# shellcheck disable=SC2086
			set -- tools/godot.sh -t 300 -n 3 --script res://tools/build_resort_scene.gd -- $areas
		fi
		;;
	*)
		# shellcheck disable=SC2086
		set -- ../.tools/env/bin/python "$@" $areas
		if [ "$dry" = 1 ]; then
			echo "cd pipeline && $*"
			return
		fi
		(cd pipeline && "$@") </dev/null
		return
		;;
	esac
	if [ "$dry" = 1 ]; then
		echo "$*"
	else
		"$@" </dev/null
	fi
}

areas="$*"
newline='
'
started=$(date +%s)
reached=$([ -z "$from" ] && echo 1 || echo 0)
ran=0
IFS=$newline
for line in $("${what}_steps"); do
	IFS=' '
	# shellcheck disable=SC2086
	name=$(name_of $line)
	case $name in "$from"*) reached=1 ;; esac
	if [ "$reached" = 1 ]; then
		ran=$((ran + 1))
		t0=$(date +%s)
		[ "$dry" = 1 ] || echo "==> $name"
		# shellcheck disable=SC2086
		run_step $line
		[ "$dry" = 1 ] || echo "    $name in $(($(date +%s) - t0)) s, $(df -h . | tail -1 | awk '{print $4}') free"
	fi
	IFS=$newline
done
unset IFS
if [ "$ran" -eq 0 ]; then
	echo "pipeline: no step of $what starts with \"$from\". The steps:" >&2
	"${what}_steps" | sed 's/^-I //; s/ .*//; s/^/  /' >&2
	exit 2
fi
[ "$dry" = 1 ] || echo "pipeline: $what, $ran steps in $(($(date +%s) - started)) s"
