#!/bin/sh
# Resolve the count before shell arithmetic or xargs -P (zero can mean unlimited).
set -eu
case $1 in
	RIDE_JOBS) jobs=${RIDE_JOBS-8} ;;
	TRACE_JOBS) jobs=${TRACE_JOBS-3} ;;
	ORDER_JOBS) jobs=${ORDER_JOBS-4} ;;
	*) exit 2 ;;
esac

# Strip leading zeroes so that 08 is decimal even in shells with octal arithmetic.
jobs=${jobs#"${jobs%%[!0]*}"}
case $jobs in ''|*[!0123456789]*) jobs= ;; esac
if [ -z "$jobs" ] || [ "${#jobs}" -gt 10 ] || [ "$jobs" -gt 2147483647 ] 2>/dev/null; then
	echo "$1 must be a positive decimal integer (1 to 2147483647)" >&2
	exit 2
fi
host=$(uname -s)
if [ "$host" = Darwin ] && [ "$jobs" -gt 4 ]; then jobs=4; fi
echo "$jobs"
