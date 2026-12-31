#!/bin/sh
# The full gate, its steps side by side: every step of tools/validate.sh, each in a validate.sh of its own, as many at
# once as the machine has memory and cores for. The steps, their limits and their verdicts are validate.sh's.
#
#   tools/gate.sh                  Run every step, past any failure, and name the steps that failed.
#   tools/gate.sh --skip net       Leave steps out (a machine without the 10.8 GB for three Seattles).
#   tools/gate.sh --only a,b       Run these steps alone.
#   tools/gate.sh --plan           Print the units in the order they start, with the memory each needs, and run nothing.
#   GATE_JOBS=4 tools/gate.sh      Units at once at most (default: a third of the cores, at least 2).
#   GATE_FREE_MB=8000              Count on this much free memory rather than reading it.
#
# Ends "gate: ok (<n> steps)", with the steps left out if any, and exits 0; or "gate: FAILED: <steps>" and exits 1.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
[ -r .tools/windows.env ] && . ./.tools/windows.env

# Steps that read what the step before them wrote, so they share one validate.sh and its log folder.
tied='career_quit,career_after_quit progression,progression_restart secrets,secrets_restart
snow_contact,snow_contact_off,snow_contact_same resort_winter,resort_winter_off,resort_winter_same sound,sound_off,sound_same'
# The longest first, so none of them is left riding by itself at the end. The rest follow in validate.sh's order.
first='scenes rivals ride_order survival city_runs_snowboard city_runs_ski free_ride events biathlon spot_book walker'
# These hold a cost to a budget of wall-clock time, or race in real time, so each runs with nothing beside it.
alone='net web survival_budget'

need_mb() { # need_mb <unit>: its peak memory, measured on the desktop on 2026-12-24. A step not named here loads Seattle.
	case $1 in
	net) echo 10800 ;;
	runs_* | resort_events | banked_slalom | tree_collision_baker | tree_collision_stevens | tree_collision_crystal) echo 700 ;;
	physics | contracts | rider_figure | ride_mode | visual_cells) echo 700 ;;
	tracker | tools | returnkit | scenes | *_built) echo 200 ;;
	*) echo 3800 ;;
	esac
}
SPARE_MB=1500  # left free for whoever else uses the machine
LOAD_S=40      # a unit this young may still be loading its map, so its need counts beside what the machine reads as used

skip= only= plan=0
while [ $# -gt 0 ]; do
	case $1 in
	--skip) [ $# -gt 1 ] || { sed -n 2,13p "$0" >&2; exit 2; }; skip=$2; shift ;;
	--only) [ $# -gt 1 ] || { sed -n 2,13p "$0" >&2; exit 2; }; only=$2; shift ;;
	--plan) plan=1 ;;
	*) echo "gate: unknown argument: $1" >&2; sed -n 2,13p "$0" >&2; exit 2 ;;
	esac
	shift
done

steps=$(sh tools/validate.sh --list)
for s in $(echo "$skip,$only" | tr ',' ' '); do
	printf '%s\n' "$steps" | grep -qx "$s" || { echo "gate: no step \"$s\"; tools/validate.sh --list names them" >&2; exit 2; }
done
units=$(printf '%s\n' "$steps" | awk -v tied="$tied" -v first="$first" -v alone="$alone" -v skip="$skip" -v only="$only" '
	function put(s, i, n, m, out) {   # the unit a step belongs to, once, without the steps left out
		if (s in done || !(s in have)) return
		n = split((s in unit) ? unit[s] : s, m, ",")
		for (i = 1; i <= n; i++) { done[m[i]] = 1; if (m[i] in have) out = out (out == "" ? "" : ",") m[i] }
		print out
	}
	function in_list(list) { return index("," list ",", "," $0 ",") > 0 }
	{ if (!in_list(skip) && (only == "" || in_list(only))) { have[$0] = 1; order[++count] = $0 } }
	END {
		n = split(tied, t, /[ \n]+/)
		for (i = 1; i <= n; i++) { k = split(t[i], m, ","); for (j = 1; j <= k; j++) unit[m[j]] = t[i] }
		n = split(alone, a, " "); for (i = 1; i <= n; i++) last[a[i]] = 1
		k = split(first, f, " "); for (i = 1; i <= k; i++) put(f[i])
		for (i = 1; i <= count; i++) if (!(order[i] in last)) put(order[i])
		for (i = 1; i <= n; i++) put(a[i])
	}')
is_alone() { case " $alone " in *" $1 "*) return 0 ;; esac; return 1; }
if [ "$plan" = 1 ]; then
	for u in $units; do echo "$u $(need_mb "$u") MB$(is_alone "$u" && echo ', alone' || true)"; done
	exit 0
fi

free_mb() { # the memory a new process can have without pushing the others to disk
	[ -z "${GATE_FREE_MB:-}" ] || { echo "$GATE_FREE_MB"; return; }
	case $(uname -s) in
	Darwin) vm_stat | awk '/page size of/ { size = $8 } /^Pages (free|inactive|speculative|purgeable)/ { n += $NF } END { printf "%d\n", n * size / 1048576 }' ;;
	Linux) awk '/^MemAvailable/ { printf "%d\n", $2 / 1024 }' /proc/meminfo ;;
	*) # Windows grows its page file as processes ask for memory. The gate may have it grow by 4 GB over what it was at
		# first ($limit_at_first), while the system drive keeps 8 GB free.
		LIMIT=${limit_at_first:-0} powershell.exe -NoProfile -Command '$o = Get-CimInstance Win32_OperatingSystem
			$limit = $o.TotalVirtualMemorySize / 1KB; $grown = 0
			if ([int]$env:LIMIT) { $grown = $limit - [int]$env:LIMIT }
			$more = [math]::Min(4096 - $grown, (Get-PSDrive $env:SystemDrive[0]).Free / 1MB - 8192)
			"{0:f0} {1:f0}" -f [math]::Min($o.FreePhysicalMemory / 1KB, $o.FreeVirtualMemory / 1KB + $more), $limit' | tr -d '\r' ;;
	esac
}

cores=$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 6)
jobs=${GATE_JOBS:-$((cores / 3 > 2 ? cores / 3 : 2))}
export ORDER_JOBS=1   # ride_order's six Seattles one after another: need_mb counts one
out=$(mktemp -d "${TMPDIR:-/tmp}/skiattle-gate.XXXXXX")
limit_at_first=
read -r reads limit_at_first <<END
$(free_mb)
END
started=$(date +%s)
# Only a whole run can stand in for a nightly gate. Keep the start time for detecting
# assets rebuilt while this worktree was testing its copy of the data.
tested=
if [ -z "$only$skip" ] && git diff --quiet HEAD 2>/dev/null; then
	tested=$(git rev-parse HEAD)
	touch "$out/started"
fi
total=$(printf '%s\n' "$units" | tr ',' '\n' | wc -l | tr -d ' ')
echo "gate: $total steps, $jobs units at once at most, ${reads:-0} MB free, logs: $out"
trap 'trap - TERM; echo "gate: stopped" >&2; kill 0; exit 130' INT TERM

running= failed=
collect() { # reports the units that ended, and counts what the rest hold: all they need, and what is still loading
	now=$(date +%s) still= held=0 loading=0 count=0
	for r in $running; do
		u=${r%:*} at=${r##*:}
		if [ -e "$out/$u.rc" ]; then
			echo "--- $u, $((now - at)) s, $((now - started)) s in"
			grep -Ev '^Godot: |^validate: (partial|FAILED)' "$out/$u.log" || true
			[ "$(cat "$out/$u.rc")" = 0 ] || {
				bad=$(sed -n 's/^validate: FAILED: *\(.*\), in .*/\1/p' "$out/$u.log")
				failed="$failed ${bad:-$u}"
			}
		else
			still="$still $r" count=$((count + 1)) held=$((held + $(need_mb "$u")))
			[ $((now - at)) -ge "$LOAD_S" ] || loading=$((loading + $(need_mb "$u")))
		fi
	done
	running=$still
}
start() { # start <unit>
	(
		rc=0
		sh tools/validate.sh --keep-going --only "$1" >"$out/$1.log" 2>&1 || rc=$?
		echo "$rc" >"$out/$1.tmp"
		mv "$out/$1.tmp" "$out/$1.rc"
	) &
	running="$running $1:$(date +%s)"
}
# A unit fits when its need is free by two counts, each less SPARE_MB: what the machine reads now, less the maps still
# loading, and what the running units leave of $others_leave at their peaks. ride_order gives a map back before it loads
# the next, and that memory isn't free for another. $others_leave is the memory the gate has to itself, as the machine
# reads plus what its units need: the least of the last minute, since a unit that is loading or between maps makes it too high.
measure() {
	read -r reads _ <<END
$(free_mb)
END
	[ -z "${GATE_FREE_MB:-}" ] || { others_leave=$reads loading=0 reads=$((reads - held)); return; }
	echo "$now $((${reads:-0} + held))" >>"$out/free"
	others_leave=$(awk -v since="$((now - 60))" '$1 >= since && (least == "" || $2 < least) { least = $2 } END { print least }' "$out/free")
}
next() { # the first unit in line that fits, into $pick: empty for none
	pick=
	[ "$count" -gt 0 ] || { pick=${units%%[!a-z0-9_,]*}; return 0; }   # nothing else holds memory, so waiting frees none
	measure
	[ "$count" -lt "$jobs" ] || return 0
	room=$((others_leave - held))
	[ $((reads - loading)) -ge "$room" ] || room=$((reads - loading))
	for u in $units; do
		! is_alone "$u" || return 0
		[ $(($(need_mb "$u") + SPARE_MB)) -gt "$room" ] || { pick=$u; return 0; }
	done
}

while :; do
	collect
	if [ -n "$units" ]; then
		next
		if [ -n "$pick" ] && { ! is_alone "$pick" || [ "$count" = 0 ]; }; then
			units=$(printf '%s\n' $units | grep -vx "$pick" || true)
			start "$pick"
			! is_alone "$pick" || while [ ! -e "$out/$pick.rc" ]; do sleep 1; done
			continue
		fi
	elif [ "$count" = 0 ]; then
		break
	fi
	sleep "${GATE_POLL_S:-2}"
done

record_gate() {
	last=$(git rev-parse --git-common-dir)/last-full-gate || return 1
	tmp=$(mktemp "$last.XXXXXX") || return 1
	printf '%s %s %s\n' "$tested" "$started" "${failed:+FAILED:}${failed:-ok}" >"$tmp" &&
		touch -r "$out/started" "$tmp" && mv -f "$tmp" "$last"
}
if [ -n "$tested" ] && [ "$tested" = "$(git rev-parse HEAD)" ] && git diff --quiet HEAD; then
	record_gate || echo "gate: could not save the result for tools/tick.sh" >&2
fi
took=$(($(date +%s) - started))
[ -z "$skip" ] || left=", without $skip"
if [ -n "$failed" ]; then
	echo "gate: FAILED:$failed${left:-}, in $took s" >&2
	exit 1
fi
echo "gate: ok ($total steps${left:-}), in $took s"
