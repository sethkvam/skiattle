#!/bin/sh
# The overnight dispatcher's update and age guard (docs/OVERNIGHT.md, "A tick").
#
#   tools/tick.sh start    record now as the tick's start, in .tick-start at the checkout root
#   tools/tick.sh pull     fetch origin's main and fast-forward this checkout to it; exit
#                          non-zero when it can't, and the tick ends without launching
#   tools/tick.sh fresh    exit 0 while the tick is under 10 minutes old; otherwise print its
#                          age and exit 1, and the tick stops without acting
#
# A tick that waits (on an approval, a rate limit, a sleeping Mac) wakes up holding a
# thread list and a ready list from when it started. On 2026-10-24 about ten such ticks
# resumed together at 10:24 and launched duplicate workers. Ticks take turns in one
# dispatcher thread, so each tick's start replaces the last one's.
#
# On the night of 2026-11-02 "git pull --ff-only" failed on 4 of 15 ticks with "fatal: Cannot
# fast-forward to multiple branches." branch.main has one merge entry, so the likely cause,
# unconfirmed, is another process fetching in this checkout and leaving two merge candidates
# in FETCH_HEAD. pull merges origin/main by name and never reads FETCH_HEAD.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
f="$root/.tick-start"
max=${TICK_MAX_AGE:-600}

case "${1:-}" in
start) date +%s >"$f" ;;
pull)
	# Two fetches racing for origin/main: the loser fails with "is at <sha> but expected
	# <sha>" or finds the winner's lock. The ref moved or is about to, so go on to the merge;
	# at worst this tick works from the last fetch and the next one catches up. Any other
	# fetch failure ends the tick. So does the merge, on a diverged main or on local changes
	# the fast-forward would overwrite; other untracked or modified files don't stop it.
	if ! err=$(git -C "$root" fetch -q origin main 2>&1); then
		case "$err" in
		*"cannot lock ref"*"but expected"* | *"cannot lock ref"*".lock': File exists"*)
			printf 'tick: another fetch is running, merging origin/main as it stands: %s\n' "$err" >&2
			;;
		*)
			printf '%s\n' "$err" >&2
			exit 1
			;;
		esac
	fi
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
*) sed -n '2,9p' "$0" >&2; exit 2 ;;
esac
