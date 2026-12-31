#!/bin/sh
# Guard commands for the overnight dispatcher (see docs/OVERNIGHT.md).
#
#   tools/tick.sh start  Record the current timestamp in .tick-start at the repo root.
#   tools/tick.sh pull   Fetch origin/main and fast-forward main without reading FETCH_HEAD.
#   tools/tick.sh fresh  Exit 0 if the current tick is under 10 minutes old, else exit 1.
#   tools/tick.sh built  Exit 0 if all scenes match their inputs and required interior GLB
#                        assets exist. Otherwise print a one-line rebuild command and exit 1.
#   tools/tick.sh gate   Exit 0 if tonight's full gate has something new to test, else exit 1. Either
#                        way print one line saying why.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
f="$root/.tick-start"
max=${TICK_MAX_AGE:-600}

case "${1:-}" in
start) date +%s >"$f" ;;
pull)
	# Only main is fast-forwarded: a checkout left on another branch ends the tick.
	branch=$(git -C "$root" symbolic-ref --short -q HEAD || true)
	if [ "$branch" != main ]; then
		printf 'tick: the checkout is on %s, not main\n' "${branch:-a detached HEAD}" >&2
		exit 1
	fi
	# Two fetches racing for origin/main: the loser fails with "is at <sha> but expected
	# <sha>", so the ref just moved and the merge goes on, or it finds the winner's lock, so
	# it tries again. A lock that outlasts three tries is a crashed fetch's, and working from
	# an old origin/main all night is worse than a tick that says so. Any other fetch failure
	# ends the tick. So does the merge, on a diverged main or on local changes the
	# fast-forward would overwrite, while unrelated untracked or modified files are allowed.
	tries=1
	while ! err=$(git -C "$root" fetch -q origin main 2>&1); do
		case "$err" in
		*"cannot lock ref"*"but expected"*)
			printf 'tick: another fetch moved origin/main, merging it: %s\n' "$err" >&2
			break
			;;
		*"cannot lock ref"*".lock': File exists"*)
			if [ "$tries" -ge 3 ]; then
				printf 'tick: origin/main stays locked, so a fetch may have crashed: %s\n' "$err" >&2
				exit 1
			fi
			tries=$((tries + 1))
			sleep "${TICK_LOCK_WAIT:-5}"
			;;
		*)
			printf '%s\n' "$err" >&2
			exit 1
			;;
		esac
	done
	git -C "$root" merge --ff-only origin/main
	;;
fresh)
	[ -f "$f" ] || { echo "tick: no start recorded; run tools/tick.sh start first" >&2; exit 1; }
	age=$(($(date +%s) - $(cat "$f")))
	if [ "$age" -gt "$max" ]; then
		echo "tick: stale, started ${age} s ago (limit ${max} s); stop without acting" >&2
		exit 1
	fi
	;;
built)
	# In this state every gate here fails at scenes or at the secrets steps (tools/validate.sh), and a
	# worker launched now clones what is stale and fails its first gate. The tick only reports it:
	# #73's rebuild took 1,404 s and about 2 GB, and a tick stops at ten minutes. The one line is the
	# night log's, so a check that stops some other way fails here too, rather than reading as built.
	stale= fix=
	if ! out=$(python3 -I "$root/tools/check_scenes.py" 2>&1); then
		fix=$(printf '%s\n' "$out" | sed -n 's/^scenes: fix it with this one command, from this checkout: //p')
		if [ -z "$fix" ]; then
			printf 'tick: tools/check_scenes.py stopped with no command to run: %s\n' "$(printf '%s\n' "$out" | tail -1)" >&2
			exit 1
		fi
		stale=$(printf '%s\n' "$out" | sed -e '/^scenes: fix it with/d' -e 's/^scenes: //' -e 's/: rebuild with make .*//' |
			awk 'NR > 1 { printf "; " } { printf "%s", $0 }')
	fi
	library=game/assets/central_library_interior.glb
	if [ ! -f "$root/$library" ]; then
		stale="${stale:+$stale; }$library is missing, so the gate's secrets steps fail"
		case "$fix" in
		"make rebuild" | tools/link_main_data.sh) ;; # no data here, and either one brings the inside
		*) fix="make library${fix:+ && $fix}" ;;      # first: it rewrites game/manifest.json, which a scene hashes
		esac
	fi
	# Suzzallo's Reading Room (E2), the Underground (E4) and the Space Needle's deck (E5) leave the manifest as it
	# is, so they go last. Suzzallo's missing failed the nightly gate's suzzallo_built and secrets steps on
	# 2026-11-12 and 13 (G11, G12). make city builds the Underground and the Needle but not Suzzallo, so make
	# rebuild still needs this.
	for pair in "suzzallo_interior.glb suzzallo" "underground_interior.glb underground" "needle_interior.glb needle"; do
		set -- $pair
		if [ ! -f "$root/game/assets/$1" ]; then
			stale="${stale:+$stale; }game/assets/$1 is missing, so the gate's ${2}_built step fails"
			case "$fix" in
			tools/link_main_data.sh) ;; # no data here; linking brings what the main checkout has
			*) fix="${fix:+$fix && }make $2" ;;
			esac
		fi
	done
	if [ -n "$fix" ]; then
		printf 'tick: needs a rebuild, so launch nothing: %s. Fix it in this checkout with: %s\n' "$stale" "$fix" >&2
		exit 1
	fi
	printf '%s\n' "$out"
	;;
gate)
	# tools/gate.sh shares the commit, start time and result across worktrees.
	due() { echo "tick: the gate is due: $1"; exit 0; }
	last=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir)/last-full-gate || due "cannot locate the gate record"
	[ -f "$last" ] || due "no whole gate is on record"
	read -r commit at result <"$last" || due "unreadable gate record"
	case $at in ''|*[!0-9]*|0*) due "invalid gate date" ;; esac
	case $result in ok|'FAILED: '?*) ;; *) due "invalid gate result" ;; esac
	git -C "$root" cat-file -e "$commit^{commit}" 2>/dev/null || due "its last commit, $commit, is gone"
	now=$(date +%s)
	[ "$at" -le "$now" ] || due "invalid gate date"
	days=$(((now - at) / 86400))
	[ "$days" -lt 7 ] || due "the last one ran $days days ago"
	# What no step reads: notes, tasks and the board's page. A file that isn't on this list counts.
	moved=$(git -C "$root" diff --name-only "$commit" -- . ':!docs' ':!tasks' ':!*.md' ':!.github' ':!.claude' ':!tools/board.*') || due "cannot compare the files"
	moved=$(printf '%s\n' "$moved" | head -1)
	[ -z "$moved" ] || due "$moved changed since $(echo "$commit" | cut -c1-7)"
	# The data is outside git, so a rebuild shows only as files written since.
	built=$(cd "$root/game" && find manifest.json seattle.tscn terrain_data assets resorts .godot/imported -type f \
		! -name '*_out*.json' -newer "$last" 2>/dev/null) || due "cannot check the built files"
	built=$(printf '%s\n' "$built" | head -1)
	[ -z "$built" ] || due "game/$built was built since the last one"
	echo "tick: no gate tonight: nothing it tests has changed since $(echo "$commit" | cut -c1-7), which ended $result"
	exit 1
	;;
*) sed -n '2,10p' "$0" >&2; exit 2 ;;
esac
