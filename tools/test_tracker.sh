#!/bin/sh
# Checks that tools/tracker.sh ready leaves out a task once a branch has taken it, and
# every task in its lane, before any PR exists. The overnight dispatcher launches the
# first line of ready, so a task missing here is a duplicate worker (docs/OVERNIGHT.md).
set -eu

src=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d "${TMPDIR:-/tmp}/test-tracker.XXXXXX")
mkdir -p "$t/tools" "$t/tasks"
cp "$src/tools/tracker.sh" "$t/tools/"

task() { # task <id> <lane>
	printf '# %s: t\nState: open\nStatus: ready-for-agent\nLane: %s\nNeeds: -\nBranch: -\n## Done when\n- [ ] x\n' \
		"$1" "$2" >"$t/tasks/$1-t.md"
}
task A1 One
task A2 One
task B1 Two
task C1 Three
printf '# Queue\n\n1. A1\n2. B1\n3. C1\n4. A2\n' >"$t/tasks/queue.md"

g() { git -C "$t" -c user.name=t -c user.email=t@t -c core.autocrlf=false "$@"; }
g init -q -b main
g add -A
g commit -qm init
g branch "$("$t/tools/tracker.sh" branch A1)" # a worker launched, no commit yet
g switch -qc day-b1                           # a day thread's own commit takes B1
sed -i.bak 's/^Branch: -/Branch: day-b1/' "$t/tasks/B1-t.md"
g commit -qam "take B1"
g switch -q main

got=$("$t/tools/tracker.sh" ready | tr '\n' ' ')
mv "$t" "$t.done" # bash-guard blocks rm; $TMPDIR is cleared by the OS
if [ "$got" = "C1 " ]; then
	echo "tracker ready: PASS"
else
	echo "tracker ready: FAIL, expected 'C1 ', got '$got'" >&2
	exit 1
fi
