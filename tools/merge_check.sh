#!/bin/sh
# Which open branches would this one conflict with, without touching the working tree or a checkout.
#
#   tools/merge_check.sh [--no-fetch] [--ref <commit>] [branch ...]
#
# Tries <commit> (default HEAD) against origin/main and each named branch; with none named, against
# every branch on origin that hasn't merged into main. It fetches first, so it doesn't answer from
# old refs. Each line is "clean" or "CONFLICT" with the files, and the files that conflict most end
# the report. A branch that is on origin but abandoned still shows here: it asks git, not GitHub.
# Exit 0 when all merge clean, 1 when any conflicts, 2 when git can't try one.
set -eu

fetch=1 ref=HEAD
while [ $# -gt 0 ]; do
	case $1 in
	--no-fetch) fetch=0 ;;
	--ref) ref=$2; shift ;;
	-*) sed -n 2,10p "$0" >&2; exit 2 ;;
	*) break ;;
	esac
	shift
done

if [ "$fetch" = 1 ]; then
	git fetch -q origin 2>/dev/null || echo "merge_check: couldn't fetch; these are the refs on this machine" >&2
fi
if [ $# -eq 0 ]; then
	set -- origin/main $(git for-each-ref --no-merged origin/main --format='%(refname:short)' refs/remotes/origin |
		grep -vE '^origin(/HEAD|/main)?$' || true)
fi

head=$(git rev-parse --verify "$ref^{commit}")
files=$(mktemp "${TMPDIR:-/tmp}/merge_check.XXXXXX")
trap 'rm -f "$files"' EXIT
conflicts=0 errors=0 tried=0
for branch in "$@"; do
	[ "$(git rev-parse --verify "$branch^{commit}" 2>/dev/null)" != "$head" ] || continue
	tried=$((tried + 1))
	rc=0
	out=$(git merge-tree --write-tree --name-only --no-messages "$head" "$branch" 2>&1) || rc=$?
	case $rc in
	0) echo "clean     $branch" ;;
	1)
		names=$(printf '%s\n' "$out" | tail -n +2 | grep -v '^$')
		echo "CONFLICT  $branch: $(printf '%s\n' "$names" | tr '\n' ' ')"
		printf '%s\n' "$names" >>"$files"
		conflicts=$((conflicts + 1))
		;;
	*)
		echo "ERROR     $branch: $out" >&2
		errors=$((errors + 1))
		;;
	esac
done

echo "merge_check: $(git rev-parse --short "$head") against $tried branches: $conflicts conflict, $errors couldn't try"
if [ -s "$files" ]; then
	echo "files that conflict, by how many branches:"
	sort "$files" | uniq -c | sort -rn | sed 's/^ */  /'
fi
[ "$errors" -eq 0 ] || exit 2
[ "$conflicts" -eq 0 ]
