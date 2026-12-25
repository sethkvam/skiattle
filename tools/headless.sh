#!/bin/sh
# GODOT=/path/to/godot tools/headless.sh <timeout-s> <godot args...>
# Godot reads the worker count once at startup. Share the cap for five seconds among
# rides starting together. A ride that misses it keeps Godot's own pool (README, "Running it").
#
# RIDE_JOBS, TRACE_JOBS and ORDER_JOBS each cap one command, so three worktrees at 4 each can run 12 Godots of 2 to 3 GB,
# and the Mac swaps. Every Godot started here first takes one of the machine's slots, which every worktree shares: a lock on
# a file in the repository's .git/godot-slots, one slot for each 4.5 GB of memory (4 on an 18 GB Mac). The lock goes
# when Godot and anything it started have ended, however they end. The timeout starts once the slot is taken.
# GODOT_SLOTS sets another number, and GODOT_SLOTS=0 takes none. Windows takes none unless it is set.
set -eu

cd "$(dirname "$0")/.."
limit=$1
shift
threads=${RIDE_THREADS:-2}
cfg=game/override.cfg
mark="; tools/headless.sh wrote this for a ride that is starting, and takes it away again"
case $threads in *[!0-9]*|0?*) echo "RIDE_THREADS must be 0 or a positive integer without leading zeros" >&2; exit 2 ;; esac

if [ -z "${GODOT_SLOTS:-}" ]; then
	case $(uname -s) in
	Darwin) bytes=$(sysctl -n hw.memsize 2>/dev/null || echo 0) ;;
	Linux) bytes=$(awk '/^MemTotal/ { printf "%.0f", $2 * 1024 }' /proc/meminfo 2>/dev/null || echo 0) ;;
	*) bytes= ;;
	esac
	GODOT_SLOTS=0
	[ -z "$bytes" ] || GODOT_SLOTS=$((bytes / 4500000000))
	[ -z "$bytes" ] || [ "$GODOT_SLOTS" -gt 0 ] || GODOT_SLOTS=1
fi
case $GODOT_SLOTS in *[!0-9]*|0?*) echo "GODOT_SLOTS must be 0 or a positive integer without leading zeros" >&2; exit 2 ;; esac

# Take a slot, then become what follows it. Perl's flock outlives the exec because $^F keeps files up to 9 open across it.
# A sandbox that can't write to .git can still lock a slot's file by reading it. With no slot to lock or wait for, run without.
take='
	use Fcntl ":flock";
	use POSIX ();
	my ($slots, $dir) = splice @ARGV, 0, 2;
	$^F = 9;
	my ($slot, $waited);
	TAKE: while ($slots) {
		my ($busy, $why);
		for my $i (1 .. $slots) {
			my $file;
			if ((open $file, ">>", "$dir/$i" or open $file, "<", "$dir/$i") and flock $file, LOCK_EX | LOCK_NB) {
				POSIX::dup2(fileno $file, 9) if fileno $file > 9;   # where the cleanup below closes it
				$slot = $file;
				last TAKE;
			}
			$why = "$dir/$i: $!";
			$busy ||= $!{EWOULDBLOCK};
		}
		unless ($busy) {
			print STDERR "headless.sh: running without a Godot slot: $why\n";
			last;
		}
		print STDERR "headless.sh: waiting for one of this machine\x27s $slots Godot slots\n" unless $waited++;
		sleep 1;
	}
	exec @ARGV or die "headless.sh: $ARGV[0]: $!\n";'
if [ "${HEADLESS_SLOT:-}" != taken ]; then
	if ! slots=$(git rev-parse --git-common-dir 2>/dev/null)/godot-slots; then
		[ "$GODOT_SLOTS" = 0 ] || [ ! -e .git ] || echo "headless.sh: running without a Godot slot: git can't read this checkout" >&2
		GODOT_SLOTS=0
	fi
	[ "$GODOT_SLOTS" = 0 ] || mkdir -p "$slots" 2>/dev/null || true
	HEADLESS_SLOT=taken exec perl -e "$take" "$GODOT_SLOTS" "$slots" "$PWD/tools/headless.sh" "$limit" "$@"
fi
unset HEADLESS_SLOT

# Only replace an unedited cap. An opt-out also clears one left by a killed launcher.
generated() {
	[ -f "$cfg" ] && [ ! -L "$cfg" ] && perl -0777 -e '
		my $mark = shift;
		exit((<> // "") !~ m{\A\Q$mark\E\n; [0-9]+ workers=([1-9][0-9]*)\n\[threading\]\n\nworker_pool/max_threads=\1\n\z});
	' "$mark" "$cfg"
}
cap() { printf '%s\n; %s workers=%s\n[threading]\n\nworker_pool/max_threads=%s\n' "$mark" "$$" "$threads" "$threads"; }
publish() {
	if generated; then mv -f "$tmp" "$cfg"
	else [ ! -e "$cfg" ] && [ ! -L "$cfg" ] && mv -n "$tmp" "$cfg" && [ ! -e "$tmp" ]; fi
}

if [ "$threads" = 0 ]; then
	if generated; then rm -f "$cfg" || true; fi
elif tmp=$(mktemp "$cfg.XXXXXX") && cap >"$tmp" && publish; then
	# The last ride to start takes it away. Leave later rides and user edits alone.
	(
		trap '' HUP TERM
		sleep 5
		if [ -f "$cfg" ] && [ ! -L "$cfg" ] && cap | cmp -s - "$cfg"; then rm -f "$cfg"; fi
	) </dev/null >/dev/null 2>&1 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&- &   # and none of the slot's file, or it would hold it
elif [ -n "$tmp" ]; then
	rm -f "$tmp" || true
fi

# perl alarm: portable timeout on macOS without coreutils.
exec perl -e 'alarm shift; exec @ARGV or die "headless.sh: $ARGV[0]: $!\n"' "$limit" "$GODOT" --headless --audio-driver Dummy --fixed-fps 60 --path game "$@"
