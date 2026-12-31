#!/bin/sh
# Integration test suite for CLI tools under tools/ (runs without Godot or map data; needs .tools/env).
# Covers validate.sh, gate.sh, ride_compare.py, merge_check.sh, pipeline.sh, count_courses.py,
# check_copies.py, v3_compare.py and the pipeline's building_id.py and 57_street_sites.py using synthetic fixtures and
# a stub Godot binary.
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
baseline() { sed -n "s/^baseline_$1=//p" tools/validate.sh; }
silent() { ! grep -q -- "$2" "$1"; }

check "PR check selection" python3 -I tools/test_change_gate.py

# --- tools/validate.sh, against a Godot that passes unless its script's name is in STUB_FAIL
stub=$work/godot
cat >"$stub" <<EOF
#!/bin/sh
echo "\$*" >>"$work/calls"
[ "\$1" != --version ] || { echo stub; exit 0; }
case "\$*" in *"\${STUB_FAIL:-no such script}"*) echo failing; exit 1 ;; esac
case "\$*" in *test_runs*)
	echo start >>"$work/rode"; i=0
	meet=\${STUB_MEET:-0}
	case "\$*" in *resorts*) ;; *) meet=\${STUB_CITY_MEET:-\$meet} ;; esac
	while [ \$i -lt 60 ] && [ "\$(grep -c start "$work/rode")" -lt "\$meet" ]; do sleep 0.5; i=\$((i + 1)); done
	echo end >>"$work/rode"; i=0; while [ \$i -lt 200 ]; do echo " PASS "; i=\$((i + 1)); done; echo "200 runs, 200 pass" ;; esac
EOF
chmod +x "$stub"

gate() { # gate <out> <args...> -> its exit code in $rc
	out=$1
	shift
	rc=0
	GODOT_SLOTS=0 RIDE_THREADS=0 GODOT=$stub tools/validate.sh "$@" >"$work/$out" 2>&1 || rc=$?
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

# The ride steps ride side by side (task G10): of two, each waits (up to 30 s) until the other has started, and each still
# reports its own result at its own place. RIDE_JOBS=1 rides them one after another.
rode() { tr '\n' ' ' <"$work/rode"; }
: >"$work/calls"
: >"$work/rode"
RIDE_JOBS=8 STUB_MEET=2 gate rides --only city_runs_ski,runs_baker_ski
check "two ride steps pass together" test "$rc" -eq 0
check "two ride steps ride at once ($(rode))" test "$(rode)" = 'start start end end '
check "each ride step reports its own count" says "$work/rides" "200/200 ride (baseline $(baseline baker))"
check "the city's ride step reports in its place" says "$work/rides" '==> city_runs_ski'
check "no other step rides" sh -c "! grep -q 'snowboard' '$work/calls'"
: >"$work/rode"
RIDE_JOBS=1 gate serial --only city_runs_ski,runs_baker_ski
check "RIDE_JOBS=1 rides them one after another ($(rode))" test "$(rode)" = 'start end start end '
# Hold Seattle until all three resorts have started. They must share the other slot, one after another.
: >"$work/rode"
RIDE_JOBS=2 STUB_MEET=2 STUB_CITY_MEET=4 gate refill --only city_runs_ski,runs_baker_ski,runs_stevens_ski,runs_crystal_ski
check "rides refill a free slot" test "$rc" -eq 0
check "one slot turns over twice while Seattle rides ($(rode))" test "$(rode)" = 'start start end start end start end end '
check "the longest rides go first" says "$work/refill" '2 at once: city_runs_ski runs_crystal_ski runs_stevens_ski runs_baker_ski '
STUB_FAIL=resorts/stevens gate ridefail --keep-going --only runs_baker_ski,runs_stevens_ski,runs_crystal_ski
check "a ride step that fails exits 1" test "$rc" -eq 1
check "a ride step that fails is named" says "$work/ridefail" 'FAILED: runs_stevens_ski'
check "the ride steps beside it still pass" says "$work/ridefail" "200/200 ride (baseline $(baseline crystal))"
: >"$work/calls"
gate ridefrom --from runs_crystal_snowboard
check "--from starts no ride step before it" sh -c "! grep -q 'resorts/baker' '$work/calls' && grep -q 'resorts/crystal' '$work/calls'"

# --- tools/gate.sh: the same steps side by side, against a Godot that logs when each script starts and ends. Every script
# waits (up to 30 s) until STUB_MEET of them have started, so "side by side" is proved by the order and not by a clock.
sh tools/gate.sh --plan >"$work/plan"
cut -d' ' -f1 "$work/plan" | tr ',' '\n' | sort >"$work/planned"
sort "$work/list" >"$work/listed"
check "the gate plans every step of validate.sh, once" cmp "$work/planned" "$work/listed"
beside=$work/beside
cat >"$beside" <<EOF
#!/bin/sh
[ "\$1" != --version ] || { echo stub; exit 0; }
n="\$*"; n=\${n#*tools/test_}; n=\${n%%.gd*}
echo "+ \$n" >>"$work/turns"; i=0
while [ \$i -lt 60 ] && [ "\$(grep -c '^+' "$work/turns")" -lt "\${STUB_MEET:-0}" ]; do sleep 0.5; i=\$((i + 1)); done
echo "- \$n" >>"$work/turns"
[ "\$n" != "\${STUB_FAIL:-none}" ]
EOF
chmod +x "$beside"
side() { # side <out> <args...> -> its exit code in $rc, and the starts and ends in $work/turns
	out=$1
	shift
	rc=0
	: >"$work/turns"
	GODOT_SLOTS=0 GODOT=$beside GATE_JOBS=3 GATE_POLL_S=0.2 sh tools/gate.sh "$@" >"$work/$out" 2>&1 || rc=$?
}
most() { awk '/^\+/ { if (++n > m) m = n } /^-/ { n-- } END { print m }' "$work/turns"; }
GATE_FREE_MB=11000 STUB_MEET=2 STUB_FAIL=heli side side --only web,heli,grinds,walker
check "11 GB holds two Seattles at once, and three slots don't make it three ($(most))" test "$(most)" -eq 2
check "a step that times a budget rides after the rest, alone" test "$(tail -2 "$work/turns" | tr '\n' ' ')" = '+ web - web '
check "a failed step fails the gate" test "$rc" -eq 1
check "it is named, and only it" says "$work/side" '^gate: FAILED: heli, in'
GATE_FREE_MB=1000 side tight --only grinds,walker
check "with no room for one, they still run, one at a time ($(most))" test "$(most)" -eq 1
check "a gate that passes says how many steps ran" says "$work/tight" '^gate: ok (2 steps), in'
side unknown --skip phsyics
check "a step to skip that doesn't exist exits 2" test "$rc" -eq 2

check "ride, trace and order job limits" sh tools/test_ride_jobs.sh

# --- tools/headless.sh: a ride starts with its workers capped, and the cap is gone for whoever starts the game next
mkdir "$work/game" "$work/tools"
git init -q "$work"  # its own slots, so the tests never wait for a real ride
cp tools/headless.sh "$work/tools/"
printf '#!/bin/sh\nif [ -f game/override.cfg ]; then cat game/override.cfg; fi\n' >"$work/reads_cfg"
chmod +x "$work/reads_cfg"
RIDE_THREADS= GODOT=$work/reads_cfg "$work/tools/headless.sh" 60 one >"$work/capped"
check "a ride starts on two workers" says "$work/capped" '^worker_pool/max_threads=2$'
for second in 1 2 3 4 5 6 7 8 9 10; do [ -e "$work/game/override.cfg" ] || break; sleep 1; done
check "the cap goes once the ride has started" test ! -e "$work/game/override.cfg"
cp "$work/capped" "$work/game/override.cfg"  # a hard kill left the cap behind
RIDE_THREADS=0 GODOT=$work/reads_cfg "$work/tools/headless.sh" 60 one >"$work/capped"
check "RIDE_THREADS=0 caps nothing" silent "$work/capped" max_threads
echo '; mine' >"$work/game/override.cfg"
RIDE_THREADS=2 GODOT=$work/reads_cfg "$work/tools/headless.sh" 60 one >"$work/capped"
check "somebody's own override.cfg stays as it is" says "$work/capped" '^; mine$'

# --- tools/headless.sh: a machine's Godots share its slots, whichever command starts them
cat >"$work/busy" <<EOF
#!/bin/sh
echo start >>"$work/busy.log"; sleep 2; echo end >>"$work/busy.log"
EOF
chmod +x "$work/busy"
together() { # together <slots>: three at once -> the most that ran side by side, in $most
	: >"$work/busy.log"
	for i in 1 2 3; do GODOT_SLOTS=$1 RIDE_THREADS=0 GODOT=$work/busy "$work/tools/headless.sh" 60 one 2>>"$work/busy.err" & done
	wait
	most=$(awk '/start/ { n++ } /end/ { n-- } n > most { most = n } END { print most }' "$work/busy.log")
}
together 1
check "one slot runs one Godot at a time ($most), and all three run" test "$most $(grep -c end "$work/busy.log")" = "1 3"
check "a Godot that waits says so" says "$work/busy.err" 'waiting for one of this machine'
hangs=$work/hangs
printf '#!/bin/sh\nexec sleep 10\n' >"$hangs"
case $(uname -s) in MINGW* | MSYS*)  # there the alarm stops a Windows program, as Godot is, and not one of Git Bash's own
	hangs=$work/hangs.cmd
	printf '@for /L %%%%i in (1,1,20000000) do @rem\r\n' >"$hangs" ;;  # counts for a while, with no process of its own
esac
chmod +x "$hangs"
mv "$work/game/override.cfg" "$work/"  # so the ride is capped, and the cap's cleanup outlives it
rc=0
GODOT_SLOTS=1 RIDE_THREADS=2 GODOT=$hangs "$work/tools/headless.sh" 1 one 2>/dev/null || rc=$?
check "the timeout still stops it ($rc)" test "$rc" -eq 142 -o "$rc" -eq 14
t0=$(date +%s)
GODOT_SLOTS=1 RIDE_THREADS=0 GODOT=true "$work/tools/headless.sh" 60 one
check "a Godot that was stopped gives its slot back" test "$(($(date +%s) - t0))" -lt 3
rc=0
GODOT_SLOTS=off GODOT=true perl -e 'alarm 5; exec @ARGV' "$work/tools/headless.sh" 60 one 2>/dev/null || rc=$?
check "a GODOT_SLOTS that is no number is refused, not waited on ($rc)" test "$rc" -eq 2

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

# The margins (task I11): a run close to a limit is listed, one past it isn't (its pass or falls say so), a margin that
# shrank by more than half is listed, and a limit that moved is a move even when the ride didn't.
m() { printf '"%s":{"value":%s,"limit":%s,"margin":%s%s}' "$1" "$2" "$3" "$4" "${5:+,\"at_m\":$5}"; }
near="{\"name\":\"Near\",\"pass\":true,\"margins\":{$(m efh_m 2.9 3.0 0.1 812),$(m offset_m 2.0 12.0 10.0 40)}}"
fell="{\"name\":\"Fell\",\"pass\":true,\"margins\":{$(m efh_m 4.0 3.0 -1.0)}}"
printf '[%s,%s,{"name":"Drifts","pass":true,"max_offset_m":6.0,"margins":{%s}},{"name":"Loosened","pass":true,"margins":{%s}}]\n' \
	"$near" "$fell" "$(m offset_m 6.0 12.0 6.0 40)" "$(m stuck_s 1.0 3.0 2.0)" >"$work/margins_a.json"
printf '[%s,%s,{"name":"Drifts","pass":true,"max_offset_m":9.5,"margins":{%s}},{"name":"Loosened","pass":true,"margins":{%s}}]\n' \
	"$near" "$fell" "$(m offset_m 9.5 12.0 2.5 61)" "$(m stuck_s 1.0 4.0 3.0)" >"$work/margins_b.json"
rc=0
python3 -I tools/ride_compare.py "$work/margins_a.json" "$work/margins_b.json" >"$work/cmp" || rc=$?
check "margins that moved exit 1" test "$rc" -eq 1
check "a run within 10 % of a limit is listed" says "$work/cmp" 'within 10 % of a limit: Near, landing 2.90 of 3.0 m EFH at 812 m (0.10 left, 3 %)'
check "a run past a limit isn't listed as close" silent "$work/cmp" 'limit: Fell'
check "a margin that halved is listed" says "$work/cmp" 'margin halved: Drifts, off the line 6.00 -> 9.50 of 12.0 m at 61 m (6.00 -> 2.50 left)'
check "a limit that moved is a move" says "$work/cmp" 'Loosened: stuck limit 3.00 -> 4.00'
python3 -I tools/ride_compare.py --margins "$work/margins_b.json" >"$work/cmp" || check "--margins exits 0" false
check "--margins lists the close runs of one ride" says "$work/cmp" '1 of 4 runs within 10 % of a limit'
check "--margins names each" says "$work/cmp" '^  Near, landing 2.90'
rc=0
python3 -I tools/ride_compare.py --margins "$work/a/city_ski.json" >"$work/cmp" || rc=$?
check "--margins on a file without margins exits 2" test "$rc" -eq 2
mkdir "$work/map"
cp "$work/margins_b.json" "$work/map/ride_test_out.json"
printf '{"courses": []}' >"$work/map/manifest.json"
printf '[{"kind": "kicker"}]' >"$work/map/features.json"
python3 -I tools/ride_compare.py --margins "$work/map" >"$work/cmp" 2>&1 || check "--margins on a map's folder exits 0" false
check "--margins reads a folder's results and skips its other JSON" says "$work/cmp" 'ride_test_out.json: 1 of 4 runs'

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
{ ride_row Target aa 5.0; ride_row Before ff 1.0; echo "done 2 runs"; } >"$order/ski_from_target.trace"
{ ride_row Before ff 1.0; ride_row Target aa 5.0; echo "done 2 runs"; } >"$order/ski_from_before.trace"
python3 -I tools/ride_compare.py --orders "$order" >"$work/ord" || check "orders that ride alike exit 0" false
check "the comparisons are counted" says "$work/ord" '2 of 2 orders'
{ ride_row Before ff 1.0; ride_row Target ab 5.5; echo "done 2 runs"; } >"$order/ski_from_before.trace"
rc=0
python3 -I tools/ride_compare.py --orders "$order" >"$work/ord" || rc=$?
check "an order that parts exits 1" test "$rc" -eq 1
check "it says which run parted, and only that one" says "$work/ord" '1 of 2 orders'
check "it names the run" says "$work/ord" 'ski Target: .* PARTS'
{ ride_row Before ff 1.0; echo "done 1 runs"; } >"$order/ski_from_before.trace"
rc=0
python3 -I tools/ride_compare.py --orders "$order" >"$work/ord" 2>&1 || rc=$?
check "an order that leaves the run out exits 2" test "$rc" -eq 2
mv "$order/ski_from_before.trace" "$work/"
rc=0
python3 -I tools/ride_compare.py --orders "$order" >"$work/ord" 2>&1 || rc=$?
check "a rider with one order, so nothing to compare, exits 2" test "$rc" -eq 2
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
tools/pipeline.sh city --from 57 --dry-run >"$work/p"
check "the street sites are a step of their own, after the scene" test "$(cat "$work/p")" = 'cd pipeline && ../.tools/env/bin/python 57_street_sites.py'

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

# --- tools/check_copies.py: this checkout, then a copy of what it reads with one side changed alone (task I10)
python3 -I tools/check_copies.py >"$work/copies" || check "the pipeline's copies match the game on this checkout" false
copies=$work/copies_tree
mkdir -p "$copies/pipeline" "$copies/game/scripts" "$copies/game/tools" "$copies/game/riders" "$copies/game/shaders"
cp pipeline/51_runs.py pipeline/r40_runs.py pipeline/r41_banked_slalom.py pipeline/secret_library.py pipeline/secret_suzzallo.py \
	pipeline/secret_needle.py pipeline/market.py pipeline/building_id.py pipeline/90_preview.py pipeline/57_street_sites.py \
	"$copies/pipeline/"
cp game/scripts/course.gd game/scripts/rider.gd game/scripts/secrets.gd game/scripts/facade_layout.gd game/scripts/maps.gd game/scripts/street_kits.gd \
	"$copies/game/scripts/"
cp game/shaders/building.gdshader "$copies/game/shaders/"
cp game/tools/test_runs.gd "$copies/game/tools/"
cp game/riders/*.tres "$copies/game/riders/"
python3 -I tools/check_copies.py "$copies" >"$work/copies" || check "a copy of the files reads the same" false
sed 's/^LINE_OVER_M = 1\.0 /LINE_OVER_M = 1.2 /' pipeline/r40_runs.py >"$copies/pipeline/r40_runs.py"
rc=0
python3 -I tools/check_copies.py "$copies" >"$work/copies" || rc=$?
check "a Python copy changed alone exits 1" test "$rc" -eq 1
check "it names the copy and the game's number" says "$work/copies" "r40_runs.py's LINE_OVER_M is 1.2 but game/scripts/course.gd's"
cp pipeline/r40_runs.py "$copies/pipeline/"
sed 's/^const EFH_CRASH := 3\.0 /const EFH_CRASH := 3.5 /' game/scripts/rider.gd >"$copies/game/scripts/rider.gd"
sed 's/^skate = 2\.0$/skate = 2.5/' game/riders/snowboard.tres >"$copies/game/riders/snowboard.tres"
rc=0
python3 -I tools/check_copies.py "$copies" >"$work/copies" || rc=$?
check "the game changed alone exits 1" test "$rc" -eq 1
check "it names the game's side" says "$work/copies" "51_runs.py's EFH_CRASH is 3 but game/scripts/rider.gd's EFH_CRASH is 3.5"
check "it reads each riding profile" says "$work/copies" "game/riders/snowboard.tres's skate is 2.5"
check "it leaves the skins out" silent "$work/copies" "_skins.tres"
cp game/scripts/rider.gd "$copies/game/scripts/"
cp game/riders/snowboard.tres "$copies/game/riders/"
sed 's/^const LINE_OVER_M := 1\.0$/const LINE_OVER_M := 1.0 + 0.2/' game/scripts/course.gd >"$copies/game/scripts/course.gd"
rc=0
python3 -I tools/check_copies.py "$copies" >"$work/copies" || rc=$?
check "a game constant turned into an expression exits 1" test "$rc" -eq 1
check "it reads as no number" says "$work/copies" "course.gd has no number LINE_OVER_M"
cp game/scripts/course.gd "$copies/game/scripts/"
sed 's/^const float BRICK_BAY_M = 3\.9;/const float BRICK_BAY_M = 4.2;/' game/shaders/building.gdshader >"$copies/game/shaders/building.gdshader"
sed 's/"house": 2,/"house": 5,/' pipeline/building_id.py >"$copies/pipeline/building_id.py"
rc=0
python3 -I tools/check_copies.py "$copies" >"$work/copies" || rc=$?
check "a shader and a class code changed alone exit 1" test "$rc" -eq 1
check "it names the shader's number" says "$work/copies" "building.gdshader's BRICK_BAY_M is 4.2 but game/scripts/facade_layout.gd's BRICK_BAY_M is 3.9"
check "it names the class code" says "$work/copies" "building_id.py's CLASS_CODES.house is 5 but"
check "it names nothing else" says "$work/copies" "^check_copies: 2 of the copies"

# --- tools/tick.sh gate: due when code or data moved since the last whole gate, and not for a task file
night=$work/night
mkdir -p "$night/tools" "$night/tasks" "$night/game/assets" "$night/game/terrain_data" "$night/game/resorts" "$night/game/.godot/imported"
touch "$night/game/manifest.json" "$night/game/seattle.tscn"
cp tools/tick.sh tools/gate.sh "$night/tools/"
cat >"$night/tools/validate.sh" <<'EOF'
if [ "$1" = --list ]; then printf 'one\ntwo\n'; exit 0; fi
[ "$3" != "${FAIL_STEP:-}" ]
EOF
echo a >"$night/game/rider.gd"
echo a >"$night/game/assets/pier.glb"
in_night() { git -C "$night" -c user.name=t -c user.email=t@example.com "$@"; }
in_night init -q --template=
in_night add tools game/rider.gd
in_night commit -qm one
tick_gate() { rc=0; sh "$night/tools/tick.sh" gate >"$work/tick_gate" 2>&1 || rc=$?; }
in_night worktree add -q -b night-test "$work/worker"
night_gate() {
	rc=0
	GATE_FREE_MB=12000 GATE_POLL_S=0.1 sh "$work/worker/tools/gate.sh" "$@" >"$work/night_gate" 2>&1 || rc=$?
}
tick_gate
check "a gate is due with none on record" test "$rc" -eq 0
touch -t 202601010000 "$night/game/assets/pier.glb"
night_gate --plan
check "planning leaves no record" test ! -e "$night/.git/last-full-gate"
night_gate --only one
check "a selected step passes" test "$rc" -eq 0
check "selected steps leave no record" test ! -e "$night/.git/last-full-gate"
night_gate --skip two
check "skipping a step leaves no record" test ! -e "$night/.git/last-full-gate"
night_gate
check "the full gate passes in the worker" test "$rc" -eq 0
tick_gate
check "no gate on the same code and data" test "$rc" -eq 1
check "the dispatcher sees the worker's success" says "$work/tick_gate" 'ended ok'
echo note >"$night/tasks/T1.md"
in_night add tasks
in_night commit -qm two
tick_gate
check "a task file alone makes no gate due" test "$rc" -eq 1
echo "$(in_night rev-parse HEAD) $(($(date +%s) - 700000)) ok" >"$night/.git/last-full-gate"
tick_gate
check "a gate is due after a week" test "$rc" -eq 0
FAIL_STEP=two night_gate
check "a failed step still fails the gate" test "$rc" -eq 1
tick_gate
check "the dispatcher sees a completed failure" says "$work/tick_gate" 'ended FAILED: two'
night_gate --only one
tick_gate
check "a partial pass preserves the failure" says "$work/tick_gate" 'ended FAILED: two'
in_night worktree remove "$work/worker"
touch -t 203001010000 "$night/game/assets/pier.glb"
tick_gate
check "rebuilt data makes a gate due" says "$work/tick_gate" 'game/assets/pier.glb was built since'
touch -t 202601010000 "$night/game/assets/pier.glb"
echo b >"$night/game/rider.gd"
in_night commit -qam three
tick_gate
check "changed code makes a gate due" says "$work/tick_gate" 'game/rider.gd changed since'
echo broken >"$night/.git/last-full-gate"
tick_gate
check "a damaged record makes a gate due" test "$rc" -eq 0

# --- tools/v3_compare.py (task V9): saved-pass fixtures for the parser and the comparison, and the whole command line
# against a stub Godot that prints what game/v3/descent.gd prints (a timeout, a script error, a short recording)
python3 -I tools/test_v3_compare.py >"$work/v3_compare" 2>&1 || { cat "$work/v3_compare" >&2; check "v3_compare's tests pass" false; }

# --- pipeline/building_id.py (task V5): tiers, parts, nested outlines, reordered rows, the range guard and the UV encoding,
# on fixtures. It needs the pipeline's numpy and geopandas, so it runs in the conda environment, as the gate's returnkit does.
.tools/env/bin/python -I pipeline/test_building_id.py >"$work/building_id" 2>&1 || { cat "$work/building_id" >&2; check "building_id's tests pass" false; }

# --- pipeline/57_street_sites.py (task V14): made-up streets, buildings and roofs, one fixture for each rule
.tools/env/bin/python -I pipeline/test_street_sites.py >"$work/street_sites" 2>&1 || { cat "$work/street_sites" >&2; check "the street sites' tests pass" false; }

[ "$failed" -eq 0 ] || { echo "test_tools: failed; files in $work" >&2; exit 1; }
rm -rf "$work"
echo "test_tools: all pass"
