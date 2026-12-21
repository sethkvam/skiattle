#!/bin/sh
# Query and validate Markdown task files under tasks/ (see tasks/README.md).
#
#   tools/tracker.sh open      List open tasks with status, lane, needs, checklist progress, and title.
#   tools/tracker.sh ready     List ready-for-agent or blocked tasks with closed needs, no taker, and
#                              a free lane, ordered by tasks/queue.md. Ready-for-human tasks stay
#                              taken but do not block their lane.
#   tools/tracker.sh taken     List taken open tasks as "<id> <lane> <branch>".
#   tools/tracker.sh branch ID Print the worker branch name ("night/<task-stem>") for ID.
#   tools/tracker.sh check     Validate task file headers, checkboxes, needs, bug labels, and models.
#   tools/tracker.sh model ID  Print the task's Model override or worker_model from tasks/queue.md.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
self=$root/tools/${0##*/}   # $0 can be relative to the directory it was run from
cd "$root"

field() { # field <file> <name> -> value, or "-"
	v=$(sed -n "s/^$2: *//p" "$1" | head -1)
	printf '%s' "${v:--}"
}

title() { sed -n '1s/^# [A-Z][0-9]*: *//p' "$1"; }

id_of() { b=$(basename "$1"); printf '%s' "${b%%-*}"; }

model_ok() { # model_ok <value>: true when it reads "<model>[, effort <level>][, fast mode on|off]"
	# opus, sonnet, haiku and fable are T3's names for the newest model of each family.
	printf '%s\n' "$1" | grep -Eq '^((claude|gpt)-[a-z0-9.-]+|opus|sonnet|haiku|fable)(, effort (low|medium|high|xhigh|max))?(, fast mode (on|off))?$'
}

queue_setting() { # queue_setting <name> -> its Value column in tasks/queue.md's Settings table
	sed -n "s/^| $1 | \([^|]*[^ |]\) *|.*/\1/p" tasks/queue.md | head -1
}

boxes() { # boxes <file> -> "ticked total" inside ## Done when
	awk '/^## /{on=($0 ~ /^## Done when/)} on && /^- \[[ x]\] /{t++; if ($0 ~ /^- \[x\]/) k++} END{printf "%d %d", k, t}' "$1"
}

cmd_open() {
	subjects=$(git log --format=%s 2>/dev/null || true)
	for f in tasks/[A-Z][0-9]*-*.md; do
		[ "$(field "$f" State)" = closed ] && continue
		id=$(id_of "$f")
		pr=""
		case "$subjects" in *"($id)"*) pr="pr" ;; esac
		set -- $(boxes "$f")
		printf '%-3s %-16s %-9s %-7s %5s %-2s %s\n' "$id" "$(field "$f" Status)" \
			"$(field "$f" Lane)" "$(field "$f" Needs | tr -d ' ')" "$1/$2" "$pr" "$(title "$f")"
	done
}

closed_ids() {
	for f in tasks/[A-Z][0-9]*-*.md; do
		if [ "$(field "$f" State)" = closed ]; then id_of "$f"; printf '\n'; fi
	done
}

# A task is taken when its Branch: line is set on this checkout, when a branch named
# night/<ID>-* exists, or when a branch's own commits set its Branch: line. Every worktree
# on this machine shares one .git, so a worker's branch counts from the moment T3 creates
# it, before the worker's first commit, and without asking GitHub.
cmd_taken() {
	{
		for f in tasks/[A-Z][0-9]*-*.md; do
			b=$(field "$f" Branch)
			[ "$b" = "-" ] || echo "$(id_of "$f") $b"
		done
		git for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null | while read -r ref; do
			case "$ref" in night/[A-Z][0-9]*-*)
				id=${ref#night/}
				echo "${id%%-*} $ref"
				continue
				;;
			esac
			git diff --name-only main..."$ref" -- 'tasks/[A-Z][0-9]*-*.md' 2>/dev/null | while read -r f; do
				if git show "$ref:$f" 2>/dev/null | grep -Eq '^Branch: *[^ -]'; then echo "$(id_of "$f") $ref"; fi
			done
		done
	} | sort -u | while read -r id ref; do
		f=$(ls tasks/"$id"-*.md 2>/dev/null | head -1)
		if [ -n "$f" ] && [ "$(field "$f" State)" != closed ]; then echo "$id $(field "$f" Lane | tr ' ' _) $ref"; fi
	done
}

# The lanes that cmd_taken's lines on stdin keep busy. A ready-for-human task keeps none:
# the dispatcher reads task files on main, where that status means the PR has merged and
# the task only waits on a person. On a worker's unmerged branch, main still has its old
# status, so the lane stays busy until the merge.
busy_lanes() {
	while read -r id lane ref; do
		[ -n "$id" ] || continue
		f=$(ls tasks/"$id"-*.md | head -1)
		[ "$(field "$f" Status)" = ready-for-human ] || echo "$lane"
	done
}

cmd_ready() {
	closed=$(closed_ids)
	taken=$(cmd_taken)
	taken_ids=$(printf '%s\n' "$taken" | cut -d' ' -f1)
	busy_lanes=$(printf '%s\n' "$taken" | busy_lanes)
	order=$(sed -n 's/^[0-9]*\. *\([A-Z][0-9][0-9]*\)[^A-Za-z0-9].*/\1/p' tasks/queue.md 2>/dev/null || true)
	for f in tasks/[A-Z][0-9]*-*.md; do
		[ "$(field "$f" State)" = closed ] && continue
		case "$(field "$f" Status)" in ready-for-agent | blocked) ;; *) continue ;; esac
		if printf '%s\n' "$taken_ids" | grep -qx "$(id_of "$f")"; then continue; fi
		if printf '%s\n' "$busy_lanes" | grep -qx "$(field "$f" Lane | tr ' ' _)"; then continue; fi
		ok=1
		for n in $(field "$f" Needs | tr ',' ' '); do
			[ "$n" = "-" ] && continue
			case "
$closed
" in *"
$n
"*) ;; *) ok=0 ;; esac
		done
		if [ $ok = 1 ]; then id_of "$f"; printf '\n'; fi
	done >"${TMPDIR:-/tmp}/tracker-ready.$$"
	# Queue order first, then the rest in id order.
	for id in $order; do grep -qx "$id" "${TMPDIR:-/tmp}/tracker-ready.$$" && echo "$id"; done
	for id in $(sort "${TMPDIR:-/tmp}/tracker-ready.$$"); do
		printf '%s\n' "$order" | grep -qx "$id" || echo "$id"
	done
	rm -f "${TMPDIR:-/tmp}/tracker-ready.$$"
}

cmd_check() {
	failed=0
	fail() { echo "$1: $2" >&2; failed=1; }
	ids=""
	# tools/board.py's labels: a BUGS key is a line '    "<ID>": ...', NOT_BUGS a list of ids up to its ')'.
	not_bugs=$(sed -n '/^NOT_BUGS = /,/)$/p' tools/board.py 2>/dev/null)
	for f in tasks/[A-Z][0-9]*-*.md; do ids="$ids $(id_of "$f")"; done
	for f in tasks/[A-Z][0-9]*-*.md; do
		id=$(id_of "$f")
		head -1 "$f" | grep -q "^# $id: ." || fail "$f" "first line must be '# $id: <title>'"
		state=$(field "$f" State)
		status=$(field "$f" Status)
		case "$state" in
		open)
			case "$status" in
			needs-triage | needs-info | ready-for-agent | ready-for-human | blocked) ;;
			*) fail "$f" "open task needs one Status of needs-triage, needs-info, ready-for-agent, ready-for-human, blocked (got '$status')" ;;
			esac
			;;
		closed)
			case "$status" in - | wontfix) ;; *) fail "$f" "closed task must drop its Status line (got '$status')" ;; esac
			;;
		*) fail "$f" "State must be open or closed (got '$state')" ;;
		esac
		[ "$(grep -c '^Status:' "$f")" -le 1 ] || fail "$f" "more than one Status line"
		for k in Lane Needs Branch; do grep -q "^$k:" "$f" || fail "$f" "missing '$k:' line"; done
		set -- $(boxes "$f")
		[ "$2" -ge 1 ] || fail "$f" "needs a '## Done when' section with at least one '- [ ]' item"
		for n in $(field "$f" Needs | tr ',' ' '); do
			[ "$n" = "-" ] && continue
			case " $ids " in *" $n "*) ;; *) fail "$f" "Needs names unknown task '$n'" ;; esac
		done
		if [ "$state" = open ] && [ "$status" = blocked ]; then
			[ "$(field "$f" Needs)" != "-" ] || fail "$f" "blocked with nothing in Needs"
		fi
		if [ -f tools/board.py ] && ! grep -q "^    \"$id\":" tools/board.py && ! printf '%s\n' "$not_bugs" | grep -qw "$id"; then
			fail "$f" "no bug label: add $id to tools/board.py's BUGS (with what was wrong) or NOT_BUGS"
		fi
		m=$(field "$f" Model)
		[ "$m" = "-" ] || model_ok "$m" ||
			fail "$f" "Model must read '<model>[, effort <level>][, fast mode on|off]' (got '$m')"
	done
	if [ -f tasks/queue.md ]; then
		for k in dispatcher_model worker_model reviewer; do
			m=$(queue_setting $k)
			model_ok "$m" ||
				fail tasks/queue.md "$k must read '<model>[, effort <level>][, fast mode on|off]' (got '$m')"
		done
	else
		fail tasks/queue.md "missing"
	fi
	[ $failed = 0 ] && echo "tracker: ok ($(ls tasks/[A-Z][0-9]*-*.md | wc -l | tr -d ' ') tasks)"
	return $failed
}

cmd_model() {
	f=$(ls tasks/"$1"-*.md 2>/dev/null | head -1)
	[ -n "$f" ] || { echo "tracker: no task '$1'" >&2; exit 2; }
	m=$(field "$f" Model)
	[ "$m" != "-" ] || m=$(queue_setting worker_model)
	printf '%s\n' "$m"
}

cmd_branch() {
	f=$(ls tasks/"$1"-*.md 2>/dev/null | head -1)
	[ -n "$f" ] || { echo "tracker: no task '$1'" >&2; exit 2; }
	b=$(basename "$f" .md)
	printf 'night/%s\n' "$b"
}

case "${1:-}" in
open) cmd_open ;;
ready) cmd_ready ;;
taken) cmd_taken ;;
branch) cmd_branch "${2:?usage: tools/tracker.sh branch ID}" ;;
check) cmd_check ;;
model) cmd_model "${2:?usage: tools/tracker.sh model ID}" ;;
*) sed -n '2,11p' "$self" >&2; exit 2 ;;
esac
