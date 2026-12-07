extends CharacterBody3D
## A skier, snowboarder, splitboarder or snowskater on the map's snow, terrain, decks and roofs.
##
## The body is here: its mass, how it jumps, spins, flips, lands, falls and gets up. What it stands
## on is a `profile` (scripts/rider_profile.gd; riders/ski.tres, snowboard.tres, splitboard.tres, snowskate.tres): the
## plank's friction, drag areas, edge grip, turn rates, push, planing and stance. A board rides
## sideways: its heelside and toeside edges grip differently, a landing come down backwards leaves
## it riding switch (the chest towards the other edge) at no cost, and its spins are named
## frontside or backside by which way the chest leads. A snowskate rides the same way with no
## bindings: its deck turns under the rider in the air (kickflip, heelflip, shove-it), and a landing
## needs the deck caught base down and under the feet, within CATCH_TOL_DEG. Its edges hold only
## `edge_hold` of the load, so a steep side slope or a hard turn slides it out (`slides`).
##
## Ski physics, kept to a few terms that can be tuned one at a time:
##   - gravity along the slope, gliding friction (waxed ski on packed snow) and air drag, which
##     is lower in a tuck;
##   - the edges take out sideways speed; a clean carve hands most of its energy back as speed
##     along the skis, so a turn costs little (and never adds speed), while skidding sideways or
##     braking costs a lot;
##   - a set edge holds the skis against the pull of the slope across them, so a skier stands
##     still across a steep slope, and only a braking skid lets them slip down it;
##   - pushing (skating) when slow, so near-level stretches can be crossed, and with the skis
##     pointing up a rise, stepping up it (herringbone or side-step) at walking pace;
##   - a jump charged while the button is held, capped to the pop a skier gets off a lip when
##     riding up one; in the air, spins, flips and grabs;
##   - every landing is measured: its equivalent fall height (EFH), v⊥²/2g with v⊥ the speed into
##     the snow (McNeil, Hubbard and Swedberg 2012), and how far the skis are off the direction of
##     travel and the body off the slope's normal. Within LAND_TOL_DEG of both (or of travel
##     backwards, switch: the skis are brought round) and up to EFH_CLEAN it is clean; up to
##     EFH_CRASH it is hard, a skid through the impact; past either it is a crash, and so is a wall
##     met faster than WALL_CRASH_V. Caught on the edge of a wall it has just gone over, it stumbles and
##     stays up, at a cost (see _on_wall_edge()). A crashed rider is down: it slides on its clothes, gets its
##     edges in, and gets up once it has stopped;
##   - water (the Sound, the lakes, Colman Pool) carries the skis while they plane on it, as in a
##     spring pond skim: planing lift goes with speed squared times the trim angle, so the trim
##     rises as the skis slow, and below the profile's v_plane the trim they would need stalls them and the
##     rider sinks. Planing costs the lift tilted back by the trim, g tan(trim), and skin friction
##     on the wetted skis; there is no pushing off water;
##   - a wall ridden while wall_ride is held (see _can_ride_wall()): met at a shallow angle, the share
##     `carve` of the energy of the speed into it turns up the wall. Nothing then presses the plank to
##     a plain wall, so gravity and drag alone act and the rider flies along it, kicks off it, or
##     comes down onto the snow, where the landing is measured like any other;
##   - a rail or ledge met within GRIND_ALIGN_DEG of its line locks the rider onto it: it slides under
##     gravity along the line, the plank's friction on steel or concrete (rider_profile.gd) and air
##     drag. Steer leans against the wobble; a lean past GRIND_FALL, or too little speed, drops it off
##     the side on its feet. The end of the line, or a jump, sends it off with its speed;
##   - skins (see _skin()): skis and a splitboard can change over (change_over()) to a walk uphill at
##     Munter's touring pace, on the same plank with `ride_path` set in its profile. The nap slides
##     forward and grips back, so the plank stands still pointing up a slope until it slips past
##     skin_hold_deg. Changing over stops the rider and brings the plank across the fall line, so it
##     stands on its edges when the next profile takes over: the speed carries through unchanged.
##   - a web to a building while web is held (scripts/web.gd): a rope that does no work, so a pendulum
##     under gravity and air drag; on the snow it only pulls. Let go, it flies and lands like any other air.
## Each physics frame the rider reads steer, tuck, brake, jump and web, and in the air spin, flip and
## grab. A driver sets them first through drive(rider, delta): the keys and pad (ride.gd) or the
## autopilot (autopilot.gd). Each landing is reported by `landed`, each crash by `crashed`.

## A landing after more than LAND_AIR_S in the air: {t, pos, air_s, efh (m), v_perp (m/s into the
## snow), speed (m/s along it, after the landing), result ("clean", "hard", "stumble" or "crash"), why ("",
## "tilted", "sideways", "deck", "efh" or, for a stumble, "edge"), tilt_deg, yaw_deg, switch, spin_deg (+ right), flip_deg
## (+ forward), deck_roll_deg (+ kickflip), deck_yaw_deg (+ shove-it), deck_off_deg (how far the deck
## is from being caught), grabs [{name, s}], tricks [names]}. Also kept in `landings` since place().
signal landed(landing: Dictionary)
## A crash: {t, pos, why ("tilted", "sideways", "deck", "efh", "wall" or "knock"), and efh, or into
## (m/s into the wall) and collider, or by (who knocked it down)}. Also kept in `crashes` since place().
signal crashed(crash: Dictionary)
## A wall ride, as it ends: {t, s, name, side (+ the wall on the right), speed (m/s as it met the wall),
## into (m/s into it), distance_m (along it), height_m (gained on it), collider, spot_ids (each street spot it rode,
## in the order it met them: spots.gd's spot_id, as a grind's spot_id), why ("floor", "top", "end", "let go", "kick",
## "crash" or "knock")}. Also kept in `wall_rides` since place().
signal wall_rode(ride: Dictionary)

## A grind ended: {t, pos, spot_id, kind, spot_name, length_m, s, v_in, v_out (m/s), end ("end",
## "corner", "jump", "balance", "slow", "blocked" or "knock")}. Also kept in `grinds` since place().
signal grinded(grind: Dictionary)

## A manual held at least MANUAL_MIN_S, when it ends: {t, pos, s, name ("Manual" or "Nose manual"),
## lost (a bump knocked it down)}. Also kept in `manuals` since place().
signal manualled(manual: Dictionary)

## A web let go: {t, pos, s, length_m, top_v, v_out (m/s), anchor, what}. Also kept in `swings` since place().
signal swung(swing: Dictionary)

const RiderProfile = preload("res://scripts/rider_profile.gd")
const RiderFigure = preload("res://scripts/rider_figure.gd")
const Web = preload("res://scripts/web.gd")

## What the rider is doing (mode()): riding the snow, in the air, on a wall, on a rail or ledge, down after a crash, sunk,
## changing over, on skins, or on a web.
enum Mode { SNOW, AIR, WALL, GRIND, DOWN, SUNK, CHANGING, SKINS, ROPE }
## The skins (task I8): riding, changing over onto skins, on skins, changing back. change_over() begins a change-over and
## _finish_change() ends it on the other plank; an assignment to `profile` ends one on purpose, on the plank it names.
enum Tour { RIDING, TO_SKINS, SKINS, TO_RIDING }

const G := 9.81
const MASS := 80.0          # kg, with kit
const RHO := 1.25           # kg/m³, air
const TURN_V := 30.0        # m/s, the speed the profile's turn_fast applies at
const WALK_V := 1.0         # m/s, stepping up a rise ...
const CLIMB_V := 0.4        # ... gaining at most this much height a second
const JUMP_MIN := 3.0       # m/s off the snow, tapped ...
const JUMP_MAX := 7.0       # ... and fully charged
const CHARGE_S := 0.6
const AIR_TURN := 4.0       # rad/s the skis turn in the air on the steer input
const SPIN_RATE := 3.0 * PI # rad/s (540°/s) on the spin input: a 1080 in 2 s of air
const FLIP_RATE := 2.0 * PI # rad/s (360°/s) on the flip input
const SPOT_RATE := 8.0      # 1/s, how fast the body lines up with the snow under it in the air
const GRAB_MIN_S := 0.2     # s a grab is held to count
const LAND_TOL_DEG := 30.0  # skis off the travel, or body off the slope's normal, for a landing
const LAND_AIR_S := 0.15    # s in the air a touchdown takes to count as a landing (the autopilot's lips read it too)
const EFH_CLEAN := 1.5      # m, the most absorbed with control (McNeil et al. 2012; US TPC)
const EFH_CRASH := 3.0      # m, "probably still too large" (McNeil et al.); a trauma call (Moore)
const POP_LIP := 1.2        # m/s, the most pop off a takeoff McNeil et al. measured
const LIP_SIN := 0.1        # riding up the snow steeper than this (6°) at over the profile's skate_max is a lip
const SNAP_OFF := 0.14      # rad (8°, autopilot.gd's LIP_STEEPENS) off a feature's snow past which the rider leaves it
const WALL_CRASH_V := 7.67  # m/s into a wall: met like a landing, the speed of a fall from EFH_CRASH
const MU_FALL := 0.3        # a body sliding on its ski clothes (0.19-0.48, Nachbauer et al. 2016)
const TUMBLE_S := 0.5       # s on the clothes on the snow before the skis come round and the edges dig in; falling to it doesn't count (the owner, 2026-11-06)
const GETUP_V := 1.0        # m/s, slow enough to get up ...
const GETUP_S := 0.8        # ... after this long
const SLIDE_MAX_S := 2.0    # s down on the snow at most, stopped or not; falling to it doesn't count (the owner, 2026-11-06)
const WALL_NORMAL_Y := 0.5  # a contact with a normal flatter than this is a wall
const IMPACT_MS := 2.0      # speed lost against a wall that counts as a hit
const FLOOR_SNAP := 0.6     # m, how far under it the rider keeps to the snow
const STEP_UP := 0.5        # m, the highest ledge ridden up without a jump
const RADIUS := 0.3         # m, of the body's capsule
const SNOW_BALL := 0.01     # m, the ball dropped to find the snow past a corner: catches a corner only that close to it
const WALL_RIDE_V := 5.6    # m/s, the least a wall is ridden at: 20 km/h (docs/STREET_SPOT_REFERENCE.md)
const WALL_RIDE_H := 2.0    # m of wall over the soles to ride, "a wall of 2 m or more" (the same)
const WALL_RIDE_DEG := 45.0 # most the travel may be off the wall; steeper, it is met head on
const WALL_RIDE_NY := 0.26  # a normal with less height than this (within 15° of level) can be ridden
const WALL_PRESS := 1.0     # m/s into the wall each frame, to keep the contact; it does no work
const WALL_RIDE_INTO := 1.5 # m/s into the wall, the least to ride it: a brush along it (7° at 12 m/s) is not
const WALL_RIDE_MIN_S := LAND_AIR_S # s on the wall to count as a ride, as for a landing's air
const WALL_FOLLOW := 0.25   # m, the furthest a wall that bends away is followed in a frame
const WALL_EDGE_M := 0.5    # m off the height it left a wall's top at, for a touchdown on that wall's edge
const STUMBLE_KEEP := 0.7   # share of the speed kept through a stumble on a wall's edge; a choice
const WATER_LAYER := 4      # collision layer of water surfaces (tools/build_scene.gd)
const FEATURE_LAYER := 16   # collision layer of built features (scripts/features.gd)
const TAKEOFFS := ["kicker", "jump", "big air"]  # the feature types with a lip
const RHO_WATER := 1025.0   # kg/m³; Colman Pool is filled from the Sound
const SINK_DAMP := 4.0      # 1/s, how fast the water stops a sunk rider
const SPOT_LAYER := 8       # collision layer of street spots (scripts/spots.gd)
const GRIND_ALIGN_DEG := 30.0  # travel and plank off a rail's line for the lock (the task; LAND_TOL_DEG)
const GRIND_TOUCH := 0.03   # m past the capsule that counts as touching: move_and_slide stops safe_margin (0.02 m) short
const GRIND_REACH := 0.55   # m in plan from the line of a spot it touches: the 0.3 m body and half a ledge
const GRIND_ABOVE := 0.35   # m the soles may be over the line to land on it, and ...
const GRIND_BELOW := 1.1    # ... under it to ride into it: spots.gd's 0.9 m rail and some margin
const GRIND_SINK := 0.15    # m the soles may already be through the top
const GRIND_MIN_LOCK := 2.0 # m/s of travel in plan to lock on
const GRIND_MIN_V := 1.0    # m/s under which the plank stops sliding and the rider steps off
const GRIND_MIN_LEDGE := 0.2  # m over the ground; a retaining wall's 5 cm coping is the ground
const GRIND_CLOSING := 0.3  # m/s towards the line that counts as riding into its side
## The balance, choices tuned for play rather than measurements: lean' = DIVERGE lean + wobble +
## LEAN_RATE steer. Full steer outruns the divergence up to LEAN_RATE / DIVERGE (48°) on a still rail,
## and up to 26° against the wobble at its peak of 1.5 GRIND_WOBBLE; GRIND_FALL is 35°.
const GRIND_DIVERGE := 1.2  # 1/s
const GRIND_LEAN_RATE := 1.0  # rad/s at full steer
const GRIND_WOBBLE := 0.3   # rad/s, the rail's chatter
const GRIND_FALL := 0.61    # rad
const GRIND_KINK_LEAN := 0.5  # rad of lean per rad the travel is turned, on the lock and at a bend
const GRIND_FALL_KICK := 2.0  # m/s off the side when it falls, clear of the rail
const GRIND_SKIP_S := 1.0   # s the rail it fell off is not locked again
const GRIND_HOP_S := 0.25   # s after a jump off it
const FLICK_RATE := 5.0 * PI  # rad/s (900°/s) a flicked deck turns: a kickflip in 0.4 s; a choice
const CATCH_TOL_DEG := 20.0 # deck off base down, or off under the feet, for a landing (task D3)
const MANUAL_V := 2.0       # m/s, the slowest a manual holds at
const MANUAL_MIN_S := 0.5   # s held to count as a manual
const MANUAL_LOST_DEG := 15.0  # the snow's change of angle under a manual that knocks it down
const MANUAL_MU := 0.05     # added by the tail or nose dragging in the snow; a choice
const SLIDE_MIN_S := 0.3    # s the edge has let go for to count as sliding out
const SLIDE_GAP_S := 0.2    # s it may catch for within one slide
const SAFE_MARGIN := 0.02   # m, the body's safe margin riding
# ... and on skins. A walk moves 0.004 m a frame. Inside 0.02 m, at a crease between two cells of the
# ground, the recovery and the snap outrun that, and the rider stands vibrating (ride review of D2).
const WALK_MARGIN := 0.002
const SKIN_STEP_M := 0.06   # m ahead a walk on skins looks for a ledge to step up
const CHANGE_V := 2.0       # m/s, the most a rider can stop from to change over; a choice
const CHANGE_TURN := 1.0    # rad/s the plank comes round across the fall line, changing over: within a skis' change_s

## What it stands on: skis unless set otherwise. Setting it rebuilds the figure and puts a board back
## in its regular stance; the physics reads it every frame. It also ends a change-over under way, with all of it
## (_settle_tour()): the rider stands on the plank set, riding it or on its skins, and the HUD's line goes by that.
var profile: Resource = preload("res://riders/ski.tres"):
	set(p):
		profile = p
		riding_switch = false
		_settle_tour()
		safe_margin = WALK_MARGIN if p.on_skins() else SAFE_MARGIN
		_deck_rest_yaw = 0.0
		if figure:
			var was := figure
			remove_child(was)
			was.queue_free()
			_add_figure()
			figure.carry_from(was)
## A board ridden tail first after a switch landing: the chest faces the other edge, so the heelside
## and toeside swap and a spin's frontside and backside with them. Skis never are.
var riding_switch := false

## Input, set by the driver each physics frame: steer -1 (left) .. 1 (right); tuck (skate when
## slow, step up a rise); brake; jump held (charging), released to jump.
var steer := 0.0
var tuck := false
var brake := false
var jump := false
## In the air: spin -1 (left) .. 1 (right); flip -1 (back) .. 1 (forward); grab held (with tuck
## the tips, with brake the tails, else a safety grab). What a driver sets for these and the deck's two
## goes through _gate_tricks() first.
var spin := 0.0
var flip := 0.0
var grab := false
## Hold to ride a wall the rider meets; let go to drop off it. A jump released on the wall kicks off it.
var wall_ride := false
## On a deck with no bindings (profile.deck_free), each pressed once per flick, in the air: deck_flip
## +1 a kickflip, -1 a heelflip; deck_shove in half turns, 1 a pop shove-it, 2 a 360 shove-it (+ the
## way a regular rider's back leads). Together they make the rest: 1 and 2 is a 360 flip. On the
## snow, grab held above MANUAL_V is a manual, on the nose with tuck.
var deck_flip := 0
var deck_shove := 0
## m/s² of boost along the plank while tucked on the snow, set by the game each frame (scoring.gd).
var boost := 0.0
## Hold to shoot a web and stay on it; let go to fly off it (scripts/web.gd).
var web := false
## The web it is on, or null; the seconds to its next shot after a miss; the webs since place().
var rope: RefCounted = null
var web_wait := 0.0
var swings: Array = []
## The web key held through a release it didn't make (web.gd): dead until it is let go (_gate_web()).
var _web_dead := false

var driver: Object = null
## What the player sees (rider_figure.gd), handed a pose each physics frame.
var figure: RiderFigure
## Horizontal unit vector the skis point along.
var heading := Vector3.FORWARD
var ground_normal := Vector3.UP
var on_snow := false
## Planing on water (on_snow too: it is the floor), or sunk through it until place().
var on_water := false
var sunk := false
## Seconds since the skis left the snow (0 on the snow).
var air_s := 0.0
var charge := 0.0
## Physics seconds since place().
var clock := 0.0
## Wall hits since place(): {t, loss (m/s), into (m/s into the wall), pos, normal, collider}.
var impacts: Array = []
## Down after a crash, until it gets up; seconds since the crash.
var fallen := false
var fall_s := 0.0
## Of fall_s, the seconds in the air: the tumble (TUMBLE_S) and the get-up's cap (SLIDE_MAX_S) count the rest, the time on the snow.
var _fall_air_s := 0.0
## Landings and crashes since place() (see the signals).
var landings: Array = []
var crashes: Array = []
## On a wall (not on_snow: it counts as air, and the landing after it is measured), that wall's normal,
## and the rides since place() (see the signal).
var wall_riding := false
var wall_normal := Vector3.ZERO
var wall_rides: Array = []

## On a rail or ledge's line (not on_snow, not in the air). The lean (rad, + right) the steer holds
## against; the metres slid and the speed along the line. Grinds since place() (see the signal).
var grinding := false
var grind_lean := 0.0
var grind_m := 0.0
var grind_v := 0.0
var grinds: Array = []
## Manuals, and each time the edge let go of the snow for SLIDE_MIN_S since place(): {t, pos, s,
## pitch_deg (the steepest snow it slid on), side_deg (the most of that across the plank), turn
## (a turn took the edge, not the slope)}.
var manuals: Array = []
var slides: Array = []

## This air's rotation (rad, + right and + forward), its grabs [{name, s}], and the snow's normal
## the body lines up with when it isn't flipping.
var _air_yaw := 0.0
var _air_pitch := 0.0
var _air_chest := 0         # which edge the chest faced at takeoff (+ right, - left, 0 skis) ...
var _air_switch := false    # ... and whether it took off riding switch, for the tricks' names
var _grabs: Array = []
var _grabbing := false
var _spot_up := Vector3.UP
var _touch_v := Vector3.ZERO  # the velocity at the touchdown ...
var _touch_vn := 0.0        # ... and its part into the snow (m/s)
var _down_s := 0.0
var _was_jump := false
var _launched := false
var _let_go := false        # past a corner with no snow beyond it: the frame moves as a flight's (task I13)
var _figure_pose := RiderFigure.Pose.new()
var _ride: Dictionary = {}  # the wall ride under way
var _topped := false        # gone over a wall's top, and not down yet ...
var _top_y := 0.0           # ... from this height
var _ride_y := 0.0          # the height it started from
var _grind_line := PackedVector3Array()  # the piece being slid, in the direction of travel
var _grind_i := 0           # the segment the rider is on
var _grind_body: Node = null
var _grind_passed: Array = []  # other rails standing on this line, passed through
var _grind_v_in := 0.0
var _grind_s := 0.0
var _grind_phase := 0.0
var _left_grind := false    # is_on_floor() still reads the frame before the lock
var _skip_body: Node = null  # the spot just left ...
var _skip_until := 0.0      # ... and the clock it can be locked again at
static var _grind_touch: CapsuleShape3D  # the body and GRIND_TOUCH, to find what it touches
static var _snow_ball: SphereShape3D  # SNOW_BALL, dropped to find the snow ahead (_snow_in_reach())
var _deck_roll := 0.0       # this air's turn of the deck about its long axis (rad, + kickflip) ...
var _deck_yaw := 0.0        # ... and under the feet (rad, + the way of a backside shove-it) ...
var _deck_roll_to := 0.0    # ... and where the flicks so far take them
var _deck_yaw_to := 0.0
var _deck_rest_yaw := 0.0   # the figure's deck, tail first after an odd shove-it (rad)
var _was_flip := 0
var _was_shove := 0
var _popped := false        # this air began with a jump: on a deck, an ollie
var _manual := false        # riding a manual: since when (clock), on which end, and the snow then
var _manual_t := 0.0
var _manual_nose := false
var _manual_n := Vector3.UP
var _manual_out := false    # one ended with the grab held: no new one until it is let go
var _slip_s := 0.0          # how long the edge has been letting go, and since when it last held
var _slip_gap := 0.0
var _slip_t := 0.0          # the clock _track_slide() last ran at
var _slide: Dictionary = {}
var tour := Tour.RIDING     # on skins or not, or changing over: read it, and change it through change_over() or `profile`
var _change_left := 0.0     # s left changing over, and the profile it ends on
var _change_to: Resource = null
var _ride_profile: Resource = null  # what the skins went on over: a free-ride's is a copy with its own push
var _walk_v := 0.0          # m/s the skier's stride has built up to on skins
var _tuck_wait := false     # W held through a change-over back to riding: it counts once let go
## m of height the step-up may gain before only skins climb on (task D4): INF, the default, is no budget, which every run,
## event and test_runs.gd's ride has. A free-ride sets ride.gd's STEP_UP_M through ride.tour_allowed. place() keeps it.
var climb_budget := INF
## What is left of it: what the rider gains climbing at walking pace or slower spends it, and riding down gives it back,
## metre for metre, up to climb_budget (_count_climb()). place() keeps it too, so a put-back doesn't rest the legs.
var climb_left := INF
var _real_drop := false     # placed to fall for real: its first tick marks what's down, then trick keys count ...
var _come_down := false     # ... as they do once the snow is met since place(), or a web taken (_gate_tricks()) ...
var _held_tricks := {}      # ... but for these, down since before that: {key: the way it's held}, dead until let go


func _ready() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = 1.7
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = 0.85  # the body's origin is at the soles
	add_child(cs)
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = FLOOR_SNAP
	# Otherwise each slide pushes the body off a slope by the safe margin and the snap puts it back
	# straight down: a creep down the fall line of margin × tan(slope) a frame, about 0.6 m/s at 30°,
	# whatever the rider's own velocity.
	floor_stop_on_slope = true
	floor_block_on_wall = false
	floor_constant_speed = false
	max_slides = 6
	safe_margin = WALK_MARGIN if profile.on_skins() else SAFE_MARGIN
	collision_layer = 2
	collision_mask = 1 | WATER_LAYER
	_add_figure()


## What the rider is doing, read from its flags in the order _physics_process() gives them. Down comes first: a fallen
## rider's frame is its slide, which sinking only slows, and it stays down in the water. Sunk, changing over and skins
## take the keys as down does. Then a wall ride and a grind, which take the frame before the snow or the air does, and a
## web, which either of them lets go (web.gd); then the snow or the air. It reads the flags and changes nothing.
func mode() -> Mode:
	if fallen:
		return Mode.DOWN
	if sunk:
		return Mode.SUNK
	if changing_over():
		return Mode.CHANGING
	if tour == Tour.SKINS:
		return Mode.SKINS
	if wall_riding:
		return Mode.WALL
	if grinding:
		return Mode.GRIND
	if rope != null:
		return Mode.ROPE
	return Mode.SNOW if on_snow else Mode.AIR


## Whether it can step out of its bindings (scripts/walker.gd): up on the snow, riding, on skins or held by a web's tow,
## on what it's standing on, and about stopped.
func can_step_out() -> bool:
	return on_snow and not on_water and velocity.length() <= GETUP_V and mode() in [Mode.SNOW, Mode.SKINS, Mode.ROPE]


## Clicked in by the walker: where it stood, on what it stood on, at a standstill, with no air before the snow.
func click_in(pos: Vector3, facing: Vector3) -> void:
	place(pos, facing)
	velocity = Vector3.DOWN  # to meet what's here: place() leaves no floor, and only a slide finds one
	move_and_slide()
	velocity = Vector3.ZERO
	on_snow = is_on_floor()
	if on_snow:
		ground_normal = get_floor_normal()


## Stand still at pos with the skis pointing along facing (horizontal part).
func place(pos: Vector3, facing: Vector3) -> void:
	if profile.on_skins():  # put back anywhere, it rides: it can change over again
		profile = riding_profile()  # which ends a change-over back to riding, as _settle_tour() ends one onto skins
	else:
		_settle_tour()
	_real_drop = false
	_come_down = false
	_held_tricks = {}
	global_position = pos
	heading = Vector3(facing.x, 0.0, facing.z).normalized()
	ground_normal = Vector3.UP
	velocity = Vector3.ZERO
	_touch_v = Vector3.ZERO
	_touch_vn = 0.0
	_launched = false
	_let_go = false
	steer = 0.0
	tuck = false
	boost = 0.0
	brake = false
	jump = false
	spin = 0.0
	flip = 0.0
	grab = false
	wall_ride = false
	web = false
	rope = null
	web_wait = 0.0
	_web_dead = false
	swings.clear()
	wall_riding = false
	wall_normal = Vector3.ZERO
	wall_rides.clear()
	_ride = {}
	_topped = false
	_top_y = 0.0
	_ride_y = 0.0
	charge = 0.0
	_was_jump = false
	air_s = 0.0
	on_snow = false
	on_water = false
	sunk = false
	fallen = false
	fall_s = 0.0
	_fall_air_s = 0.0
	_down_s = 0.0
	riding_switch = false
	collision_mask = 1 | WATER_LAYER
	_unlock_grind()
	_left_grind = false
	_skip_body = null
	_skip_until = 0.0
	grind_m = 0.0
	grind_v = 0.0
	_grind_line = PackedVector3Array()
	_grind_i = 0
	_grind_v_in = 0.0
	_grind_s = 0.0
	_grind_phase = 0.0
	grinds.clear()
	clock = 0.0
	impacts.clear()
	landings.clear()
	crashes.clear()
	manuals.clear()
	slides.clear()
	deck_flip = 0
	deck_shove = 0
	_was_flip = 0
	_was_shove = 0
	_popped = false
	_manual = false
	_manual_t = 0.0
	_manual_nose = false
	_manual_n = Vector3.UP
	_manual_out = false
	_deck_rest_yaw = 0.0
	_slip_s = 0.0
	_slip_gap = 0.0
	_slip_t = 0.0
	_slide = {}
	_start_air(Vector3.UP)
	_deck_rest_yaw = 0.0  # after the air above, which settles a deck still turning
	_forget_contacts()
	figure.reset()
	_pose(1.0)


## Clears what the engine keeps from the last move_and_slide(): is_on_floor() and its normal, which the next
## frame would read for snow it isn't on, the snap that goes with having been on a floor, and the slide's
## collisions. Only another slide clears those, so this is a slide that can touch nothing. Something moving
## under the last floor still carries the body in it, so the position and velocity go back afterwards.
func _forget_contacts() -> void:
	var at := global_position
	var mask := collision_mask
	collision_mask = 0
	move_and_slide()
	collision_mask = mask
	global_position = at
	velocity = Vector3.ZERO


## Placed to fall for real, as out of a heli's door, rather than to come down on the snow it was placed over: an air like any other, in
## which a key pressed counts and can crash it. A key already down as it starts stays dead until let go, as at any start.
func drop_for_real() -> void:
	_real_drop = true


## A start is 0.15 m of air (course.gd's START_OVER_M), too short for any trick, and a flip held through it crashes the rider at
## the gate. So until the rider has come down, what a driver reads for a trick counts for nothing, and a key held across that moment
## stays dead until it is let go: a player presses again. A web taken in the drop is the one real air a start can lead to (README, Tricks, landings and crashes). This
## sits between a driver and the rider: a test that sets these fields by hand, with no driver, flies as it asks.
func _gate_tricks() -> void:
	_come_down = _come_down or on_snow or rope != null
	if _come_down and _held_tricks.is_empty():
		return
	spin = _through_gate("spin", spin)
	flip = _through_gate("flip", flip)
	grab = _through_gate("grab", 1.0 if grab else 0.0) != 0.0
	deck_flip = int(_through_gate("deck_flip", deck_flip))
	deck_shove = int(_through_gate("deck_shove", deck_shove))
	_come_down = _come_down or _real_drop


## What this reading of a trick key counts for. Held the other way (I for K) is a new press; further the same way is the same one.
func _through_gate(key: String, read: float) -> float:
	if read == 0.0:
		_held_tricks.erase(key)
		return 0.0
	if not _come_down:
		_held_tricks[key] = signf(read)
		return 0.0
	if _held_tricks.get(key, 0.0) == signf(read):
		return 0.0
	_held_tricks.erase(key)
	return read


## The web key as whoever holds it set it, before down, sunk, a change-over or skins clear it: let go, it is a fresh
## press next time, with no retry wait left from a miss; held through a release the web made by itself (web.gd), it
## counts for nothing until it is let go. A test that sets `web` by hand goes through this too.
func _gate_web() -> void:
	if not web:
		_web_dead = false
		web_wait = 0.0
	elif _web_dead:
		web = false


func _physics_process(delta: float) -> void:
	clock += delta
	if driver:
		driver.drive(self, delta)
		_gate_tricks()
	_gate_web()
	if _tuck_wait:
		_tuck_wait = tuck
		tuck = false
	if sunk or fallen or changing_over():  # in the water, down or changing over, there is nothing to push or steer
		steer = 0.0
		tuck = false
		brake = false
	if sunk or fallen or changing_over() or profile.on_skins():  # nor, on skins, anything to jump or spin on
		jump = false
		spin = 0.0
		flip = 0.0
		grab = false
		wall_ride = false
		web = false
		deck_flip = 0
		deck_shove = 0
	if fallen:
		fall_s += delta
	if web or rope:
		Web.frame(self, delta)
	if wall_riding and _ride_wall(delta):
		_let_go = false
		_pose(delta)
		return
	if grinding:
		_let_go = false
		_grind(delta)
		_pose(delta)
		return
	_launched = false
	var v := velocity
	if is_on_floor() and not _left_grind:
		v = _on_snow(v, get_floor_normal(), delta)
	else:
		v = _in_air(v, delta)
	if sunk:
		v *= exp(-SINK_DAMP * delta)
	if rope:
		v = rope.pull(self, v, delta)
	velocity = v
	var was_on_snow := on_snow
	var ahead := v * delta
	if profile.on_skins() and ahead.length() > 0.0:  # a walk's frame doesn't reach across the safe margin to a curb
		ahead = ahead.normalized() * maxf(ahead.length(), SKIN_STEP_M)
	if was_on_snow and not _launched and _step_up(ahead):
		_pose(delta)
		return
	_let_go = _lets_go(was_on_snow, delta)
	if _let_go:
		motion_mode = MOTION_MODE_FLOATING
	move_and_slide()
	if _let_go:
		motion_mode = MOTION_MODE_GROUNDED
		# Floating, Godot leaves the velocity as it was: a wall met still takes the speed into it, as the slide does.
		for i in get_slide_collision_count():
			var met := get_slide_collision(i).get_normal()
			if velocity.dot(met) < 0.0:
				velocity -= met * velocity.dot(met)
	if rope:
		rope.hold(self)
	# Godot snaps to the floor only when the velocity points down; going up a slope, the rider
	# would lift off by the safe margin and spend every other frame in the air. Past a kicker's lip
	# the rider flies.
	if was_on_snow and not is_on_floor() and not _launched and not _let_go and _snap_holds(delta):
		apply_floor_snap()
	var wall: KinematicCollision3D = null
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y < WALL_NORMAL_Y:
			wall = get_slide_collision(i)
			break
	if wall and _can_ride_wall(wall, v):
		_start_wall_ride(wall, v)
		_pose(delta)
		return
	if is_on_floor():
		if not was_on_snow:  # touchdown: the speed into the snow, before the slide takes it out
			_touch_v = v
			_touch_vn = maxf(-v.dot(get_floor_normal()), 0.0)
		velocity = _along_floor(v, get_floor_normal(), was_on_snow, wall != null)
	on_water = is_on_floor() and _floor_is_water()
	_left_grind = false
	# Before the wall below: the rail's side or end is one until the rider locks on.
	if not fallen and not sunk and not on_water and not _launched and not profile.on_skins():
		_try_grind(v)
	if wall and not grinding:
		# Met partway through a frame, a wall takes its speed over two frames, so the crash goes by
		# the speed into it as it is met rather than by the speed lost.
		var who := wall.get_collider()
		var into := -v.dot(wall.get_normal())
		if v.length() - velocity.length() > IMPACT_MS:
			impacts.append({"t": clock, "loss": v.length() - velocity.length(), "into": into,
					"pos": global_position, "normal": wall.get_normal(), "collider": collider_name(who)})
		if into > WALL_CRASH_V and not fallen:  # the body takes the hit and drops where it met the wall
			velocity = Vector3(0.0, minf(velocity.y, 0.0), 0.0)
			_crash("wall", {"into": into, "collider": collider_name(who)})
	_pose(delta)


## Whether this contact is a wall to ride: wall_ride held, up and lined up with the travel as for a
## landing, crossing the ground at WALL_RIDE_V or more and no more than WALL_RIDE_DEG off the wall,
## between WALL_RIDE_INTO and WALL_CRASH_V into it, on something built (a StaticBody3D, as web.gd asks of an anchor:
## not a streamed trunk or bough, whose collider is the TreeCollision node, nor the Terrain3D node's ground) that stands
## WALL_RIDE_H over the soles.
func _can_ride_wall(c: KinematicCollision3D, v: Vector3) -> bool:
	var n := c.get_normal()
	if not (wall_ride or rope != null) or fallen or sunk or absf(n.y) >= WALL_RIDE_NY or not c.get_collider() is StaticBody3D:  # a web asks for no key: the swing ends on the wall instead of in it
		return false
	var into := -v.dot(n)
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() < WALL_RIDE_V or into < WALL_RIDE_INTO or into > WALL_CRASH_V or into > flat.length() * sin(deg_to_rad(WALL_RIDE_DEG)):
		return false
	if rad_to_deg(heading.angle_to(flat)) > LAND_TOL_DEG or absf(wrapf(_air_pitch, -PI, PI)) > deg_to_rad(LAND_TOL_DEG):
		return false
	return _wall_ahead(Vector3.UP * WALL_RIDE_H, n)


## Whether a level ray from the body at offset, towards a wall of normal n, meets a wall.
func _wall_ahead(offset: Vector3, n: Vector3) -> bool:
	var from := global_position + offset
	var flat_n := Vector3(n.x, 0.0, n.z).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from - flat_n * (RADIUS + 0.3), 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and absf(hit.normal.y) < WALL_RIDE_NY


## Whether a built wall facing about n stands within RADIUS + 0.3 m behind the rider, looking past what isn't built
## (a trunk, the terrain) as web.gd's rays do.
func _built_behind(n: Vector3) -> bool:
	var flat_n := Vector3(n.x, 0.0, n.z).normalized()
	var skip: Array[RID] = [get_rid()]
	for i in 4:
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position - flat_n * (RADIUS + 0.3), 1, skip)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return false
		if hit.collider is StaticBody3D:
			return absf(hit.normal.y) < WALL_RIDE_NY and hit.normal.dot(n) > cos(deg_to_rad(WALL_RIDE_DEG))
		skip.append(hit.rid)
	return false


## On to the wall: the plank turns up it and the share `carve` of the energy of the speed into it goes
## up the wall, as a carve hands speed back along the skis, so the wall never adds speed. Met falling,
## that speed takes from the fall instead of turning it round. The impact takes mu of the speed into
## it off the rest, like a clean landing.
func _start_wall_ride(c: KinematicCollision3D, v: Vector3) -> void:
	var n := c.get_normal()
	var into := -v.dot(n)
	var along := v + n * into
	var up := (Vector3.UP - n * n.y).normalized()
	var rise := along.dot(up)
	var gained: float = sqrt(rise * rise + profile.carve * into * into) if rise > 0.0 \
			else rise + sqrt(profile.carve) * into
	velocity = _slow(along + up * (gained - rise), profile.mu_glide * into)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	heading = flat.normalized()
	if on_snow:
		_start_air(ground_normal)
	on_snow = false
	on_water = false
	wall_riding = true
	wall_normal = n
	_topped = false
	_left_grind = false  # met the frame after a grind: this frame's end, which the ride returns before
	var side := signf((-n).dot(heading.cross(Vector3.UP)))
	var who := c.get_collider()
	_ride_y = global_position.y
	_ride = {"t": clock, "s": 0.0, "name": profile.wall_ride_name(int(side), chest()), "side": side,
			"speed": v.length(), "into": into, "distance_m": 0.0, "height_m": 0.0,
			"collider": collider_name(who), "spot_ids": [], "why": ""}
	_ride_on(who)


## The street spot a wall ride is on now, into its record once. collider_name() gives every spot the name
## "Seattle/Spots", so the spot book reads the ids here (spot_book.gd), as it reads a grind's spot_id.
func _ride_on(who: Object) -> void:
	if who is Node and who.has_meta("spot_id"):
		var id := int(who.get_meta("spot_id"))  # a float, from the JSON
		if not _ride.spot_ids.has(id):
			_ride.spot_ids.append(id)


## A frame on the wall. Returns false if the rider let go or kicked off, which leaves the frame to
## the air's. A frame's slide that loses the wall ends the ride, with the velocity it flies on with.
func _ride_wall(dt: float) -> bool:
	var n := wall_normal
	var v := velocity
	if jump:
		charge = minf(charge + dt, CHARGE_S)
	var kick := _was_jump and not jump
	_was_jump = jump
	if kick or not wall_ride:
		if kick:
			velocity += Vector3(n.x, 0.0, n.z).normalized() * lerpf(JUMP_MIN, JUMP_MAX, charge / CHARGE_S)
			heading = Vector3(velocity.x, 0.0, velocity.z).normalized()
			charge = 0.0
		_end_wall_ride("kick" if kick else "let go")
		return false
	air_s += dt
	_spot(dt)
	_was_flip = deck_flip  # a button held on the wall is not a flick when the ride ends
	_was_shove = deck_shove
	v -= n * v.dot(n)
	v += Vector3(0.0, -G * dt, 0.0)
	v = _drag(v, dt)
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() > 0.5:  # the plank goes the way it travels, round a bend or a corner too
		heading = flat.normalized()
	var was := global_position
	velocity = v - n * WALL_PRESS
	# Falling on the wall, the body is off the snow: Godot's own snap would pull it back there.
	floor_snap_length = 0.0
	move_and_slide()
	floor_snap_length = FLOOR_SNAP
	var moved := global_position - was
	_ride.s += dt
	_ride.distance_m += Vector2(moved.x, moved.z).length()
	_ride.height_m = maxf(_ride.height_m, global_position.y - _ride_y)
	# Going down a street, the street can fall away faster than the rider: Godot's safe margin still
	# snaps it there on the first frame, and that is not the rider coming down.
	if is_on_floor() and v.dot(get_floor_normal()) <= 0.0:
		_touch_v = v
		_touch_vn = -v.dot(get_floor_normal())
		velocity = _along_floor(v, get_floor_normal(), false, false)
		on_water = _floor_is_water()
		_end_wall_ride("floor")
		return true
	# Only something built is the wall ridden (_can_ride_wall()). A trunk or the terrain met on the way is an obstacle:
	# a crash when met too hard, else the ride goes on along the built wall, or round the bend below.
	var hit: KinematicCollision3D = null
	var most := -INF
	var other: KinematicCollision3D = null
	var other_into := -INF
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if absf(c.get_normal().y) >= WALL_RIDE_NY:
			continue
		if not c.get_collider() is StaticBody3D:
			if -v.dot(c.get_normal()) > other_into:
				other = c
				other_into = -v.dot(c.get_normal())
		elif -v.dot(c.get_normal()) > most:
			hit = c
			most = -v.dot(c.get_normal())
	if other_into > WALL_CRASH_V:
		velocity = Vector3(0.0, minf(v.y, 0.0), 0.0)
		_end_wall_ride("crash")
		_crash("wall", {"into": other_into, "collider": collider_name(other.get_collider())})
		return true
	if hit == null:
		# A wall that bends away a little is followed round the bend: the body is put back on it.
		var bend := KinematicCollision3D.new()
		var met := test_move(global_transform, -n * WALL_FOLLOW, bend)
		if met and absf(bend.get_normal().y) < WALL_RIDE_NY \
				and bend.get_normal().dot(n) > cos(deg_to_rad(WALL_RIDE_DEG)) and bend.get_collider() is StaticBody3D:
			global_position += bend.get_travel()
			wall_normal = bend.get_normal()
			velocity = v
			_ride_on(bend.get_collider())
			return true
		# Held off the wall by something standing in its face (a trunk), which the follow meets first: ride on
		# along it, so that past it the press finds the wall again.
		if met and not bend.get_collider() is StaticBody3D and absf(bend.get_normal().y) < WALL_RIDE_NY and _built_behind(n):
			velocity = v if other == null else v - other.get_normal() * minf(v.dot(other.get_normal()), 0.0)
			return true
		# Past its top the press carries the body over it; past its end, nothing does.
		var top := _wall_ahead(Vector3.DOWN * 0.1, n) and not _wall_ahead(Vector3.UP * 0.3, n)
		velocity = v - n * WALL_PRESS if top else v
		_topped = top
		_top_y = global_position.y
		_end_wall_ride("top" if top else "end")
		return true
	# A corner in the wall is met like any other wall.
	var nn := hit.get_normal()
	if most > WALL_CRASH_V:
		velocity = Vector3(0.0, minf(v.y, 0.0), 0.0)
		_end_wall_ride("crash")
		_crash("wall", {"into": most, "collider": collider_name(hit.get_collider())})
		return true
	var after := v - nn * minf(v.dot(nn), 0.0)
	var struck := hit
	if other != null:  # an obstacle beside the wall (a trunk) takes the speed into it too
		after -= other.get_normal() * minf(after.dot(other.get_normal()), 0.0)
		if other_into > most:
			struck = other
	if v.length() - after.length() > IMPACT_MS:
		impacts.append({"t": clock, "loss": v.length() - after.length(), "into": maxf(most, other_into),
				"pos": global_position, "normal": struck.get_normal(), "collider": collider_name(struck.get_collider())})
	wall_normal = nn
	velocity = after
	_ride_on(hit.get_collider())
	return true


func _end_wall_ride(why: String) -> void:
	wall_riding = false
	_ride.why = why
	if _ride.s >= WALL_RIDE_MIN_S:
		wall_rides.append(_ride)
		wall_rode.emit(_ride)
	_ride = {}


## Whether what is under the soles is water: the first thing a short ray down meets, so a beach
## or a deck over the water is not.
func _floor_is_water() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3,
			global_position + Vector3.DOWN * 0.3, collision_mask, [get_rid()])
	var c = get_world_3d().direct_space_state.intersect_ray(q).get("collider")
	return c is CollisionObject3D and (c.collision_layer & WATER_LAYER) != 0


## Deceleration (m/s²) of the plank planing at speed spd. Lift goes with v² times the trim, so the
## trim that carries the rider is trim_max (v_plane / spd)²; the lift tilted back by it costs
## g tan(trim), and skin friction on the wetted base adds the rest.
func planing_drag(spd: float) -> float:
	var trim: float = profile.trim_max * pow(profile.v_plane / maxf(spd, profile.v_plane), 2.0)
	return G * tan(trim) + 0.5 * RHO_WATER * profile.cf_wet * profile.wet_area * spd * spd / MASS


## Which edge the chest faces: + the right, - the left, 0 forward (skis). A board ridden switch
## faces the other way from its stance.
func chest() -> int:
	return -profile.stance if riding_switch else profile.stance


## Too slow to plane: the water no longer holds the rider, who goes in.
func _sink() -> void:
	sunk = true
	on_water = false
	collision_mask = 1


## Locks onto a rail or ledge the body is touching, if the rider is landing on its line or riding into
## it (at its end, or closing on its side) with the travel and plank within GRIND_ALIGN_DEG of it. A
## landing that would crash on snow, too hard or tilted, misses the lock and meets the spot as what it
## is. A landing that locks is judged like any other. v0 is the velocity before this frame's slide,
## which turns a rider along whatever it hit: the angle it met the spot at is the one that counts.
func _try_grind(v0: Vector3) -> void:
	var travel := Vector3(v0.x, 0.0, v0.z)
	if travel.length() < GRIND_MIN_LOCK:
		return
	if _grind_touch == null:
		_grind_touch = CapsuleShape3D.new()
		_grind_touch.radius = RADIUS + GRIND_TOUCH
		_grind_touch.height = 1.7 + 2.0 * GRIND_TOUCH
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _grind_touch
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.85)
	q.collision_mask = SPOT_LAYER
	q.exclude = [get_rid()]
	var best := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var at := _grind_spot(hit.collider, v0)
		if not at.is_empty() and (best.is_empty() or at.dist < best.dist):
			best = at
	if best.is_empty():
		return
	var t: Vector3 = (best.line[best.i + 1] - best.line[best.i]).normalized()
	var n := (Vector3.UP - t * t.y).normalized()
	var airborne := not on_snow
	var vn := maxf(-v0.dot(n), 0.0)
	if v0.dot(t) - (profile.mu_glide + profile.mu_skid) * vn < GRIND_MIN_V:
		return  # what the landing leaves wouldn't slide
	# On a pitched rail a rider stands upright as readily as square to the line.
	var square := n if body_up().angle_to(n) < body_up().angle_to(Vector3.UP) else Vector3.UP
	# _land()'s crash tests. The plank against the travel is the line's own test below (GRIND_ALIGN_DEG), and a wall's edge
	# is no rail: a body tilted past LAND_TOL_DEG misses the lock and meets the spot as what it is.
	if airborne and _crash_why(rad_to_deg(body_up().angle_to(square)), 0.0, _deck_off_deg(), vn * vn / (2.0 * G), false) != "":
		return
	# Skis may come down backwards, as on snow, but not across the line or the travel.
	var flat := Vector3(t.x, 0.0, t.z).normalized()
	if rad_to_deg(asin(clampf(absf(heading.cross(flat).y), 0.0, 1.0))) > GRIND_ALIGN_DEG \
			or rad_to_deg(asin(clampf(absf(heading.cross(travel.normalized()).y), 0.0, 1.0))) > GRIND_ALIGN_DEG:
		return
	var v := v0
	if airborne and air_s > LAND_AIR_S:
		_touch_v = v
		_touch_vn = vn
		v = _land(v, square)
	grind_lean = -flat.signed_angle_to(travel, Vector3.UP) * GRIND_KINK_LEAN
	heading = flat if heading.dot(flat) >= 0.0 else -flat
	var to: Vector3 = best.point
	figure.ease_by(global_position - to)
	global_position = to
	grinding = true
	_topped = false
	on_snow = false
	air_s = 0.0
	charge = 0.0
	_was_jump = jump
	_grind_line = best.line
	_grind_i = best.i
	_grind_body = best.body
	add_collision_exception_with(_grind_body)
	grind_m = 0.0
	grind_v = maxf(v.dot(t), 0.0)
	_grind_v_in = grind_v
	_grind_s = 0.0
	_grind_phase = float(best.body.get_meta("spot_id", 0))
	_start_air(n)
	velocity = t * grind_v


## Where this spot could take the rider: {dist, i, line (in the direction of travel), point, body},
## or {} if it's no rail or ledge, or isn't within reach and aligned.
func _grind_spot(body: Object, v0: Vector3) -> Dictionary:
	if not body is Node or not (body.is_in_group("rail") or body.is_in_group("ledge")):
		return {}
	if not body.get_meta("rideable", false) or (body == _skip_body and clock < _skip_until):
		return {}
	if not body.is_in_group("rail") and body.get_meta("height_over_ground_m", 0.0) < GRIND_MIN_LEDGE:
		return {}
	var at := Vector2(global_position.x, global_position.z)
	var way := Vector2(v0.x, v0.z).normalized()
	var best := {}
	for line: PackedVector3Array in body.get_meta("placed", []):
		for i in line.size() - 1:
			var a := Vector2(line[i].x, line[i].z)
			var b := Vector2(line[i + 1].x, line[i + 1].z)
			var c := Geometry2D.get_closest_point_to_segment(at, a, b)
			var dist := c.distance_to(at)
			if dist > GRIND_REACH or (not best.is_empty() and dist >= best.dist) or a.distance_to(b) < 1e-3:
				continue
			var along := (b - a).normalized()
			if rad_to_deg(absf(asin(clampf(along.cross(way), -1.0, 1.0)))) > GRIND_ALIGN_DEG:
				continue
			var forward := along.dot(way) > 0.0
			var f := a.distance_to(c) / a.distance_to(b)
			if (forward and i == line.size() - 2 and f > 1.0 - 1e-3) or (not forward and i == 0 and f < 1e-3):
				continue  # past the end, going away from it
			var top := lerpf(line[i].y, line[i + 1].y, f)
			var over := global_position.y - top
			# Touching the top first makes it a floor for a frame, so a floor doesn't rule this out.
			var landing := v0.y <= 0.0 and over >= -GRIND_SINK and over <= GRIND_ABOVE
			var closing := (c - at).normalized().dot(Vector2(v0.x, v0.z)) >= GRIND_CLOSING and dist > 0.01
			var at_end := (forward and i == 0 and f < 1e-3) or (not forward and i == line.size() - 2 and f > 1.0 - 1e-3)
			var into := over >= -GRIND_BELOW and over <= GRIND_SINK and (closing or at_end)
			# Rising past a wall spot's top is flight, not a ride into its side: it locks coming down, or not at all.
			into = into and (on_snow or v0.y <= 0.0 or body.get_meta("kind", "") != "wall")
			if not landing and not into:
				continue
			var ordered := line.duplicate()
			var seg := i
			if not forward:
				ordered.reverse()
				seg = line.size() - 2 - i
			best = {"dist": dist, "i": seg, "line": ordered, "point": Vector3(c.x, top, c.y), "body": body}
	return best


## A frame on the line: gravity along it, friction on what it's made of (the normal force m g cos of
## its pitch, leaving out what its bends add), drag, the lean, and the move along it. The end of the
## line, a jump, a fall or anything standing on the line ends the grind.
func _grind(dt: float) -> void:
	var t := (_grind_line[_grind_i + 1] - _grind_line[_grind_i]).normalized()
	grind_v += -G * t.y * dt
	var mu: float = profile.mu_steel if _grind_body.is_in_group("rail") else profile.mu_concrete
	grind_v = maxf(absf(grind_v) - mu * G * sqrt(maxf(1.0 - t.y * t.y, 0.0)) * dt, 0.0) * signf(grind_v)
	grind_v = _drag(t * grind_v, dt).dot(t)
	_grind_s += dt
	var wobble := GRIND_WOBBLE * (sin(1.3 * _grind_s + _grind_phase) + 0.5 * sin(2.9 * _grind_s + 2.0 * _grind_phase))
	grind_lean += (GRIND_DIVERGE * grind_lean + wobble + GRIND_LEAN_RATE * steer) * dt
	if jump:
		charge = minf(charge + dt, CHARGE_S)
	elif _was_jump:
		var pop := lerpf(JUMP_MIN, JUMP_MAX, charge / CHARGE_S)
		velocity = t * grind_v + Vector3.UP * pop
		charge = 0.0
		_was_jump = false
		_leave_grind("jump", GRIND_HOP_S)
		return
	_was_jump = jump
	if absf(grind_lean) > GRIND_FALL or grind_v < GRIND_MIN_V:
		var why := "balance" if absf(grind_lean) > GRIND_FALL else "slow"
		_fall_off(t, why)
		return
	var left := grind_v * dt
	var from := global_position
	var to := from
	var ended := false
	var cornered := false
	while left > 0.0:
		var next := _grind_line[_grind_i + 1]
		var d := to.distance_to(next)
		if left < d:
			to += (next - to) / d * left
			break
		left -= d
		to = next
		if _grind_i + 2 >= _grind_line.size():
			ended = true
			break
		var after := _grind_line[_grind_i + 2] - next
		var was := Vector3(t.x, 0.0, t.z)
		var now := Vector3(after.x, 0.0, after.z)
		if was.length() > 1e-3 and now.length() > 1e-3:
			var turn := was.signed_angle_to(now, Vector3.UP)
			if rad_to_deg(absf(turn)) > GRIND_ALIGN_DEG:  # sharper than it would lock on: straight on
				cornered = true
				break
			grind_lean += turn * GRIND_KINK_LEAN
		_grind_i += 1
		t = after.normalized()
	var hit := KinematicCollision3D.new()
	while test_move(global_transform, to - from, hit) and hit.get_collider() is Node and hit.get_collider().is_in_group("rail"):
		# OSM often has two handrails on one stair, closer than the body: the other bar is passed.
		add_collision_exception_with(hit.get_collider())
		_grind_passed.append(hit.get_collider())
	if test_move(global_transform, to - from):
		velocity = t * grind_v
		_leave_grind("blocked", GRIND_SKIP_S)
		return
	global_position = to
	grind_m += from.distance_to(to)
	velocity = t * grind_v
	var flat := Vector3(t.x, 0.0, t.z)
	if flat.length() > 1e-3:
		heading = flat.normalized() * (1.0 if heading.dot(flat) >= 0.0 else -1.0)
	_spot_up = (Vector3.UP - t * t.y).normalized()
	if ended:
		_leave_grind("end", 0.0)
	elif cornered:
		_leave_grind("corner", GRIND_HOP_S)


## Off the side the lean goes, on its feet: the plank turns to the way it now travels, so the short
## drop lands like any other, and only its height can make it a crash.
func _fall_off(t: Vector3, why: String) -> void:
	var side := Vector3(t.x, 0.0, t.z).normalized().cross(Vector3.UP)
	velocity = t * grind_v + side * (1.0 if grind_lean >= 0.0 else -1.0) * GRIND_FALL_KICK
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 1e-3:
		heading = flat.normalized()
	_leave_grind(why, GRIND_SKIP_S)


func _leave_grind(why: String, skip_s: float) -> void:
	var g := {"t": clock, "pos": global_position, "spot_id": _grind_body.get_meta("spot_id", -1),
			"kind": _grind_body.get_meta("kind", ""), "spot_name": _grind_body.get_meta("spot_name", ""),
			"length_m": grind_m, "s": _grind_s, "v_in": _grind_v_in, "v_out": grind_v, "end": why}
	_skip_body = _grind_body
	_skip_until = clock + skip_s
	_unlock_grind()
	_left_grind = true
	air_s = 0.0
	_start_air(Vector3.UP)
	grinds.append(g)
	grinded.emit(g)


func _unlock_grind() -> void:
	if _grind_body and is_instance_valid(_grind_body):
		remove_collision_exception_with(_grind_body)
	for bar in _grind_passed:
		if is_instance_valid(bar):
			remove_collision_exception_with(bar)
	_grind_passed.clear()
	_grind_body = null
	grinding = false
	grind_lean = 0.0


## The steer that rights the lean, for a driver that only wants to stay on.
func balance_steer() -> float:
	return clampf(-grind_lean * 4.0, -1.0, 1.0)


## Whether the floor snap should hold the rider down. It does on the terrain and on models: the 2 m
## grid and the relief make crests of 8–20° that nobody built, and a hop off each one costs speed at
## its landing. It does on rollers and berms, whose bank tilts the snow away from the velocity. On a
## takeoff it does while the snow the velocity reaches next frame runs with it, within SNAP_OFF.
## Past the lip there is no such snow. The capsule's contact with the
## lip's edge is no guide: its normal swings over as the body rolls past, so the snap would turn the
## speed by whatever it reads, level and then down the far side. Past any other corner the velocity
## reaches no snow beyond, a deck's, a roof's or a ledge's, the frame lets go before the slide
## (_lets_go()), for the same reason.
func _snap_holds(delta: float) -> bool:
	var under := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3.DOWN * floor_snap_length, under):
		return true
	var c := under.get_collider()
	if not (c is CollisionObject3D and (c.collision_layer & FEATURE_LAYER) != 0 and c.get_meta("type", "") in TAKEOFFS):
		return true
	var ahead := global_position + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * RADIUS,
			ahead + Vector3.DOWN * floor_snap_length, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	return velocity.dot(hit.normal) <= sin(SNAP_OFF) * velocity.length()


## Whether this frame lets go of the snow before its slide (task I13): on something built, a deck, a roof, a stair or
## a ledge, when no snow is in the snap's reach where the velocity takes the soles next frame (where _snap_holds() looks
## from the end of this frame's move); and on through the first LAND_AIR_S of the flight that starts, while it stays so.
## Such a frame moves as a flight's, with no floor to find. Otherwise the body's contact with the corner reads as a floor
## up to floor_max_angle round it, and the rider keeps its speed along that: Godot's own snap in the slide, which pulls a
## body going level or down onto the corner, is one way; the safe margin, which reaches the corner from a body a few
## centimetres short of it or past it (and still does with the snap's length at 0), is the other. Off a 2 m ledge at
## 13.9 m/s the first turned 13.8 m/s level into 11.1 m/s down the face, and at 19.7 m/s the margin turned it 3° down. A
## touchdown sooner than LAND_AIR_S is no landing, and here it could only be on the corner. A curb or a stair with snow in
## reach past it holds; so do the terrain, whose snap _snap_holds() keeps (letting go there too threw riders off steps
## on Capitol Hill, Pike Street and at Crystal that they had ridden down, and added five falls), and every feature
## (features.gd): a takeoff's lip _snap_holds() lets go by its own rule, and a berm, a roller or a race's bank is shaped
## snow, whose top a rider who rides up its wall meets going up and away from it (letting go there threw the Admiral
## Way cross's riders off its berms at up to 20 m/s upward, and one into a building).
func _lets_go(was_on_snow: bool, delta: float) -> bool:
	if _launched:
		return false
	if not was_on_snow:
		return _let_go and air_s < LAND_AIR_S and not _snow_in_reach(global_position + velocity * 2.0 * delta)
	return not _snow_in_reach(global_position + velocity * 2.0 * delta) and _on_built()


## Whether the floor under the soles is built, and not shaped snow: neither the body's nearest contact under it nor
## what lies straight under the soles' centre within the snap's reach is the terrain, which is Terrain3D's own collider
## (no CollisionObject3D) or the HeightMapShape3D that collider is made of, as the tests and a race's ground strip make it,
## nor a feature on FEATURE_LAYER. On the snow beside a model the model's edge can be the nearest contact, a millimetre
## under the body with the snow 2 cm under the soles (task I13's review, Volunteer Park on the board). Jolt's overlap
## query meets no trimesh, so the centre's floor is found as the snow ahead is, with SNOW_BALL dropped through the reach.
func _on_built() -> bool:
	var under := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3.DOWN * FLOOR_SNAP, under):
		return true
	if not _built(under.get_collider(), under.get_collider_shape()):
		return false
	var space := get_world_3d().direct_space_state
	var q := _ball(global_position + Vector3.UP * RADIUS, global_position.y - FLOOR_SNAP - safe_margin)
	var free := space.cast_motion(q)
	if free.is_empty() or free[1] >= 1.0:
		return true
	q.transform.origin += q.motion * free[1]
	q.motion = Vector3.ZERO
	var rest := space.get_rest_info(q)
	if rest.is_empty():
		return true
	var c = instance_from_id(rest.collider_id)
	return _built(c, c.shape_owner_get_owner(c.shape_find_owner(rest.shape)) if c is CollisionObject3D else null)


## Whether a collider (and the node owning the shape met) is built: not the terrain, nor a feature (_on_built()).
func _built(c: Object, owner: Object) -> bool:
	if not c is CollisionObject3D or (c.collision_layer & FEATURE_LAYER) != 0:
		return false
	return not (owner is CollisionShape3D and owner.shape is HeightMapShape3D)


## SNOW_BALL's query, from `from` down until its bottom reaches height `bottom`.
func _ball(from: Vector3, bottom: float) -> PhysicsShapeQueryParameters3D:
	if _snow_ball == null:
		_snow_ball = SphereShape3D.new()
		_snow_ball.radius = SNOW_BALL
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _snow_ball
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = Vector3.DOWN * maxf(from.y - SNOW_BALL - bottom, 0.0)
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	return q


## Whether there is snow under `at` within the snap's reach: a ball of SNOW_BALL dropped to FLOOR_SNAP and the safe
## margin under it meets something. That is the depth Godot's snap reaches, since it tests the body grown by the margin,
## so a riser it rides down holds here too: the Salish Steps' 0.5965 m (pipeline/market.py builds them to at most
## 0.6 m), with the soles 0.02 m over the tread. The ball starts STEP_UP over the higher of the soles and `at`: it must
## start over the snow it looks for, since it meets nothing it starts under (a heightmap) or inside (a model's riser),
## and `at` is in the snow when the velocity points into it, or in a riser the rider would step up. A ray won't do:
## Jolt's misses a heightmap within micrometres of its grid lines, where a course straight along a cell's edge runs.
func _snow_in_reach(at: Vector3) -> bool:
	var q := _ball(Vector3(at.x, maxf(at.y, global_position.y) + STEP_UP + SNOW_BALL, at.z), at.y - FLOOR_SNAP - safe_margin)
	return get_world_3d().direct_space_state.cast_motion(q)[1] < 1.0


## Rides up a ledge of at most STEP_UP (a curb, a stair riser, the lip of a deck) that would stop
## this frame's motion: if the way up, across and back down onto a floor is clear, the rider is
## moved there with its speed kept. Returns false for anything taller, which is a wall.
func _step_up(motion: Vector3) -> bool:
	var h := Vector3(motion.x, 0.0, motion.z)
	if h.length() < 0.005:
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, h, hit) or hit.get_normal().y >= WALL_NORMAL_Y:
		return false  # nothing in the way, or a slope the slide handles
	var lift := Vector3.UP * STEP_UP
	if test_move(global_transform, lift):
		return false
	var raised := global_transform.translated(lift)
	# Met at a glancing angle, this frame's motion only takes the soles to the ledge's edge, so the
	# step is carried on into the ledge by the capsule's radius to come down on its top.
	var into := -Vector3(hit.get_normal().x, 0.0, hit.get_normal().z).normalized() * RADIUS
	for across in [h, h + into]:
		if test_move(raised, across):
			continue
		var drop := KinematicCollision3D.new()
		if test_move(raised.translated(across), Vector3.DOWN * (STEP_UP + 0.1), drop) \
				and drop.get_normal().y >= cos(floor_max_angle):
			global_position = raised.origin + across + drop.get_travel()
			return true
	return false


## The velocity after a slide that ended on the floor. move_and_slide() drops the vertical part
## of the velocity on the floor (its reset of gravity), which on a slope is part of the speed, so
## the rider keeps its own: projected onto the floor, at the same speed while it slides along the
## snow, minus the part into the snow when it lands, and after a wall the velocity the slide
## actually moved at (put back on the slope).
func _along_floor(v: Vector3, n: Vector3, was_on_snow: bool, hit_wall: bool) -> Vector3:
	if hit_wall:
		v = get_real_velocity()  # wedged between a wall and a bank, this is zero
		v.y = -(n.x * v.x + n.z * v.z) / n.y
		return v
	var t := v - n * v.dot(n)
	if was_on_snow and t.length() > 1e-4:
		t = t.normalized() * v.length()
	return t


func _on_snow(v: Vector3, n: Vector3, dt: float) -> Vector3:
	if not on_snow:
		if (air_s > LAND_AIR_S or _deck_off_deg() > CATCH_TOL_DEG) and not fallen:
			v = _land(v, n)
		_topped = false
		_air_pitch = 0.0
		_grabbing = false
		_popped = false
		_settle_deck()
	on_snow = true
	air_s = 0.0
	ground_normal = n
	if fallen:
		return _slide_down(v, n, dt)
	if changing_over():
		return _changing(v, n, dt)
	if profile.on_skins():
		return _skin(v, n, dt)
	var rate: float = lerpf(profile.turn_slow, profile.turn_fast, clampf(v.length() / TURN_V, 0.0, 1.0))
	# The plank turns no faster than its edges can bring the speed round with it, v·rate ≤ what they
	# hold; a rider doesn't pivot a loose deck out from under itself by leaning harder.
	var hold: float = profile.edge_hold * G * maxf(n.y, 0.0)
	var most: float = hold / maxf(v.length(), WALK_V)
	heading = heading.rotated(Vector3.UP, -clampf(steer * rate, -most, most) * dt)
	var fwd := (heading - n * heading.dot(n)).normalized()
	var right := fwd.cross(n)
	var g := Vector3(0.0, -G, 0.0)
	v -= n * v.dot(n)
	var pull := g - n * g.dot(n)
	# The edges take the pull across the skis: the snow pushes back on them as hard as the slope
	# pulls, and the reaction does no work along the skis, so it adds no speed. Braking skids the
	# skis and lets them slip; water has no edge to hold.
	# Up to what they hold: edge_hold of the load. A plank with steel edges (edge_hold far beyond any
	# floor) always holds; a snowskate's lets the rest of the pull slide it out.
	var across := pull.dot(right)
	var holding := not brake and not on_water
	var held := clampf(across, -hold, hold) if holding else 0.0
	pull -= right * held
	v += pull * dt
	var turn_slip := false
	var spd := v.length()
	var skid := 0.0
	if spd > 0.05:
		var lat := v.dot(right)
		var along := v.dot(fwd)
		skid = absf(lat) / spd
		# The edge that holds a slide is the one on the far side from it (the uphill edge of a
		# sideslip, the inside edge of a skidded turn): on a board, sliding towards the chest's side
		# is held by the heelside edge, the other way by the toeside.
		var edge: float = profile.grip_heel if lat * chest() > 0.0 else profile.grip
		var removed := lat * (1.0 - exp(-edge * dt))
		# The edge pushes one way at a time: taking out a slide down the slope adds to what it holds
		# against the slope, and steering downhill off a traverse takes from it.
		var spare := maxf(hold - held * signf(lat), 0.0)
		turn_slip = holding and absf(removed) > spare * dt
		removed = clampf(removed, -spare * dt, spare * dt)
		var before := v.length_squared()
		v -= right * removed
		# The carve hands the share `carve` of the kinetic energy the edges took out back to the
		# speed along the skis, so a turn costs a little and never adds speed.
		var carve: float = 0.0 if brake else profile.carve * (1.0 - smoothstep(0.35, 0.7, skid))
		var kept := sqrt(along * along + carve * (before - v.length_squared()))
		v += fwd * (1.0 if along >= 0.0 else -1.0) * (kept - absf(along))
	# An edge that has let go is already giving all the friction it has, across the plank (above).
	var slipping := holding and (absf(across) > hold or turn_slip)
	var mu: float = (0.0 if on_water else profile.mu_glide) + (profile.mu_brake if brake else 0.0) \
			+ (0.0 if slipping else profile.mu_skid * skid)
	_ride_manual(n, spd, dt)
	if _manual:
		mu += MANUAL_MU
	_track_slide(holding and absf(across) > hold, turn_slip, across, n, dt)
	v = _slow(v, mu * maxf(-g.dot(n), 0.0) * dt)
	if on_water:
		v = _slow(v, planing_drag(v.length()) * dt)
	v = _drag(v, dt)
	if on_water and v.length() < profile.v_plane:
		_sink()
	elif tuck and not brake and not on_water and not _manual and v.dot(fwd) < profile.skate_max:
		v += fwd * profile.skate * dt
		# Up a rise the push can't hold, the rider steps up it instead of sliding back, while climb_left lasts; past it W
		# only holds it where it stands.
		var walk := minf(WALK_V, CLIMB_V / maxf(fwd.y, 1e-3)) if climb_left > 0.0 else 0.0
		if fwd.y > 0.0 and v.dot(fwd) < walk:
			v += fwd * (walk - v.dot(fwd))
	_count_climb(v, fwd, dt)
	if boost > 0.0 and can_boost():
		v += fwd * boost * dt
	if jump:
		charge = minf(charge + dt, CHARGE_S)
	elif _was_jump:
		v = popped(v, n, charge)
		charge = 0.0
		_launched = true
		_popped = true
		_end_manual(false)
	_was_jump = jump
	return v


func _in_air(v: Vector3, dt: float) -> Vector3:
	if on_snow:
		_start_air(ground_normal)
	on_snow = false
	air_s += dt
	if fallen:
		_fall_air_s += dt
	var yaw := clampf(steer * AIR_TURN + spin * SPIN_RATE, -SPIN_RATE, SPIN_RATE) * dt
	heading = heading.rotated(Vector3.UP, -yaw)
	_air_yaw += yaw
	_air_pitch += flip * FLIP_RATE * dt
	if profile.deck_free:
		_turn_deck(dt)
	if grab:
		var kind: String = profile.grab_tuck if tuck else (profile.grab_brake if brake else profile.grab_plain)
		if not _grabbing or _grabs[-1].name != kind:
			_grabs.append({"name": kind, "s": 0.0})
		_grabs[-1].s += dt
	_grabbing = grab
	_spot(dt)
	v += Vector3(0.0, -G * dt, 0.0)
	v = _drag(v, dt)
	if not jump:
		charge = 0.0
	_was_jump = jump
	return v


## Off the snow (or placed): a new air, with the body lined up with the snow it left.
func _start_air(n: Vector3) -> void:
	_air_yaw = 0.0
	_air_pitch = 0.0
	_air_chest = chest()
	_air_switch = riding_switch
	_grabs = []
	_grabbing = false
	_spot_up = n
	_end_manual(false)
	_settle_deck()


## A flick sets where the deck is going; it turns there at FLICK_RATE, under a rider who holds its own
## heading, and the feet come back on it when it arrives.
func _turn_deck(dt: float) -> void:
	if deck_flip != 0 and _was_flip == 0:
		_deck_roll_to += deck_flip * TAU
	if deck_shove != 0 and _was_shove == 0:
		_deck_yaw_to += deck_shove * PI
	_was_flip = deck_flip
	_was_shove = deck_shove
	_deck_roll = move_toward(_deck_roll, _deck_roll_to, FLICK_RATE * dt)
	_deck_yaw = move_toward(_deck_yaw, _deck_yaw_to, FLICK_RATE * dt)


## How far the deck is from being caught (°): the worse of its base off down and its long axis off
## the feet. A deck is the same either way round, so a half turn under the feet is caught.
func _deck_off_deg() -> float:
	return maxf(absf(wrapf(rad_to_deg(_deck_roll), -180.0, 180.0)), absf(wrapf(rad_to_deg(_deck_yaw), -90.0, 90.0)))


## The deck back under the feet, tail first after an odd shove-it, ready for the next air.
func _settle_deck() -> void:
	_deck_rest_yaw += round(_deck_yaw / PI) * PI
	_deck_roll = 0.0
	_deck_yaw = 0.0
	_deck_roll_to = 0.0
	_deck_yaw_to = 0.0
	_was_flip = 0
	_was_shove = 0


## A manual runs while the grab is held on a deck, above MANUAL_V and off the brake, until it is let
## go or the snow's angle changes by MANUAL_LOST_DEG from where it began. One that ends with the grab
## still held takes a new press to start again.
func _ride_manual(n: Vector3, spd: float, _dt: float) -> void:
	var want: bool = profile.deck_free and grab and not brake and not on_water and spd > MANUAL_V
	if not grab:
		_manual_out = false
	if not want:
		_manual_out = _manual_out or (_manual and grab)
		_end_manual(false)
	elif _manual_out:
		pass
	elif not _manual:
		_manual = true
		_manual_t = clock
		_manual_nose = tuck
		_manual_n = n
	elif rad_to_deg(_manual_n.angle_to(n)) > MANUAL_LOST_DEG:
		_manual_out = true
		_end_manual(true)


func _end_manual(lost: bool) -> void:
	if not _manual:
		return
	_manual = false
	if clock - _manual_t < MANUAL_MIN_S:
		return
	var m := {"t": clock, "pos": global_position, "s": clock - _manual_t, "name": _manual_name(), "lost": lost}
	manuals.append(m)
	manualled.emit(m)


func _manual_name() -> String:
	return "Nose manual" if _manual_nose else "Manual"


## Keeps a record of the edge letting go: a slide once it has for SLIDE_MIN_S, carried over a catch of
## under SLIDE_GAP_S, with the steepest snow it was on. The time since it last ran, off the riding
## branch (in the air, on a rail or a wall, down, changing over, on skins), is time the edge wasn't
## letting go: it counts towards the catch, so a slide before an air longer than SLIDE_GAP_S ends there.
func _track_slide(off_slope: bool, off_turn: bool, across: float, n: Vector3, dt: float) -> void:
	var away := clock - _slip_t - dt  # nothing, to the last bit or so, when it ran the frame before
	_slip_t = clock
	if away > 0.5 * dt:
		_slip_gap += away
	if not (off_slope or off_turn):
		_slip_gap += dt
		if _slip_gap > SLIDE_GAP_S:
			_slip_s = 0.0
			_slide = {}
		return
	if _slip_gap > SLIDE_GAP_S:  # back on the snow after longer away than a catch: a new slide
		_slip_s = 0.0
		_slide = {}
	_slip_gap = 0.0
	_slip_s += dt
	if _slip_s < SLIDE_MIN_S:
		return
	var pitch := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	var side := rad_to_deg(asin(minf(absf(across) / G, 1.0)))
	if _slide.is_empty():
		_slide = {"t": clock, "pos": global_position, "s": 0.0, "pitch_deg": pitch, "side_deg": side, "turn": not off_slope}
		slides.append(_slide)
	_slide.s = _slip_s
	_slide.pitch_deg = maxf(_slide.pitch_deg, pitch)
	_slide.side_deg = maxf(_slide.side_deg, side)
	_slide.turn = _slide.turn and not off_slope


## The velocity a jump let go with `held` s of charge leaves the snow with, from v on snow whose normal is n: the pop
## (JUMP_MIN to JUMP_MAX as it charges) halfway between the normal and straight up. Riding up a kicker or a rise, the jump
## is a pop off its lip: square off the snow and no more than skiers manage there (McNeil et al.), so that a landing
## shaped for the jump's own flight stays soft. _on_snow() jumps with it, and the autopilot's hop at a step plans with it.
func popped(v: Vector3, n: Vector3, held: float) -> Vector3:
	var pop := lerpf(JUMP_MIN, JUMP_MAX, held / CHARGE_S)
	var dir := n.lerp(Vector3.UP, 0.5).normalized()
	if v.length() > profile.skate_max and v.y > LIP_SIN * v.length():
		pop = minf(pop, POP_LIP)
		dir = n
	return v + dir * pop


## Whether a boost pushes now: tucked riding the snow (or towed on it by a web), and not braking, planing or in a manual.
## Sunk is left out with down: the physics has already cleared a sunk rider's tuck, so that changes nothing.
func can_boost() -> bool:
	return on_snow and mode() in [Mode.SNOW, Mode.ROPE] and tuck and not brake and not on_water and not _manual


## The step-up's budget, a frame of riding on the snow at v: pointing up a rise at walking pace or slower, what the rider
## gains is spent, whether the step-up, the push or a coast lifts it, so a tap of W can't buy a free coast. Faster, it is
## speed carried up from coming down, and costs nothing. Going down gives it back. With no budget (INF) nothing changes.
func _count_climb(v: Vector3, fwd: Vector3, dt: float) -> void:
	if v.y < 0.0:
		climb_left = minf(climb_budget, climb_left - v.y * dt)
	elif fwd.y > 0.0 and v.dot(fwd) <= WALK_V:
		climb_left -= v.y * dt


## Whether this plank takes skins, or has them on.
func can_tour() -> bool:
	return profile.on_skins() or profile.skins_path != ""


## On skins, or changing back from them: the profile is the skins' (`ride_path` says what it rides on).
func on_skins() -> bool:
	return profile.on_skins()


## The plank this rider rides on: its profile, or on skins the one they went on over. A skins' ride_path is
## the stock plank's, which would lose a free-ride's copy with its own push.
func riding_profile() -> Resource:
	if not profile.on_skins():
		return profile
	if _ride_profile != null and _ride_profile.skins_path == profile.resource_path:
		return _ride_profile
	return load(profile.ride_path)


func changing_over() -> bool:
	return tour == Tour.TO_SKINS or tour == Tour.TO_RIDING


## On skins and striding: W is walking it (ride.gd's time lapse).
func walking() -> bool:
	return profile.on_skins() and _walk_v > 0.0


## Starts changing over, from riding to skins or back; only standing on the snow, or slow enough to
## stop within a step or two. Returns whether it started. See _changing().
func change_over() -> bool:
	if not can_tour() or not on_snow or on_water or velocity.length() > CHANGE_V or mode() not in [Mode.SNOW, Mode.SKINS, Mode.ROPE]:
		return false
	_begin_change()
	return true


## The change-over's start: onto skins from riding, which keeps the plank it went on over, or back to it. It takes the
## skins' change_s, whichever way.
func _begin_change() -> void:
	if tour == Tour.SKINS:
		tour = Tour.TO_RIDING
		_change_to = riding_profile()
		_change_left = profile.change_s
	else:
		tour = Tour.TO_SKINS
		_ride_profile = profile
		_change_to = load(profile.skins_path)
		_change_left = _change_to.change_s
	charge = 0.0
	_was_jump = false


## The change-over's end, on the plank it was for. The profile's setter clears the change-over, then this keeps what
## the skins went on over, or holds W till it is let go: across the slope a riding plank's W would step up at 1 m/s at
## once, on a pitch of nothing.
func _finish_change() -> void:
	var to: Resource = _change_to
	var over: Resource = _ride_profile
	profile = to
	if to.on_skins():
		_ride_profile = over
	else:
		_tuck_wait = true


## Whatever the change-over was doing, none of it goes on: the plank in `profile` is the one stood on, riding or on its
## skins. The setter of `profile` and place() call it.
func _settle_tour() -> void:
	tour = Tour.SKINS if profile.on_skins() else Tour.RIDING
	_change_left = 0.0
	_change_to = null
	_ride_profile = null
	_walk_v = 0.0
	_tuck_wait = false


## Skins on at once, with no change-over: for a rider just placed (Ride.tour_from). Returns whether
## this plank has them.
func put_on_skins() -> bool:
	if profile.skins_path != "":
		var over: Resource = profile
		profile = load(profile.skins_path)
		_ride_profile = over
	return profile.on_skins()


## A frame changing over. On a platform stamped in the snow, nothing pulls the rider: it comes to a
## stop as a brake would stop it, and the plank comes round across the fall line, where its edges will
## hold it. So the speed only ever falls, and is nothing by the time the next profile takes over, which
## finds the rider standing across the slope.
func _changing(v: Vector3, n: Vector3, dt: float) -> Vector3:
	v -= n * v.dot(n)
	v = _slow(v, (profile.mu_brake + profile.mu_glide) * G * maxf(n.y, 0.0) * dt)
	var fall := Vector3(n.x, 0.0, n.z)
	if fall.length() > 0.02:
		var across := fall.cross(Vector3.UP).normalized()
		if across.dot(heading) < 0.0:
			across = -across
		var most := CHANGE_TURN * dt
		heading = heading.rotated(Vector3.UP, clampf(heading.signed_angle_to(across, Vector3.UP), -most, most)).normalized()
	_change_left -= dt
	if _change_left <= 0.0:
		_finish_change()
	return v


## A frame on skins. Tuck walks, at the profile's pace for the plank's pitch, up to where the nap lets
## go; the stride builds at the push's rate, and it carries the rider up against the pull rather than
## adding to it. Across the plank the edges hold, as on any plank. Along it, gravity acts against the
## nap's friction: mu_glide going forward, and going back whatever holds a plank pitched at
## skin_hold_deg. So below that pitch a plank stands still with nothing held, and past it, it slips
## back. No jump or trick input reaches here: _physics_process() clears them on skins.
func _skin(v: Vector3, n: Vector3, dt: float) -> Vector3:
	heading = heading.rotated(Vector3.UP, -steer * profile.turn_slow * dt)
	var fwd := (heading - n * heading.dot(n)).normalized()
	var right := fwd.cross(n)
	v -= n * v.dot(n)
	var lat := v.dot(right) * exp(-profile.grip * dt)
	var along := v.dot(fwd) - G * fwd.y * dt
	var press := G * maxf(n.y, 0.0) * dt
	var hold := deg_to_rad(profile.skin_hold_deg)
	if along > 0.0:
		along = maxf(along - (profile.mu_glide + (profile.mu_brake if brake else 0.0)) * press, 0.0)
	else:
		along = minf(along + tan(hold) * press, 0.0)
	var stride: float = profile.skin_pace(fwd.y) if tuck and not brake and fwd.y < sin(hold) else 0.0
	_walk_v = move_toward(_walk_v, stride, profile.skate * dt) if stride > 0.0 else 0.0
	if along >= 0.0:
		along = maxf(along, _walk_v)
	if on_water:  # no plank planes on its skins
		_sink()
	return _drag(fwd * along + right * lat, dt)


## In the air the body lines up with the snow under it, as a skier spots the landing.
func _spot(dt: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5,
			global_position + Vector3.DOWN * 60.0, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var below: Vector3 = hit.normal if not hit.is_empty() else Vector3.UP
	if below.y >= cos(floor_max_angle):  # a wall below is not where it lands
		_spot_up = _spot_up.slerp(below, 1.0 - exp(-SPOT_RATE * dt)).normalized()


## The body's up: the snow it lines up with, turned forward by the flip.
func body_up() -> Vector3:
	var fwd := (heading - _spot_up * heading.dot(_spot_up)).normalized()
	return _spot_up * cos(_air_pitch) + fwd * sin(_air_pitch)


## The tricks in this air so far, by name (see trick_names()).
func air_tricks() -> Array:
	if on_snow:
		return [_manual_name()] if _manual and clock - _manual_t >= MANUAL_MIN_S else []
	return trick_names(rad_to_deg(_air_yaw), rad_to_deg(_air_pitch), _grabs, profile, _air_chest, _air_switch, _deck_tricks())


## Names for an air's rotation and grabs: whole flips ("Backflip", "Double frontflip"), the spin
## in half turns ("360"; on a board "Frontside 360" or "Backside 360" by which way the chest led,
## see rider_profile.gd), each counted once it is within LAND_TOL_DEG of whole, with "Switch" in
## front when the air was taken riding switch; then what the deck did (_deck_tricks()); then the grabs
## held at least GRAB_MIN_S.
static func trick_names(spin_deg: float, flip_deg: float, grabs: Array, prof: Resource = null,
		chest_side := 0, switch := false, deck: Array = []) -> Array:
	var names := []
	var flips := int((absf(flip_deg) + LAND_TOL_DEG) / 360.0)
	if flips > 0:
		var kind := "frontflip" if flip_deg > 0.0 else "backflip"
		var times: String = {2: "Double ", 3: "Triple ", 4: "Quad "}.get(flips, "%dx " % flips)
		names.append(kind.capitalize() if flips == 1 else times + kind)
	var halves := int((absf(spin_deg) + LAND_TOL_DEG) / 180.0)
	if halves > 0:
		names.append(prof.spin_name(halves, signf(spin_deg), chest_side) if prof else str(halves * 180))
	if switch and not names.is_empty():
		names[0] = "Switch " + names[0].to_lower()
	names.append_array(deck)
	for g in grabs:
		if g.s >= GRAB_MIN_S and not g.name in names:
			names.append(g.name)
	return names


## What the deck has done this air, once it is within CATCH_TOL_DEG of each whole turn: an ollie if
## the rider popped and it turned nothing with the body, or kickflip, heelflip, shove-it and their
## mixes, named as skaters name them (a kickflip with a 360 shove-it is a 360 flip).
func _deck_tricks() -> Array:
	if not profile.deck_free:
		return []
	var rolls := int((absf(rad_to_deg(_deck_roll)) + CATCH_TOL_DEG) / 360.0)
	var halves := int((absf(rad_to_deg(_deck_yaw)) + CATCH_TOL_DEG) / 180.0)
	if rolls == 0 and halves == 0:
		var turned := absf(rad_to_deg(_air_yaw)) + LAND_TOL_DEG >= 180.0 or absf(rad_to_deg(_air_pitch)) + LAND_TOL_DEG >= 360.0
		return ["Ollie"] if _popped and not turned else []
	if rolls == 0:
		return ["Pop shove-it" if halves == 1 else "%d shove-it" % (halves * 180)]
	var flip_name := "kickflip" if _deck_roll > 0.0 else "heelflip"
	if rolls > 1:
		flip_name = {2: "double ", 3: "triple "}.get(rolls, "%dx " % rolls) + flip_name
	if halves == 0:
		return [flip_name.capitalize()]
	if halves == 1:
		return ["Varial " + flip_name]
	if halves == 2 and rolls == 1:
		return ["360 flip" if _deck_roll > 0.0 else "360 heelflip"]
	return ["%d %s" % [halves * 180, flip_name]]


## Touching down after an air: the equivalent fall height from the speed into the snow, and the
## skis and body against the travel and the slope. A clean or hard landing rides on (one come down
## backwards has its skis brought round, at a cost); a crash puts the rider down.
func _land(v: Vector3, n: Vector3) -> Vector3:
	var efh := _touch_vn * _touch_vn / (2.0 * G)
	var tilt := rad_to_deg(body_up().angle_to(n))
	# The travel is the way it flew, seen from above: a drop with little of that lands as it likes,
	# and the edges hold the slope's pull across the skis after it.
	var travel := Vector3(_touch_v.x, 0.0, _touch_v.z)
	var yaw := 0.0
	var backwards := false
	if travel.length() > 2.0:
		yaw = rad_to_deg(heading.angle_to(travel))
		backwards = yaw > 90.0
		if backwards:
			yaw = 180.0 - yaw
	var edge := tilt > LAND_TOL_DEG and _on_wall_edge()
	var deck_off := _deck_off_deg()
	var why := _crash_why(tilt, yaw, deck_off, efh, edge)
	var result := "crash" if why != "" else ("stumble" if edge else ("hard" if efh > EFH_CLEAN else "clean"))
	# The impact's friction takes mu of the speed into the snow off the speed along it, with the mu
	# of what meets the snow: the gliding base, a base the rider can't hold straight through a hard
	# landing or a stumble (a skid's), or for a crash the body (its clothes').
	v = _slow(v, {"clean": profile.mu_glide, "hard": profile.mu_glide + profile.mu_skid,
			"stumble": profile.mu_glide + profile.mu_skid, "crash": MU_FALL}[result] * _touch_vn)
	if result == "stumble":
		v *= STUMBLE_KEEP
		why = "edge"
	if backwards and result != "crash":
		# Skis are brought round at a cost; a board rides on tail first, its chest now to the other edge.
		heading = Vector3(travel.x, 0.0, travel.z).normalized()
		v *= profile.switch_keep
		if profile.rides_switch:
			riding_switch = not riding_switch
	var l := {"t": clock, "pos": global_position, "air_s": air_s, "efh": efh, "v_perp": _touch_vn,
			"speed": v.length(), "result": result, "why": why, "tilt_deg": tilt, "yaw_deg": yaw,
			"switch": backwards, "riding_switch": riding_switch,
			"spin_deg": rad_to_deg(_air_yaw), "flip_deg": rad_to_deg(_air_pitch),
			"deck_roll_deg": rad_to_deg(_deck_roll), "deck_yaw_deg": rad_to_deg(_deck_yaw), "deck_off_deg": deck_off,
			"grabs": _grabs.filter(func(g): return g.s >= GRAB_MIN_S),
			"tricks": trick_names(rad_to_deg(_air_yaw), rad_to_deg(_air_pitch), _grabs, profile, _air_chest, _air_switch, _deck_tricks())}
	landings.append(l)
	landed.emit(l)
	if result == "crash":
		_crash(why, {"efh": efh})
	return v


## Why a touchdown crashes, or "" if it doesn't: the body tilted past LAND_TOL_DEG off the snow's normal (unless it is on
## the edge of a wall, a stumble), the plank yaw° off the travel, a deck deck_off° from being caught, or an EFH past
## EFH_CRASH. A landing on the snow and the lock onto a rail (_try_grind()) both ask this.
func _crash_why(tilt: float, yaw: float, deck_off: float, efh: float, edge: bool) -> String:
	if tilt > LAND_TOL_DEG and not edge:
		return "tilted"
	if yaw > LAND_TOL_DEG:
		return "sideways"
	if deck_off > CATCH_TOL_DEG:  # no bindings: it lands off the deck
		return "deck"
	if efh > EFH_CRASH:
		return "efh"
	return ""


## Whether this touchdown is on the edge of the wall it just went over: the first since the top, at
## about the height it left the wall, with the body still up. The contact's normal is then the edge's
## and says nothing of how the body came down. A body flipped past LAND_TOL_DEG still crashes.
func _on_wall_edge() -> bool:
	return _topped and absf(global_position.y - _top_y) <= WALL_EDGE_M \
			and absf(wrapf(_air_pitch, -PI, PI)) <= deg_to_rad(LAND_TOL_DEG)


## Down: inputs are ignored until it gets up (see _slide_down()). A jump being charged goes with them, so the key
## let go while down pops nothing (a rail's or a wall's frame would read that as the jump).
func _crash(why: String, info: Dictionary) -> void:
	_end_manual(true)
	_walk_v = 0.0
	fallen = true
	fall_s = 0.0
	_fall_air_s = 0.0
	_down_s = 0.0
	charge = 0.0
	_was_jump = false
	var c := {"t": clock, "pos": global_position, "why": why}
	c.merge(info)
	crashes.append(c)
	crashed.emit(c)


## Knocked down by another rider (scripts/rivals.gd): a grind or a wall ride ends first, with "knock", its
## velocity changes by push, and it is down as after any crash.
func knock_down(by: String, push: Vector3) -> void:
	if grinding:
		_leave_grind("knock", GRIND_SKIP_S)
	if wall_riding:
		_end_wall_ride("knock")
	velocity += push
	if not fallen:
		_crash("knock", {"by": by})


## Down on the snow after a crash: the body slides on its clothes for TUMBLE_S, then the skis come
## round below it, across the slide, and the edges stop it as they stop a skid (the profile's grip), holding the
## slope's pull across them, until it is slow enough to get up, or SLIDE_MAX_S at most. Both count
## the time on the snow: a crash high up falls first, lands down, and tumbles from there. It gets up
## facing the way it slid, and rides on from there.
func _slide_down(v: Vector3, n: Vector3, dt: float) -> Vector3:
	var g := Vector3(0.0, -G, 0.0)
	var on_snow_s := fall_s - _fall_air_s  # fall_s itself, to the bit, for a fall that never left the snow
	v -= n * v.dot(n)
	if on_snow_s < TUMBLE_S:
		v += (g - n * g.dot(n)) * dt
		v = _slow(v, MU_FALL * maxf(-g.dot(n), 0.0) * dt)
		v = _drag(v, dt)
	else:
		v *= exp(-minf(profile.grip, profile.grip_heel) * dt)
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() > 0.5:
		heading = flat.normalized()
	charge = 0.0
	_was_jump = false
	if on_water:
		_sink()
	_down_s = _down_s + dt if v.length() < GETUP_V else 0.0
	if _down_s >= GETUP_S or on_snow_s >= SLIDE_MAX_S:
		fallen = false
		fall_s = 0.0
		_fall_air_s = 0.0
		_down_s = 0.0
	return v


## v slowed by dv (m/s), stopping at rest.
func _slow(v: Vector3, dv: float) -> Vector3:
	var spd := v.length()
	return Vector3.ZERO if dv >= spd else v - v / spd * dv


func _drag(v: Vector3, dt: float) -> Vector3:
	var k: float = 0.5 * RHO * (profile.cda_tuck if tuck else profile.cda_up) / MASS
	return v - v * minf(k * v.length() * dt, 1.0)



func _add_figure() -> void:
	figure = RiderFigure.new()
	figure.name = "Visual"
	add_child(figure)
	figure.build(profile, RADIUS)


## Hands the figure this frame's state. It keeps no reference to the rider: nothing comes back.
func _pose(delta: float) -> void:
	var p := _figure_pose
	p.heading = heading
	p.velocity = velocity
	p.ground_normal = ground_normal
	p.spot_up = _spot_up
	p.wall_normal = wall_normal
	p.on_snow = on_snow
	p.on_water = on_water
	p.sunk = sunk
	p.tuck = tuck
	p.brake = brake
	p.fallen = fallen
	p.grinding = grinding
	p.wall_riding = wall_riding
	p.riding_switch = riding_switch
	p.manual = _manual
	p.manual_nose = _manual_nose
	p.popped = _popped
	p.steer = steer
	p.turn = steer * lerpf(profile.turn_slow, profile.turn_fast, clampf(velocity.length() / TURN_V, 0.0, 1.0))
	p.charge = charge / CHARGE_S
	p.air_s = air_s
	p.air_pitch = _air_pitch
	p.spin = spin
	p.flip = flip
	p.grab_name = _grabs[-1].name if _grabbing and not _grabs.is_empty() else ""
	p.grind_lean = grind_lean
	p.deck_roll = _deck_roll
	p.deck_yaw = _deck_yaw
	p.deck_rest_yaw = _deck_rest_yaw
	p.deck_turning = _deck_roll != _deck_roll_to or _deck_yaw != _deck_yaw_to
	p.changing = changing_over()
	p.rope_up = (rope.anchor - global_position - Vector3.UP * Web.HAND).normalized() if rope else Vector3.ZERO
	figure.pose(p, delta)


## A readable name for what the rider touched: a glb's collider is a StaticBody3D under the
## model's mesh node, so the model's name comes from its parents.
static func collider_name(who: Object) -> String:
	if not who is Node:
		return str(who)
	var n := who as Node
	if n is StaticBody3D and n.get_parent() and n.get_parent().get_parent():
		return "%s/%s" % [n.get_parent().get_parent().name, n.get_parent().name]
	return String(n.name)
