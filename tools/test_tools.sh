#!/bin/sh
# The agents' tools, without Godot or the data: what each is relied on to say. The gate's own result
# comes first, because a partial or failed run that read as a pass would let a broken PR through.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/test_tools.XXXXXX")
failed=0

check() { # check <what> <command...>: passes when the command does
	what=$1
	shift
	if ! "$@"; then
		echo "FAIL: $what" >&2
		failed=1
	fi
}
says() { grep -q -- "$2" "$1"; }
silent() { ! grep -q -- "$2" "$1"; }

# --- tools/validate.sh, against a Godot that passes unless its script's name is in STUB_FAIL
stub=$work/godot
cat >"$stub" <<EOF
#!/bin/sh
echo "\$*" >>"$work/calls"
[ "\$1" != --version ] || { echo stub; exit 0; }
case "\$*" in *"\${STUB_FAIL:-no such script}"*) echo failing; exit 1 ;; esac
case "\$*" in *test_runs*) i=0; while [ \$i -lt 200 ]; do echo " PASS "; i=\$((i + 1)); done; echo "200 runs, 200 pass" ;; esac
EOF
chmod +x "$stub"

gate() { # gate <out> <args...> -> its exit code in $rc
	out=$1
	shift
	rc=0
	GODOT=$stub tools/validate.sh "$@" >"$work/$out" 2>&1 || rc=$?
}

gate list --list
check "--list names the last step" says "$work/list" '^runs_crystal_snowboard$'
check "--list runs nothing" test ! -e "$work/calls"
gate list_quick --list quick
check "--list quick leaves out the city" silent "$work/list_quick" city_runs_ski

export STUB_FAIL=test_rider_physics
gate stop --only physics,rider_figure
check "a failure exits 1" test "$rc" -eq 1
check "a failure stops at the first step" silent "$work/stop" '==> rider_figure'

gate on --keep-going --only physics,rider_figure
unset STUB_FAIL
check "--keep-going exits 1 on a failure" test "$rc" -eq 1
check "--keep-going runs on past it" says "$work/on" '==> rider_figure'
check "--keep-going names what failed" says "$work/on" 'FAILED: physics'
check "a failed run never reads ok" silent "$work/on" 'validate: ok'

gate part --from runs_crystal_ski
check "a partial run that passes exits 0" test "$rc" -eq 0
check "--from starts at its step" silent "$work/part" '==> runs_stevens_ski'
check "--from runs to the end" says "$work/part" '==> runs_crystal_snowboard'
check "a partial run says it is partial" says "$work/part" 'validate: partial'
check "a partial run never reads ok" silent "$work/part" 'validate: ok'

: >"$work/calls"
gate typo --only phsyics
check "an unknown step exits 2" test "$rc" -eq 2
check "an unknown step runs nothing" test ! -s "$work/calls"
gate mode --from survival quick
check "a step outside the mode exits 2" test "$rc" -eq 2
gate word quik
check "an unknown mode exits 2" test "$rc" -eq 2

# --- tools/ride_compare.py
mkdir "$work/a" "$work/b"
base='{"name":"Same","pass":true,"time_s":1.0,"falls":[],"wall_s":5.0}'
printf '[%s,{"name":"Moves","pass":true,"time_s":10.0,"falls":[]},{"name":"Gone","pass":true}]\n' "$base" >"$work/a/city_ski.json"
printf '[%s,{"name":"Moves","pass":false,"time_s":12.5,"falls":[{"s":3}]},{"name":"New","pass":true}]\n' \
	"$(printf '%s' "$base" | sed 's/5.0/9.0/; s/}$/,"skims":[{"v_out":7.0}]}/')" >"$work/b/city_ski.json"
rc=0
python3 -I tools/ride_compare.py "$work/a" "$work/b" >"$work/cmp" || rc=$?
check "moved rides exit 1" test "$rc" -eq 1
check "a flipped run is called out" says "$work/cmp" 'Moves: NOW FAILS, falls 0 -> 1, time_s 10.00 -> 12.50'
check "the wall clock, and a field the older file predates, aren't moves" silent "$work/cmp" 'Same:'
check "a run gone and a run new show" says "$work/cmp" 'Gone: gone'
python3 -I tools/ride_compare.py "$work/a" "$work/a" >"$work/cmp" || check "the same rides exit 0" false

row() { printf '[[1.0,2.0,%s],[0,0,0],[0,0,0],[0,1,0],true,false,false,0.0,0.0,1.0,false,0.0,false,[0,0,0],false,0.0,0.0,0.0,false,0.0,false,false,false,0.0,0.0,false,false,0,0,0.0,0.0,[0,1,0],0.0,[0,0,1],0.0,0.0,0.0,0.0,false,%s,0,0,0,0,0,0,0]' "$1" "$2"; }
{ echo "run Parts"; echo "60 $(row 3.0 0.0)"; echo "120 $(row 3.0 0.0)"; echo "sha256 aa"; echo "run Alike"; echo "60 $(row 1.0 0.0)"; echo "sha256 bb"; echo "done 2 runs"; } >"$work/a.trace"
{ echo "run Parts"; echo "60 $(row 3.0 0.0)"; echo "120 $(row 4.5 0.25)"; echo "sha256 cc"; echo "run Alike"; echo "60 $(row 1.0 0.0)"; echo "sha256 bb"; echo "done 2 runs"; } >"$work/b.trace"
rc=0
python3 -I tools/ride_compare.py --trace "$work/a.trace" "$work/b.trace" >"$work/tr" || rc=$?
check "differing traces exit 1" test "$rc" -eq 1
check "a trace names the first tick and the fields" says "$work/tr" 'Parts: tick 120 (2 s): global_position .*; _slip_s 0.0 -> 0.25'
check "a run alike in both isn't listed" silent "$work/tr" 'Alike:'

# The order check: a run that rides alike after another run passes, one that parts fails, and a trace that
# doesn't ride the run can't pass by leaving the comparison out.
order=$work/order
mkdir "$order"
ride_row() { printf 'run %s\n60 %s\nsha256 %s\nresult {"falls":[],"result":"finished","time_s":%s}\n' "$1" "$(row 3.0 0.0)" "$2" "$3"; }
{ ride_row Target aa 5.0; echo "done 1 runs"; } >"$order/ski_alone_target.trace"
{ ride_row Before ff 1.0; ride_row Target aa 5.0; echo "done 2 runs"; } >"$order/ski_after_before.trace"
python3 -I tools/ride_compare.py --orders "$order" >"$work/ord" || check "orders that ride alike exit 0" false
check "the comparisons are counted" says "$work/ord" '1 of 1 orders'
{ ride_row Before ff 1.0; ride_row Target ab 5.5; echo "done 2 runs"; } >"$order/ski_after_before.trace"
rc=0
python3 -I tools/ride_compare.py --orders "$order" >"$work/ord" || rc=$?
check "an order that parts exits 1" test "$rc" -eq 1
check "it says where it parted" says "$work/ord" 'PARTS after 1 others'
{ ride_row Before ff 1.0; echo "done 1 runs"; } >"$order/ski_after_before.trace"
rc=0
python3 -I tools/ride_compare.py --orders "$order" >"$work/ord" 2>&1 || rc=$?
check "an order that leaves the run out exits 2" test "$rc" -eq 2
mkdir "$work/no_orders"
rc=0
python3 -I tools/ride_compare.py --orders "$work/no_orders" >"$work/ord" 2>&1 || rc=$?
check "nothing to compare exits 2" test "$rc" -eq 2

# --- tools/merge_check.sh, in a repo of its own
repo=$work/repo
git init -q -b main "$repo"
git -C "$repo" config user.email test@example.invalid
git -C "$repo" config user.name test
printf 'one\n' >"$repo/f"
git -C "$repo" add f
git -C "$repo" commit -qm base
for b in fights agrees; do git -C "$repo" branch "$b"; done
printf 'mine\n' >"$repo/f"
git -C "$repo" commit -qam mine
git -C "$repo" switch -q fights
printf 'theirs\n' >"$repo/f"
git -C "$repo" commit -qam theirs
git -C "$repo" switch -q agrees
printf 'x\n' >"$repo/g"
git -C "$repo" add g
git -C "$repo" commit -qm other
git -C "$repo" switch -q main
rc=0
(cd "$repo" && sh "$root/tools/merge_check.sh" --no-fetch fights agrees) >"$work/mc" || rc=$?
check "a conflict exits 1" test "$rc" -eq 1
check "a conflict names its branch and file" says "$work/mc" 'CONFLICT  fights: f'
check "a clean branch reads clean" says "$work/mc" 'clean     agrees'
(cd "$repo" && sh "$root/tools/merge_check.sh" --no-fetch agrees) >"$work/mc" || check "all clean exits 0" false
git -C "$repo" status --porcelain >"$work/mc_status"
check "the check leaves the tree alone" test ! -s "$work/mc_status"

# --- tools/pipeline.sh
tools/pipeline.sh city --from 51 --dry-run >"$work/p"
check "--from starts at the first of a repeated step" test "$(grep -c 50_export_engine "$work/p")" -eq 1
check "--from keeps what comes after" says "$work/p" 'build_scene.gd'
tools/pipeline.sh resorts --from r41 --dry-run baker >"$work/p"
check "the areas reach each step" says "$work/p" 'r50_export.py baker'
check "the areas reach the scene" says "$work/p" 'build_resort_scene.gd -- baker'
check "the steps before --from stay out" silent "$work/p" 'r40_runs'
rc=0
tools/pipeline.sh city --from nope --dry-run >"$work/p" 2>&1 || rc=$?
check "an unknown step exits 2 and lists them" test "$rc" -eq 2
check "the list of steps shows" says "$work/p" '51_runs.py'

# --- tools/gate_steps.py: a step it leaves out never runs, so these are the cases it must not miss
steps() { python3 -I tools/gate_steps.py --only --files "$@"; }
has() { printf ',%s,' "$1" | grep -q ",$2,"; }
check "a doc reaches no step" test "$(steps README.md)" = none
d=tasks   # a task path built here, since a path this file names is one the tools step reads
task="$d/$(ls "$d" | grep -m1 -- '^[A-Z][0-9][0-9]*-')"
check "a task file reaches the tracker alone" test "$(steps "$task")" = tracker
check "the gate's script reaches every step" test "$(steps tools/validate.sh)" = all
s=$(steps game/tools/test_grinds.gd)
check "a test reaches its step" has "$s" grinds
check "a test leaves other steps out" sh -c "! printf ',%s,' '$s' | grep -q ',heli,'"
s=$(steps game/tools/test_career.gd)
check "steps that share a log file run together" sh -c "printf ',%s,' '$s' | grep -q ',career_quit,career_after_quit,'"
s=$(steps game/scripts/rider.gd)
check "the rider reaches the city's and the ski areas' rides" sh -c "printf ',%s,' '$s' | grep -q ',city_runs_ski,' && printf ',%s,' '$s' | grep -q ',runs_crystal_snowboard,'"
check "a step that rides a built scene brings the scene check" has "$s" scenes
s=$(steps game/scripts/no_such_script.gd)
check "a game file no step reads reaches every Godot step, the shell's too" sh -c "printf ',%s,' '$s' | grep -q ',ride_order,' && printf ',%s,' '$s' | grep -q ',runs_baker_ski,'"

# --- tools/count_courses.py
fake=$work/fake
mkdir -p "$fake/tools" "$fake/game/resorts/baker"
printf 'baseline_baker=2\nbaseline_stevens=1\n' >"$fake/tools/validate.sh"
printf '{"courses": [{}, {}]}' >"$fake/game/resorts/baker/manifest.json"
rc=0
python3 -I tools/count_courses.py "$fake" >"$work/cc" || rc=$?
check "an area under its baseline exits 1" test "$rc" -eq 1
check "a missing area is named" says "$work/cc" 'stevens has 0 courses'
check "an area at its baseline passes" says "$work/cc" 'baker: 2 courses, baseline 2'

[ "$failed" -eq 0 ] || { echo "test_tools: failed; files in $work" >&2; exit 1; }
rm -rf "$work"
echo "test_tools: all pass"
