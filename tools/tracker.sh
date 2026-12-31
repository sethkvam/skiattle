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
	v=
	while IFS= read -r line; do
		case $line in "$2:"*) v=${line#"$2:"}; v=${v#"${v%%[! ]*}"}; break ;; esac
	done <"$1"
	printf '%s' "${v:--}"
}

title() { sed -n '1s/^# [A-Z][0-9]*: *//p' "$1"; }

id_of() { b=${1##*/}; printf '%s' "${b%%-*}"; }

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

# One awk over every file, since a sed or grep per field took 80 to 107 s on Windows, where a process is slow to start.
cmd_check() {
	[ -f tasks/queue.md ] || { echo "tasks/queue.md: missing" >&2; return 1; }
	board=tools/board.py
	[ -f "$board" ] || board=
	LC_ALL=C awk '
	function fail(f, what) { print f ": " what | "cat >&2"; failed = 1 }
	function model_ok(m) { # "<model>[, effort <level>][, fast mode on|off]"; opus, sonnet, haiku and fable are T3\047s newest of each
		sub(/, fast mode (on|off)$/, "", m)
		sub(/, effort (low|medium|high|xhigh|max)$/, "", m)
		return m ~ /^((claude|gpt)-[a-z0-9.-]+|opus|sonnet|haiku|fable)$/
	}
	function get(k) { return (cur, k) in field ? field[cur, k] : "-" }
	FILENAME ~ /board\.py$/ {
		board = 1
		if (match($0, /^    "[A-Z][0-9]+":/)) label[substr($0, 6, RLENGTH - 7)] = 1
		if (/^NOT_BUGS = /) on = 1
		if (on) { n = split($0, w, /[^A-Za-z0-9_]+/); for (i = 1; i <= n; i++) label[w[i]] = 1; if (/\)$/) on = 0 }
		next
	}
	FILENAME == "tasks/queue.md" {
		n = split($0, c, /\|/)
		if (n >= 4) {
			k = c[2]; v = c[3]
			gsub(/^ +| +$/, "", k); gsub(/^ +| +$/, "", v)
			if (!(k in queue)) queue[k] = v
		}
		next
	}
	FNR == 1 {
		cur = FILENAME; files[++nf] = cur
		id = cur; sub(/^tasks\//, "", id); sub(/-.*/, "", id); ids[cur] = id; known[id] = 1
		titled[cur] = index($0, "# " id ": ") == 1 && length($0) > length(id) + 4
		done = 0
	}
	/^(State|Status|Lane|Needs|Branch|Model):/ {
		k = $0; sub(/:.*/, "", k); v = $0; sub(/^[A-Za-z]+: */, "", v)
		if (++seen[cur, k] == 1 && v != "") field[cur, k] = v
	}
	/^## / { done = /^## Done when/ }
	done && /^- \[[ x]\] / { boxes[cur]++ }
	END {
		for (q = 1; q <= nf; q++) {
			cur = files[q]; id = ids[cur]; state = get("State"); status = get("Status")
			if (!titled[cur]) fail(cur, "first line must be \047# " id ": <title>\047")
			if (state == "open") {
				if (status !~ /^(needs-triage|needs-info|ready-for-agent|ready-for-human|blocked)$/)
					fail(cur, "open task needs one Status of needs-triage, needs-info, ready-for-agent, ready-for-human, blocked (got \047" status "\047)")
			} else if (state == "closed") {
				if (status != "-" && status != "wontfix") fail(cur, "closed task must drop its Status line (got \047" status "\047)")
			} else fail(cur, "State must be open or closed (got \047" state "\047)")
			if (seen[cur, "Status"] > 1) fail(cur, "more than one Status line")
			split("Lane Needs Branch", must, " ")
			for (i = 1; i <= 3; i++) if (!seen[cur, must[i]]) fail(cur, "missing \047" must[i] ":\047 line")
			if (!boxes[cur]) fail(cur, "needs a \047## Done when\047 section with at least one \047- [ ]\047 item")
			n = split(get("Needs"), need, /[, ]+/)
			for (i = 1; i <= n; i++) if (need[i] != "" && need[i] != "-" && !(need[i] in known)) fail(cur, "Needs names unknown task \047" need[i] "\047")
			if (state == "open" && status == "blocked" && get("Needs") == "-") fail(cur, "blocked with nothing in Needs")
			if (board && !(id in label)) fail(cur, "no bug label: add " id " to tools/board.py\047s BUGS (with what was wrong) or NOT_BUGS")
			m = get("Model")
			if (m != "-" && !model_ok(m)) fail(cur, "Model must read \047<model>[, effort <level>][, fast mode on|off]\047 (got \047" m "\047)")
		}
		n = split("dispatcher_model worker_model reviewer", must, " ")
		for (i = 1; i <= n; i++) if (!model_ok(queue[must[i]]))
			fail("tasks/queue.md", must[i] " must read \047<model>[, effort <level>][, fast mode on|off]\047 (got \047" queue[must[i]] "\047)")
		if (failed) exit 1
		print "tracker: ok (" nf " tasks)"
	}' $board tasks/queue.md tasks/[A-Z][0-9]*-*.md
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
