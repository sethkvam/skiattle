#!/bin/sh
# Run one headless Godot on game/ under a timeout, with its worker threads capped for a ride.
# The gate's ride steps, ride_trace.sh and ride_order.sh start their rides through it.
#
#   GODOT=/path/to/godot tools/headless.sh <timeout-s> <godot args...>
#
# Godot starts a worker for every core, and Jolt wakes them on every physics tick for a map with one rider in it.
# Two workers ride the same ride, byte for byte, on far less CPU (README, "Running it"). RIDE_THREADS sets another
# number, and RIDE_THREADS=0 leaves Godot's own.
#
# Only a project setting sizes the pool, and Godot reads it once as it starts. So game/override.cfg holds the cap for
# START_S seconds and goes again: the game a person starts later has every worker. A Godot that misses the file, or
# finds it, only runs on another number of threads. An override.cfg somebody else wrote stays as it is.
set -eu

START_S=5
mark="; tools/headless.sh wrote this for a ride that is starting, and takes it away again"
cd "$(dirname "$0")/.."
limit=$1
shift
threads=${RIDE_THREADS:-2}
cfg=game/override.cfg

if [ "$threads" != 0 ] && { [ ! -e "$cfg" ] || grep -qF "$mark" "$cfg" 2>/dev/null; }; then
	printf '%s\n; %s\n[threading]\n\nworker_pool/max_threads=%s\n' "$mark" "$$" "$threads" >"$cfg.$$"
	mv -f "$cfg.$$" "$cfg"
	# The last ride to start takes it away: an earlier one finds another's number in the file and leaves it.
	(
		sleep "$START_S"
		if grep -qx "; $$" "$cfg"; then mv -f "$cfg" "${TMPDIR:-/tmp}/skiattle-override.cfg"; fi
	) </dev/null >/dev/null 2>&1 &
fi

# perl alarm: portable timeout on macOS without coreutils.
exec perl -e 'alarm shift; exec @ARGV' "$limit" "$GODOT" --headless --audio-driver Dummy --fixed-fps 60 --path game "$@"
