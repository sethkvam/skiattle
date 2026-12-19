#!/bin/sh
# Exercise the launchers in a fixture without a real Godot, map or host environment.
set -eu
work=$(mktemp -d "${TMPDIR:-/tmp}/ride-jobs.XXXXXX")
mkdir "$work/tools"
cp tools/validate.sh tools/ride_jobs.sh tools/ride_order.sh tools/ride_trace.sh "$work/tools/"
cd "$work"
export PATH="$PWD:$PATH" GODOT="$PWD/stub"
unset RIDE_JOBS TRACE_JOBS ORDER_JOBS
cat >./uname <<'STUB'
#!/bin/sh
echo "$PLATFORM"
STUB
cat >stub <<'STUB'
#!/bin/sh
[ "$1" != --version ] || exit 0
echo worker >>calls
STUB
cat >./xargs <<'STUB'
#!/bin/sh
cat >/dev/null
[ "$1" = -P ] && echo "$2" >>calls
STUB
chmod +x uname stub xargs

limits() (
	export PLATFORM="$1"
	if [ "$#" -eq 5 ]; then export RIDE_JOBS="$5" TRACE_JOBS="$5" ORDER_JOBS="$5"; fi
	: >calls
	sh tools/validate.sh --only city_runs_ski >log
	grep -q " $2 at once:" log && [ "$(cat calls)" = worker ] || { cat log; exit 1; }
	: >calls
	sh tools/ride_trace.sh record out city >log
	[ "$(cat calls)" = "$3" ]
	[ "$(sh tools/ride_jobs.sh ORDER_JOBS)" = "$4" ]
)
limits Darwin 4 3 4
limits Darwin 4 4 4 8
limits Darwin 2 2 2 2
limits Darwin 1 1 1 1
limits Linux 8 3 4
limits Linux 6 6 6 06

export PLATFORM=Darwin
reject() {
	: >calls
	rc=0
	"$@" >log 2>&1 || rc=$?
	if [ "$rc" != 2 ] || [ -s calls ]; then
		echo "expected rejection before launch: $*" >&2
		cat log calls >&2
		exit 1
	fi
}
for bad in '' 0 -1 abc 1+1 999999999999999999999; do
	export RIDE_JOBS=$bad TRACE_JOBS=$bad ORDER_JOBS=$bad
	reject sh tools/validate.sh --only city_runs_ski
	reject sh tools/ride_trace.sh record out city
	reject sh tools/ride_order.sh out
done
echo "ride jobs: ok"
