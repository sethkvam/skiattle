#!/bin/sh
# The overnight dispatcher's age guard (docs/OVERNIGHT.md, "A tick").
#
#   tools/tick.sh start    record now as the tick's start, in .tick-start at the checkout root
#   tools/tick.sh fresh    exit 0 while the tick is under 10 minutes old; otherwise print its
#                          age and exit 1, and the tick stops without acting
#
# A tick that waits (on an approval, a rate limit, a sleeping Mac) wakes up holding a
# thread list and a ready list from when it started. On 2026-10-24 about ten such ticks
# resumed together at 10:24 and launched duplicate workers. Ticks take turns in one
# dispatcher thread, so each tick's start replaces the last one's.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
f="$root/.tick-start"
max=${TICK_MAX_AGE:-600}

case "${1:-}" in
start) date +%s >"$f" ;;
fresh)
	[ -f "$f" ] || { echo "tick: no start recorded; run tools/tick.sh start first" >&2; exit 1; }
	age=$(($(date +%s) - $(cat "$f")))
	if [ "$age" -gt "$max" ]; then
		echo "tick: stale, started ${age} s ago (limit ${max} s); stop without acting" >&2
		exit 1
	fi
	;;
*) sed -n '2,7p' "$0" >&2; exit 2 ;;
esac
