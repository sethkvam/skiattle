#!/bin/sh
# GODOT=/path/to/godot tools/headless.sh <timeout-s> <godot args...>
# Godot reads the worker count once at startup. Share the cap for five seconds among
# rides starting together. A ride that misses it keeps Godot's own pool (README, "Running it").
set -eu

cd "$(dirname "$0")/.."
limit=$1
shift
threads=${RIDE_THREADS:-2}
cfg=game/override.cfg
mark="; tools/headless.sh wrote this for a ride that is starting, and takes it away again"
case $threads in *[!0-9]*|0?*) echo "RIDE_THREADS must be 0 or a positive integer without leading zeros" >&2; exit 2 ;; esac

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
	) </dev/null >/dev/null 2>&1 &
elif [ -n "$tmp" ]; then
	rm -f "$tmp" || true
fi

# perl alarm: portable timeout on macOS without coreutils.
exec perl -e 'alarm shift; exec @ARGV' "$limit" "$GODOT" --headless --audio-driver Dummy --fixed-fps 60 --path game "$@"
