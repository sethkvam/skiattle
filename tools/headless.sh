#!/bin/sh
# Run one headless Godot on game/ under a timeout, with its worker threads capped for a ride, once this machine
# has memory for it. The gate's Godot steps, ride_trace.sh and ride_order.sh start theirs through it.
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
#
# RIDE_JOBS, TRACE_JOBS and ORDER_JOBS each cap one command, so three worktrees at 4 each can run 12 Godots of 2 to 3 GB,
# and the Mac swaps. Every Godot started here first takes one of the machine's slots, which every worktree shares: a lock on
# a file in the repository's .git/godot-slots, one slot for each 4.5 GB of memory (4 on an 18 GB Mac). The lock is the
# process's own, so it goes when Godot ends, however it ends. The timeout starts once the slot is taken.
# GODOT_SLOTS sets another number, and GODOT_SLOTS=0 takes none. Windows takes none unless it is set.
set -eu

START_S=5
mark="; tools/headless.sh wrote this for a ride that is starting, and takes it away again"
cd "$(dirname "$0")/.."
limit=$1
shift
threads=${RIDE_THREADS:-2}
cfg=game/override.cfg

if [ -z "${GODOT_SLOTS:-}" ]; then
	case $(uname -s) in
	Darwin) bytes=$(sysctl -n hw.memsize 2>/dev/null || echo 0) ;;
	Linux) bytes=$(awk '/^MemTotal/ { printf "%.0f", $2 * 1024 }' /proc/meminfo) ;;
	*) bytes= ;;
	esac
	GODOT_SLOTS=0
	[ -z "$bytes" ] || GODOT_SLOTS=$((bytes / 4500000000))
	[ -z "$bytes" ] || [ "$GODOT_SLOTS" -gt 0 ] || GODOT_SLOTS=1
fi
slots=$(git rev-parse --git-common-dir)/godot-slots
[ "$GODOT_SLOTS" = 0 ] || mkdir -p "$slots" 2>/dev/null || GODOT_SLOTS=0

# Take a slot, then become what follows it. Perl's flock outlives the exec because $^F keeps the file open across it.
take='
	use Fcntl ":flock";
	my ($slots, $dir) = splice @ARGV, 0, 2;
	$^F = 255;
	my ($slot, $waited);
	TAKE: while ($slots) {
		for my $i (1 .. $slots) {
			open my $file, ">>", "$dir/$i" or last TAKE;   # no lock to be had here: run without
			if (flock $file, LOCK_EX | LOCK_NB) { $slot = $file; last TAKE }
		}
		print STDERR "headless.sh: waiting for one of this machine\x27s $slots Godot slots\n" unless $waited++;
		sleep 1;
	}
	exec @ARGV or die "headless.sh: $ARGV[0]: $!\n";'
if [ "${HEADLESS_SLOT:-}" != taken ]; then
	HEADLESS_SLOT=taken exec perl -e "$take" "$GODOT_SLOTS" "$slots" "$PWD/tools/headless.sh" "$limit" "$@"
fi
unset HEADLESS_SLOT

if [ "$threads" != 0 ] && { [ ! -e "$cfg" ] || grep -qF "$mark" "$cfg" 2>/dev/null; }; then
	printf '%s\n; %s\n[threading]\n\nworker_pool/max_threads=%s\n' "$mark" "$$" "$threads" >"$cfg.$$"
	mv -f "$cfg.$$" "$cfg"
	# The last ride to start takes it away: an earlier one finds another's number in the file and leaves it.
	(
		sleep "$START_S"
		if grep -qx "; $$" "$cfg"; then mv -f "$cfg" "${TMPDIR:-/tmp}/skiattle-override.cfg"; fi
	) </dev/null >/dev/null 2>&1 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&- &   # and none of the slot's file, or it would hold it
fi

# perl alarm: portable timeout on macOS without coreutils.
exec perl -e 'alarm shift; exec @ARGV' "$limit" "$GODOT" --headless --audio-driver Dummy --fixed-fps 60 --path game "$@"
