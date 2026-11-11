extends Node3D
## What the player sees of a rider: a jointed body on skis, a board or a deck. rider.gd keeps the capsule
## and the physics; each physics frame it hands this figure a Pose, a plain copy of the state the figure
## needs. The figure holds nothing of the rider's, so nothing it does can reach the physics, and it has
## no collision of its own: the chase camera's ray and the physics stay on the capsule.
##
## Every pose is a row of numbers (the enum below): where the pelvis is and how the spine bends, where the
## plank is, and where the hands go. A frame picks the numbers its state wants (_choose), blends the row
## towards them over BLEND_S so nothing snaps, and solves the legs and arms from it, so the feet stay on
## the plank and a grab's hand on the part it names.
##
## The frames: this node looks along -z, the way the rider is heading, and leans. `_rig` under it turns
## half round when a board rides switch, since the board and the body on it stay where they were: in the
## rig -z is always the plank's nose. Bones hang along their joint's -y, with -z the front of the joint.

## This frame's state, filled in by rider.gd and read here. Nothing is written back.
class Pose:
	var heading := Vector3.FORWARD
	var velocity := Vector3.ZERO
	var ground_normal := Vector3.UP
	var spot_up := Vector3.UP       # the snow's normal the body lines up with in the air
	var wall_normal := Vector3.ZERO
	var on_snow := false
	var on_water := false
	var sunk := false
	var tuck := false
	var brake := false
	var fallen := false
	var grinding := false
	var wall_riding := false
	var riding_switch := false
	var manual := false
	var manual_nose := false
	var popped := false             # this air began with a jump
	var steer := 0.0
	var turn := 0.0                 # rad/s the steer turns the plank at this speed, + right
	var charge := 0.0               # how much of the jump is charged, 0..1
	var air_s := 0.0
	var air_pitch := 0.0            # rad, + forward
	var spin := 0.0
	var flip := 0.0
	var grab_name := ""             # the grab held, as the profile names it
	var grind_lean := 0.0           # rad, + right
	var deck_roll := 0.0            # rad, this air's turn of the deck about its long axis, + kickflip ...
	var deck_yaw := 0.0             # ... and under the feet
	var deck_rest_yaw := 0.0        # rad, tail first after an odd shove-it
	var deck_turning := false       # it has further to turn
	var changing := false           # changing over between skins and riding
	var on_foot := false            # off the plank (walker.gd), with it on the back
	var stride := 0.0               # m each foot swings ahead and behind
	var step_phase := 0.0           # rad, the left foot's swing
	var step_lift := 0.0            # m a foot comes up at the top of its swing
	var climbing := false           # on a wall, which is ahead
	var hold_l := 0.0               # m over the soles, the hold the left hand is on ...
	var hold_r := 0.0               # ... and the right
	var rope_up := Vector3.ZERO     # unit, from the hand to a web's anchor (scripts/web.gd); zero with no web


## Segment lengths as fractions of stature, Drillis and Contini (1966), as Winter's Biomechanics and Motor
## Control of Human Movement prints them (Figure 4.1), for a 1.75 m rider.
const H := 1.75
const HEAD_LENGTH := 0.130 * H       # chin to crown
const NECK_LENGTH := (0.870 - 0.818) * H  # shoulder line to chin
const TRUNK_LENGTH := (0.818 - 0.530) * H  # hip to shoulder line
const SHOULDER_X := 0.129 * H        # middle to shoulder
const CHEST_WIDTH := 0.174 * H
const HIP_WIDTH := 0.191 * H
const UPPER_ARM := 0.186 * H
const FOREARM := 0.146 * H
const HAND_LENGTH := 0.108 * H
const THIGH := (0.530 - 0.285) * H
const SHIN := (0.285 - 0.039) * H
const ANKLE_Y := 0.039 * H
const FOOT_LENGTH := 0.152 * H
const FOOT_WIDTH := 0.055 * H

const G := 9.81
const BLEND_S := 0.15       # s for a pose to come 95 % of the way (the task)
const BLEND_RATE := 3.0 / BLEND_S
const LEAN_RATE := 12.0     # 1/s, the lean takes the steer with a little more lag, so a chatter doesn't shake it
const UP_RATE := 12.0       # 1/s, how fast the figure lines up with the snow
const SNAP_RAD := 0.2       # a heading's step in one frame past this (a spin is 0.16) is a snap, eased out
const EDGE_MAX := 0.87      # rad (50°), the most the carve leans; a choice
const LEAN_V := 12.0        # m/s, below this the lean fades out: at walking pace a turn is a pivot
const FALL_LEAN := 1.4      # rad, down on its side
const GETUP_S := 0.5        # s to come up off the snow
const EXTEND_S := 0.2       # s the legs stay long off a jump
const AIR_POSE_S := 0.1     # s off the snow before it looks like air: a bump's flicker, or just placed, doesn't
const HANG_UP := 0.25       # share of plain up in the line the body hangs on, so it is never along the heading
const HANG_Y := 1.0         # m over the soles the body hangs from under a web: web.gd's HAND
const MANUAL_DEG := 12.0    # how far the deck tips up on a manual
const DECK_LIFT := 0.25     # m, the deck lifted clear of the snow while it turns
const BOOT_BACK := 0.083    # m, the ankle behind the middle of the foot
const GRAB_HALF := {"ski": 0.72, "snowboard": 0.68, "snowskate": 0.36}  # m from the feet to where a grab holds the end
const GRAB_TIP := {"ski": 0.95, "snowboard": 0.80, "snowskate": 0.50}   # rad the plank tips to bring that end to the hand
const GRAB_LIFT := {"ski": 0.15, "snowboard": 0.15, "snowskate": 0.38}  # m the knees bring it up by: a deck is short
const SHAPE_OF := {"splitboard": "snowboard", "skins": "ski"}  # the profile kinds built as one of the three shapes
const STRIDE_M := 0.88      # m walked to a whole stride on skins, each ski ahead once; a choice
const STRIDE_HALF := 0.22   # m a ski slides ahead of the middle at the end of its step
const SKIN_COLOR := Color(0.10, 0.36, 0.85)  # the skins' plush and straps: a blue apart from the yellow skis, the orange splitboard and the snow
const SAT_PLANK := 0.30     # m, down on a board or a deck: the plank flat on the snow this far to the toe side of the capsule ...
const SAT_PELVIS := 0.25    # ... and the pelvis this far to the heel side, on the snow
const DECK_SLIDE := 1.1     # m the deck slides on ahead of the feet that left it
const WALK_FEET := 0.12     # m each ankle stands out from the middle on foot, under the hip
const A_TOP := 1.10         # m up from where the carry hangs (CARRY_Y) to where the A-frame's tips cross, 2.26 m over the soles ...
const A_TAIL := 0.40        # ... and out from the spine each tail stands
const A_BACK := 0.12        # rad the A-frame leans back, the tips behind the head
const CARRY_Y := TRUNK_LENGTH * 0.45  # m up the spine the carry hangs from, 0.19 m behind it
const ACROSS_Y := -0.16     # m from there to the middle of a board or a deck across the small of the back

enum {
	PELVIS_X, PELVIS_Y, PELVIS_Z, PELVIS_PITCH, PELVIS_YAW, PELVIS_ROLL,
	SPINE_PITCH, SPINE_YAW, SPINE_ROLL, HEAD_PITCH, HEAD_YAW,
	PLANK_LIFT, PLANK_PITCH, PLANK_YAW, WEDGE, FOOT_LIFT, FOOT_PITCH, KNEE_DOWN,
	HAND_LX, HAND_LY, HAND_LZ, HAND_RX, HAND_RY, HAND_RZ, ELBOW_DOWN, POLE_ANGLE,
	RIG_X, RIG_Y, RIG_Z, STRIDE, FOOT_LY, FOOT_LZ, FOOT_RY, FOOT_RZ,
	PLANK_FLAT, KNEE_UP, DECK_OUT, NUMBERS,
}

var profile: Resource
var body_radius := 0.3      # m, rider.gd's RADIUS
var _shape := "ski"         # which of the three bodies this profile's kind is built as
var _top := 0.03            # m, the plank's top face over the snow, where the soles stand
var _stride_at := 0.0       # rad, how far through a stride the walk is

var _rig: Node3D
var _plank: Node3D          # the skis, the board or the deck, and the feet with them
var _skis: Array[Node3D] = []
var _deck: Node3D           # a snowskate's deck, turned apart from the rider
var _pelvis: Node3D
var _spine: Node3D
var _neck: Node3D
var _thigh: Array[Node3D] = []  # left, right
var _shin: Array[Node3D] = []
var _boot: Array[Node3D] = []
var _upper: Array[Node3D] = []
var _fore: Array[Node3D] = []
var _pole: Array[Node3D] = []
var _foot_rest: Array[Vector3] = []  # the ankles, in the plank's frame
var _foot_yaw: Array[float] = []

var _want := PackedFloat64Array()
var _now := PackedFloat64Array()
var _last := Pose.new()
var _posed_on := -1         # the physics frame the rider last handed a pose
var _unposed := 0           # frames since, while it is paused
var _spray: CPUParticles3D
var _splash: CPUParticles3D
var _splashed := false
var _lean := 0.0
var _up := Vector3.UP
var _wall_lean := 0.0       # how far the figure has gone over onto the wall, 0..1
var _hang := 0.0            # how far it hangs from a web, 0..1
var rope_hand := 1.0        # the hand on the web (side -1 left, +1 right): the free one in a grab
var _ease := Vector3.ZERO   # what a grind's lock moved the body by, eased out of the figure
var _yaw_ease := 0.0        # what a snap of the heading turned it by, the same way
var _plank_heading := Vector3.ZERO  # where the plank's nose pointed last frame
var _prone := false
var _ground_below := 0.0    # m the body is held over the mat while it lies on it
var _fall_side := 1.0       # which side it went down on
var _was_fallen := false
var _getup := 0.0           # s left of getting up
var _last_air := 0.0
var _absorb := 0.0          # a landing's give in the legs, 1 at the touchdown
var _torso_yaw := 0.0       # the chest off the plank's nose, for what this frame wants ...
var _hips_yaw := 0.0
var _look_yaw := 0.0        # ... and the head off the chest, towards the way it is going
var _carried: Node3D        # the plank on the back, on foot (carry_plank)
var _snap_next := false     # a reset() asked for the next pose shown to take all of it at once


## The body for the profile's kind: two skis with poles, one board with its bindings (front +15°, back
## -6° off across the board, a common all-mountain setting) and no poles, or a snowskate's deck, 21.6 by
## 82.6 cm with its kicked nose and tail, and the feet loose on it. A splitboard is the board with its seam
## showing; on skins it, or a pair of skis, is two planks of the profile's plank_size with skins under them.
func build(prof: Resource, radius: float) -> void:
	profile = prof
	_shape = SHAPE_OF.get(profile.kind, profile.kind)
	body_radius = radius
	_want.resize(NUMBERS)
	_now.resize(NUMBERS)
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	_plank = Node3D.new()
	_plank.name = "Plank"
	_rig.add_child(_plank)
	var plank := _paint(profile.plank_color)
	_foot_rest.clear()
	_foot_yaw.clear()
	var top := 0.03
	if _shape == "snowskate":
		top = 0.0625
		_deck = Node3D.new()
		_deck.name = "Deck"
		_plank.add_child(_deck)
		_part(_deck, _box(Vector3(0.216, 0.025, 0.56)), plank, Vector3(0.0, 0.05, 0.0))
		for z in [-1.0, 1.0]:  # the kicks, nose at -z
			_part(_deck, _box(Vector3(0.216, 0.025, 0.14)), plank, Vector3(0.0, 0.07, z * 0.343), Vector3(z * -0.3, 0.0, 0.0))
	elif _shape == "snowboard":
		_part(_plank, _box(Vector3(0.25, 0.03, 1.40)), plank, Vector3(0.0, 0.015, 0.0))
		for z in [-1.0, 1.0]:
			_part(_plank, _box(Vector3(0.25, 0.02, 0.10)), plank, Vector3(0.0, 0.03, z * 0.74), Vector3(z * -0.35, 0.0, 0.0))
		if profile.kind == "splitboard":
			_part(_plank, _box(Vector3(0.01, 0.004, 1.40)), _paint(Color(0.10, 0.12, 0.18)), Vector3(0.0, 0.031, 0.0))
	else:
		var size: Vector2 = profile.plank_size
		for x in [-0.13, 0.13]:
			var ski := Node3D.new()
			ski.position.x = x
			_plank.add_child(ski)
			_skis.append(ski)
			_part(ski, _box(Vector3(size.x, 0.03, size.y)), plank, Vector3(0.0, 0.015, -0.1))
			_part(ski, _box(Vector3(size.x, 0.02, 0.12)), plank, Vector3(0.0, 0.05, -0.14 - size.y / 2.0), Vector3(0.45, 0.0, 0.0))
			if profile.on_skins():
				_build_skin(ski, size)
	_top = top
	for side in [-1.0, 1.0]:  # left, right
		_rest_foot(side, top)
	_build_body()
	_build_water_fx()
	_frame_for(_last)
	_stand(_want)
	_now = _want.duplicate()


## A climbing skin: the plush under the base, which can't be seen from above, and what holds it on, which can: the tip
## loop across the top of the upturned tip, and the tail clip's strap along the top of the tail and its hook over the end
## (REI's and Skimo Co's guides to the parts, README). The plank's two parts come first under the ski; these follow.
func _build_skin(ski: Node3D, size: Vector2) -> void:
	var skin := _paint(SKIN_COLOR)
	_part(ski, _box(Vector3(size.x * 0.8, 0.006, size.y * 0.92)), skin, Vector3(0.0, 0.0, -0.1))
	var tip := Basis.from_euler(Vector3(0.45, 0.0, 0.0))  # the tip's own turn up, as build() makes it
	_part(ski, _box(Vector3(size.x + 0.012, 0.012, 0.025)), skin, Vector3(0.0, 0.05, -0.14 - size.y / 2.0) + tip * Vector3(0.0, 0.016, -0.035), Vector3(0.45, 0.0, 0.0))
	var tail := -0.1 + size.y / 2.0
	_part(ski, _box(Vector3(size.x * 0.5, 0.008, 0.16)), skin, Vector3(0.0, 0.034, tail - 0.08))
	_part(ski, _box(Vector3(size.x * 0.5, 0.038, 0.008)), skin, Vector3(0.0, 0.019, tail + 0.004))


## Where this foot's ankle sits on the plank. A boarder's left foot is forward when regular (stance +1),
## and the toes point to the chest's edge, the front one turned towards the nose.
func _rest_foot(side: float, top: float) -> void:
	var yaw := 0.0
	var at := Vector3(side * 0.13, top + ANKLE_Y, 0.0)
	if profile.stance != 0:
		var front: bool = side * profile.stance < 0.0
		var z: float = 0.22 if _shape == "snowskate" else 0.28
		at = Vector3(0.0, top + ANKLE_Y, -z if front else z)
		var bind := 0.0 if _shape == "snowskate" else deg_to_rad(15.0 if front else -6.0)
		yaw = -profile.stance * (PI / 2.0 - bind)
	_foot_rest.append(at + Vector3(0.0, 0.0, BOOT_BACK).rotated(Vector3.UP, yaw))
	_foot_yaw.append(yaw)


func _build_body() -> void:
	var jacket := _paint(profile.jacket_color)
	var pants := _paint(Color(0.10, 0.12, 0.18))
	var boots := _paint(Color(0.16, 0.16, 0.18))
	var gloves := _paint(Color(0.08, 0.08, 0.09))
	var helmet := _paint(Color(0.95, 0.95, 0.97))
	_pelvis = _joint(_rig, "Pelvis", Vector3.ZERO)
	_part(_pelvis, _capsule(0.10, HIP_WIDTH + 0.10), pants, Vector3.ZERO, Vector3(0.0, 0.0, PI / 2.0))
	_spine = _joint(_pelvis, "Spine", Vector3.ZERO)
	var chest_r := CHEST_WIDTH / 2.0
	_part(_spine, _capsule(chest_r, TRUNK_LENGTH + 0.14), jacket, Vector3(0.0, TRUNK_LENGTH * 0.5, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.72))
	_part(_spine, _capsule(0.065, 2.0 * SHOULDER_X + 0.12), jacket, Vector3(0.0, TRUNK_LENGTH - 0.02, 0.0), Vector3(0.0, 0.0, PI / 2.0))
	_neck = _joint(_spine, "Neck", Vector3(0.0, TRUNK_LENGTH + NECK_LENGTH * 0.5, 0.0))
	_part(_neck, _capsule(0.05, NECK_LENGTH + 0.08), _paint(Color(0.82, 0.66, 0.55)), Vector3.ZERO)
	var head_y := NECK_LENGTH * 0.5 + HEAD_LENGTH / 2.0
	_part(_neck, _sphere(HEAD_LENGTH / 2.0), helmet, Vector3(0.0, head_y, 0.0))
	_part(_neck, _box(Vector3(0.17, 0.055, 0.03)), _paint(Color(0.06, 0.06, 0.08)), Vector3(0.0, head_y, -HEAD_LENGTH / 2.0 + 0.012))
	for i in 2:
		var tag := "L" if i == 0 else "R"
		var thigh := _joint(_pelvis, "Hip" + tag, Vector3.ZERO)
		_part(thigh, _capsule(0.08, THIGH + 0.10), pants, Vector3(0.0, -THIGH / 2.0, 0.0))
		var shin := _joint(thigh, "Knee" + tag, Vector3(0.0, -THIGH, 0.0))
		_part(shin, _capsule(0.06, SHIN + 0.08), pants, Vector3(0.0, -SHIN / 2.0, 0.0))
		var boot := _joint(shin, "Ankle" + tag, Vector3(0.0, -SHIN, 0.0))
		_part(boot, _box(Vector3(FOOT_WIDTH + 0.03, 0.17, FOOT_LENGTH + 0.04)), boots,
				Vector3(0.0, 0.17 / 2.0 - ANKLE_Y, -BOOT_BACK))
		_thigh.append(thigh)
		_shin.append(shin)
		_boot.append(boot)
		var upper := _joint(_spine, "Shoulder" + tag, Vector3.ZERO)
		_part(upper, _capsule(0.05, UPPER_ARM + 0.08), jacket, Vector3(0.0, -UPPER_ARM / 2.0, 0.0))
		var fore := _joint(upper, "Elbow" + tag, Vector3(0.0, -UPPER_ARM, 0.0))
		_part(fore, _capsule(0.042, FOREARM + 0.06), jacket, Vector3(0.0, -FOREARM / 2.0, 0.0))
		var hand := _joint(fore, "Wrist" + tag, Vector3(0.0, -FOREARM, 0.0))
		_part(hand, _capsule(0.04, HAND_LENGTH), gloves, Vector3(0.0, -HAND_LENGTH / 2.0, 0.0))
		_upper.append(upper)
		_fore.append(fore)
		if _shape == "ski":
			var pole := _joint(_rig, "Pole" + tag, Vector3.ZERO)
			var shaft := _paint(Color(0.55, 0.57, 0.60))
			_part(pole, _cylinder(0.01, 1.15), shaft, Vector3(0.0, -1.15 / 2.0 + 0.08, 0.0))
			_part(pole, _cylinder(0.045, 0.01), shaft, Vector3(0.0, -1.15 + 0.16, 0.0))
			_pole.append(pole)


func _joint(parent: Node3D, joint_name: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = joint_name
	j.position = pos
	parent.add_child(j)
	return j


## Stands as `was` stood, the figure this one replaces: a change of profile under a rider goes on blending
## from there, with nothing jumping.
func carry_from(was: Node3D) -> void:
	_now = was._now.duplicate()
	_up = was._up
	_lean = was._lean
	_plank_heading = was._plank_heading
	_stride_at = was._stride_at


## Off the plank (walker.gd): it goes on the back, and the poles with it. Nothing changes for a rider, who
## never asks for this; the walker's figure is on foot from its first pose to its last.
func carry_plank(on: bool) -> void:
	if on and _carried == null:
		_build_carried()
	for c in _plank.get_children():
		c.visible = not on
	if _carried:
		_carried.visible = on


## On the back the way a pack carries it, and off the middle of the back, where the chase camera's line to the head and the
## chest runs: two skis, or a splitboard's halves, in an A-frame, a tail out by each hip and the tips crossed above and
## behind the head, the poles strapped outside them; a board or a deck across the small of the back, under the chest. Both
## are carries packs are made for (README).
func _build_carried() -> void:
	_carried = _joint(_spine, "Carried", Vector3(0.0, CARRY_Y, CHEST_WIDTH / 2.0 + 0.04))
	var plank := _paint(profile.plank_color)
	if _shape == "snowskate":
		_part(_carried, _box(Vector3(0.826, 0.216, 0.025)), plank, Vector3(0.0, ACROSS_Y, 0.0))
	elif profile.kind == "snowboard":
		_part(_carried, _box(Vector3(1.56, 0.25, 0.03)), plank, Vector3(0.0, ACROSS_Y, 0.0))
	else:
		var size: Vector2 = Vector2(0.125, 1.56) if profile.kind == "splitboard" else profile.plank_size
		var shaft := _paint(Color(0.55, 0.57, 0.60))
		for side in [-1.0, 1.0]:
			var tilt := asin(A_TAIL / size.y)  # the tip in to the middle, the tail out
			var ski := _joint(_carried, "Carried" + ("L" if side < 0.0 else "R"), Vector3(side * A_TAIL / 2.0, A_TOP - size.y * cos(tilt) / 2.0, 0.03))
			ski.rotation = Vector3(A_BACK, 0.0, side * tilt)
			_part(ski, _box(Vector3(size.x, size.y, 0.03)), plank, Vector3.ZERO)
			if _shape == "ski":
				_part(ski, _cylinder(0.01, 1.15), shaft, Vector3(side * (size.x / 2.0 + 0.02), -0.1, 0.0))


## Back to rest after a place(): the next pose starts from upright, and takes all of it at once.
func reset() -> void:
	_up = Vector3.UP
	_lean = 0.0
	_hang = 0.0
	_ease = Vector3.ZERO
	_yaw_ease = 0.0
	_plank_heading = Vector3.ZERO
	_getup = 0.0
	_was_fallen = false
	_absorb = 0.0
	_last_air = 0.0
	_snap_next = true


## A grind's lock moved the body by offset; the figure comes after it.
func ease_by(offset: Vector3) -> void:
	_ease += offset


## Prone on the biathlon's mat, or back up. The rider is paused there, held `ground_below` m over the mat,
## and hands over nothing, so the figure goes on from its last pose by itself (_physics_process).
func lie_down(down: bool, ground_below := 0.0) -> void:
	_prone = down
	_ground_below = ground_below
	_unposed = 0


func _physics_process(delta: float) -> void:
	if _posed_on == Engine.get_physics_frames() or _unposed > 30:  # 30 frames finish any blend
		return
	var unposed := _unposed + 1
	pose(_last, delta)
	_posed_on = -1
	_unposed = unposed


func pose(p: Pose, delta: float) -> void:
	_last = p
	_posed_on = Engine.get_physics_frames()
	_unposed = 0
	if not is_visible_in_tree():  # one of a heat's others out of sight, or a walker placed before it is shown
		return
	if _snap_next:  # what a place() asks for, even one made while hidden
		delta = 1.0
		_snap_next = false
	var right := _place_root(p, delta)
	_choose(p, delta, right)
	var k := 1.0 - exp(-delta * BLEND_RATE)
	for i in NUMBERS:
		_now[i] += (_want[i] - _now[i]) * k
	_apply(p)
	_spray.emitting = p.on_water
	if p.sunk and not _splashed:
		_splashed = true
		_splash.restart()
	elif not p.sunk:
		_splashed = false


## This node: where the body's lean and the snow put it. Returns the rider's right.
func _place_root(p: Pose, delta: float) -> Vector3:
	var n := p.ground_normal if p.on_snow else p.spot_up
	# On a wall the figure leans out from it, its soles at the wall rather than a body's radius off it.
	if p.wall_riding:
		n = p.wall_normal.lerp(Vector3.UP, 0.35).normalized()
	# Off the snow on a web the body hangs along it, the feet swinging out under the hand.
	var hanging := not p.on_snow and p.rope_up.y > 0.0
	if hanging:
		n = p.rope_up.lerp(Vector3.UP, HANG_UP).normalized()
	_hang = lerpf(_hang, 1.0 if hanging else 0.0, 1.0 - exp(-delta * UP_RATE))
	_wall_lean = lerpf(_wall_lean, 1.0 if p.wall_riding else 0.0, 1.0 - exp(-delta * UP_RATE))
	_up = _up.lerp(n, 1.0 - exp(-delta * UP_RATE)).normalized()
	var fwd := (p.heading - _up * p.heading.dot(_up)).normalized()
	var up := _up
	var right := fwd.cross(up)
	if not p.on_snow and p.air_pitch != 0.0:  # the flip turns the body about its side
		var f := fwd
		fwd = f * cos(p.air_pitch) - up * sin(p.air_pitch)
		up = up * cos(p.air_pitch) + f * sin(p.air_pitch)
	if _was_fallen and not p.fallen:
		_getup = GETUP_S
	_was_fallen = p.fallen
	_getup = maxf(_getup - delta, 0.0)
	var lean := _lean_for(p, right)
	_lean = lerpf(_lean, lean, 1.0 - exp(-delta * LEAN_RATE))
	_ease *= exp(-delta * UP_RATE)  # the lock's jump to the line is the body's; the figure comes after
	position = _ease - p.wall_normal * body_radius * _wall_lean + (Vector3.UP - _up) * HANG_Y * _hang
	global_basis = Basis.looking_at(fwd, up * cos(_lean) + fwd.cross(up) * sin(_lean))
	# A landing that brings the plank round, or a crash that turns the body down its slide, turns the
	# heading at a stroke. The figure comes round after it.
	var nose := p.heading * (-1.0 if p.riding_switch else 1.0)
	if _plank_heading != Vector3.ZERO:
		var step := _plank_heading.signed_angle_to(nose, Vector3.UP)
		if absf(step) > SNAP_RAD:
			_yaw_ease -= step
	_plank_heading = nose
	_yaw_ease *= exp(-delta * BLEND_RATE)
	return right


## The lean about the way it is heading, + to the right.
func _lean_for(p: Pose, right: Vector3) -> float:
	if p.fallen:
		if _sits_back(p):  # a board and a deck go down on the heel side, whichever way they leaned
			_fall_side = -float(profile.stance) * (-1.0 if p.riding_switch else 1.0)
		elif absf(_lean) > 0.05:
			_fall_side = signf(_lean)
		return _fall_side * FALL_LEAN
	if _getup > 0.0:
		return _fall_side * FALL_LEAN * _getup / GETUP_S
	if p.grinding:
		return p.grind_lean
	if not p.on_snow:
		return 0.0
	var v := p.velocity.length()
	# A carve: over by the angle whose tangent is the turn's sideways acceleration over gravity, up to what
	# the edges hold (rider.gd's limit, which only a snowskate's reaches).
	var accel: float = minf(v * absf(p.turn), profile.edge_hold * G)
	var carve: float = signf(p.turn) * minf(atan2(accel, G), EDGE_MAX) * clampf(v / LEAN_V, 0.0, 1.0)
	# A skid: up off the slide, on the edge that holds it.
	var skid := _skid_of(p, right)
	if skid > 0.0:
		var across := p.velocity.dot(right)
		return lerpf(carve, -signf(across) * 0.35 * clampf(absf(across) / 2.0, 0.0, 1.0), skid)
	return carve


## 0 riding the plank's line .. 1 sliding across it or braking hard.
func _skid_of(p: Pose, right: Vector3) -> float:
	var v := p.velocity.length()
	if not p.on_snow or v < 1.5:
		return 0.0
	var share := smoothstep(0.25, 0.7, absf(p.velocity.dot(right)) / v)  # rider.gd's carve fades over about this
	return maxf(share, 0.8 if p.brake else 0.0)


## The yaws for this frame's stance: a boarder stands across the plank with the chest to one edge, and
## the shoulders open towards the way it is going, past the hips, with the head further round. Ridden
## switch that is the plank's tail. On foot every body faces the way it walks.
func _frame_for(p: Pose) -> void:
	if profile.stance == 0 or p.on_foot:
		_torso_yaw = 0.0
		_hips_yaw = 0.0
		_look_yaw = 0.0
		return
	var open: float = deg_to_rad(profile.shoulder_open_deg) * (-1.0 if p.riding_switch else 1.0)
	_torso_yaw = -profile.stance * (PI / 2.0 - open)
	_hips_yaw = -profile.stance * (PI / 2.0 - open * 0.4)
	var look := PI if p.riding_switch else 0.0
	_look_yaw = clampf(wrapf(look - _torso_yaw, -PI, PI), -1.4, 1.4)


## The pelvis up off the snow, back behind the feet towards the chest's far side, and the spine bent over;
## the head comes back up to look ahead.
func _at(w: PackedFloat64Array, y: float, back: float, pitch: float, spine: float) -> void:
	var at := Vector3(0.0, y, back).rotated(Vector3.UP, _hips_yaw)
	w[PELVIS_X] = at.x
	w[PELVIS_Y] = y
	w[PELVIS_Z] = at.z
	w[PELVIS_PITCH] = pitch
	w[SPINE_PITCH] = spine
	w[HEAD_PITCH] = -(pitch + spine) * 0.85


## The middle of a hand, as far out to its side, up and ahead of the chest. side -1 left, +1 right.
func _hand(w: PackedFloat64Array, side: float, out: float, y: float, ahead: float) -> void:
	_hand_at(w, side, Vector3(side * out, y, -ahead).rotated(Vector3.UP, _torso_yaw))


func _hand_at(w: PackedFloat64Array, side: float, at: Vector3) -> void:
	var i := HAND_LX if side < 0.0 else HAND_RX
	w[i] = at.x
	w[i + 1] = at.y
	w[i + 2] = at.z


func _hands(w: PackedFloat64Array, out: float, y: float, ahead: float) -> void:
	_hand(w, -1.0, out, y, ahead)
	_hand(w, 1.0, out, y, ahead)


## Bends the upper body against a lean to the right of `a` rad: over the plank's side when the chest is
## forward, over the toes or heels when it is across.
func _counter_lean(w: PackedFloat64Array, a: float) -> void:
	w[SPINE_ROLL] += a * cos(_torso_yaw)
	w[SPINE_PITCH] += a * sin(_torso_yaw)


## Riding along on the snow, the arms out in front. Poles trail behind the hands.
func _stand(w: PackedFloat64Array) -> void:
	w.fill(0.0)
	w[PELVIS_YAW] = _hips_yaw
	w[SPINE_YAW] = _torso_yaw - _hips_yaw
	w[HEAD_YAW] = _look_yaw
	w[POLE_ANGLE] = 0.5
	_at(w, 0.90 if profile.stance == 0 else 0.87, 0.06, 0.25, 0.10)
	if profile.stance == 0:
		_hands(w, 0.30, 1.02, 0.27)
	else:
		_hands(w, 0.34, 0.98, 0.14)


## What this frame's state wants. The first of these that holds sets the pose. It reads the Pose's flags, not rider.gd's
## mode(): the walker, the ghosts and capture.gd fill a Pose with no rider behind it. Down, a grind and a wall ride come in
## mode()'s order (a grind and a wall ride never hold together); the air comes before changing over and skins, which mode()
## puts first, so a rider on skins that drops off a curb takes the air's pose as any rider does.
func _choose(p: Pose, delta: float, right: Vector3) -> void:
	var w := _want
	_frame_for(p)
	if not p.on_snow:
		_last_air = p.air_s
	elif _last_air > 0.15:
		_last_air = 0.0
		_absorb = 1.0
	_absorb *= exp(-delta * 6.0)
	if _prone:
		_frame_prone()
	_stand(w)
	if _prone:
		_lying(w)
	elif p.fallen:
		_down(w, p)
	elif _getup > 0.0:
		_getting_up(w, p)
	elif p.on_foot:
		_on_foot(w, p)
	elif p.grinding:
		_at(w, 0.76, 0.08, 0.38, 0.12)
		_hands(w, 0.60, 1.12, 0.10)
		w[POLE_ANGLE] = 1.0
		_counter_lean(w, p.grind_lean * 0.6)
	elif p.wall_riding:
		var side := signf(-p.wall_normal.dot(right))  # + the wall on the right
		_at(w, 0.80, 0.06, 0.30, 0.10)
		# The soles are on the wall, so the rider's far side from it is up: that hand high, and the lower one
		# reaching in towards the wall.
		_hand(w, side, 0.45, 1.25, 0.10)
		_hand(w, -side, 0.50, 0.70, 0.10)
		w[POLE_ANGLE] = 1.0
	elif not p.on_snow and (p.air_s > AIR_POSE_S or p.popped or p.grab_name != ""):
		_in_air(w, p)
	elif p.changing:
		_changing_over(w)
	elif profile.on_skins():
		_skinning(w, p, delta)
	else:
		_on_snow(w, p, right)
	if p.rope_up != Vector3.ZERO and not (_prone or p.fallen or p.grinding or p.wall_riding):
		_on_the_web(w, p)
	w[PELVIS_Y] -= 0.16 * _absorb if not _prone else 0.0


## Changing over: bent to the plank, the hands down at it.
func _changing_over(w: PackedFloat64Array) -> void:
	_at(w, 0.62, 0.10, 0.85, 0.35)
	_hands(w, 0.20, 0.40, 0.20)
	w[POLE_ANGLE] = 1.3


## Walking on skins: upright, one ski slid ahead of the other by how far it has walked, and the hands swinging
## against the feet. Slipping back or standing still it holds where the stride had got to.
func _skinning(w: PackedFloat64Array, p: Pose, delta: float) -> void:
	_at(w, 0.93, 0.04, 0.12, 0.06)
	_stride_at = fmod(_stride_at + maxf(p.velocity.dot(p.heading), 0.0) * delta / STRIDE_M * TAU, TAU)
	var swing := sin(_stride_at) if p.tuck else 0.0
	w[STRIDE] = STRIDE_HALF * swing
	_hand(w, -1.0, 0.30, 1.02, 0.27 - 0.12 * swing)
	_hand(w, 1.0, 0.30, 1.02, 0.27 + 0.12 * swing)


## On its own feet: up straight, a foot swinging ahead as the other goes behind and the arms against them. On
## a wall, knees bent and toes in, a hand on each of the two holds it is between. Off the floor (a kerb, a wall let
## go of), the legs a little bent under it and the arms out.
func _on_foot(w: PackedFloat64Array, p: Pose) -> void:
	if not p.on_snow and not p.climbing:
		_at(w, 0.86, 0.04, 0.12, 0.05)
		_hands(w, 0.42, 1.10, 0.15)
		return
	if p.climbing:
		_at(w, 0.72, 0.02, 0.15, 0.05)
		_hand_at(w, -1.0, Vector3(-0.24, p.hold_l, -0.26))
		_hand_at(w, 1.0, Vector3(0.24, p.hold_r, -0.26))
		w[FOOT_LZ] = -0.14
		w[FOOT_RZ] = -0.14
		w[FOOT_LY] = 0.30 if p.hold_l > p.hold_r else 0.0
		w[FOOT_RY] = 0.30 if p.hold_r > p.hold_l else 0.0
		return
	_at(w, 0.93, 0.0, 0.05, 0.02)
	var swing := sin(p.step_phase)
	var up := cos(p.step_phase)
	w[FOOT_LZ] = -p.stride * swing
	w[FOOT_RZ] = p.stride * swing
	w[FOOT_LY] = p.step_lift * maxf(up, 0.0) * minf(p.stride * 8.0, 1.0)
	w[FOOT_RY] = p.step_lift * maxf(-up, 0.0) * minf(p.stride * 8.0, 1.0)
	_hand(w, -1.0, 0.26, 0.85, 0.05 + p.stride * swing * 0.6)
	_hand(w, 1.0, 0.26, 0.85, 0.05 - p.stride * swing * 0.6)


func _in_air(w: PackedFloat64Array, p: Pose) -> void:
	if p.grab_name != "":
		_grabbing(w, p)
	elif p.flip != 0.0:
		_at(w, 0.55, 0.12, 0.85, 0.35)
		_hands(w, 0.22, 0.62, 0.36)
		w[POLE_ANGLE] = 1.3
	elif p.popped and p.air_s < EXTEND_S:  # the legs still long from the push
		_at(w, 0.93, -0.02, -0.05, 0.0)
		_hands(w, 0.32, 1.34, 0.30)
		w[POLE_ANGLE] = 0.9
	else:
		_at(w, 0.74, 0.10, 0.30, 0.15)
		_hands(w, 0.42, 1.12, 0.12)
		w[POLE_ANGLE] = 1.0
	w[SPINE_YAW] -= p.spin * 0.45  # the shoulders lead the spin
	if _deck:
		_deck_in_air(w, p)


## A hand straight up the web from its shoulder, the free one in a grab. In the air with nothing else to
## do the legs hang long and the other arm goes out; on the snow, or in a trick, only that arm changes.
func _on_the_web(w: PackedFloat64Array, p: Pose) -> void:
	rope_hand = -float(grab_point(p.grab_name)[0]) if p.grab_name != "" else 1.0
	if not p.on_snow and p.grab_name == "" and p.flip == 0.0:
		if p.tuck:
			_at(w, 0.70, 0.08, 0.45, 0.25)
		else:
			_at(w, 0.84, 0.02, 0.05, 0.0)
		_hand(w, -rope_hand, 0.45, 0.95, 0.10)
		w[POLE_ANGLE] = 1.0
	var up: Vector3 = _rig.global_basis.inverse() * p.rope_up
	var shoulder := Vector3(rope_hand * SHOULDER_X, w[PELVIS_Y] + TRUNK_LENGTH, w[PELVIS_Z]).rotated(Vector3.UP, _torso_yaw)
	_hand_at(w, rope_hand, shoulder + up * (UPPER_ARM + FOREARM))


## The deck turning under the feet: it comes up clear of the snow, and the feet higher still, out of its way.
func _deck_in_air(w: PackedFloat64Array, p: Pose) -> void:
	if p.deck_turning:
		w[PLANK_LIFT] = DECK_LIFT
		w[FOOT_LIFT] = 0.14
		_at(w, 0.80, 0.10, 0.30, 0.15)


## Where a grab takes hold: [the hand (-1 left, +1 right), the point in the plank's frame]. The tip or nose
## takes the leading hand, the tail the trailing one, and the plain grab the trailing hand on the plank under
## the foot: a safety outside the ski, an indy on a board's toe edge between the bindings. On skis it is the
## right hand each time.
func grab_point(grab: String) -> Array:
	var stance: int = profile.stance
	var back_hand := -1.0 if stance < 0 else 1.0
	var half: float = GRAB_HALF[_shape]
	var on_ski := 0.13 if stance == 0 else 0.0
	if grab == profile.grab_tuck:
		var hand := back_hand if stance == 0 else -back_hand
		return [hand, Vector3(hand * on_ski, 0.03, -half)]
	if grab == profile.grab_brake:
		return [back_hand, Vector3(back_hand * on_ski, 0.03, half)]
	if stance == 0:
		return [back_hand, Vector3(back_hand * 0.19, 0.03, 0.05)]
	return [back_hand, Vector3(stance * 0.125, 0.03, 0.05)]


## A grab: the knees up and the plank tipped to bring the part it names to the hand, and the other arm out.
func _grabbing(w: PackedFloat64Array, p: Pose) -> void:
	var tip: float = GRAB_TIP[_shape]
	if p.grab_name == profile.grab_tuck:
		w[PLANK_PITCH] = tip
		w[PLANK_LIFT] = GRAB_LIFT[_shape]
		_at(w, 0.62, 0.12, 0.60, 0.30)
	elif p.grab_name == profile.grab_brake:
		w[PLANK_PITCH] = -tip
		w[PLANK_LIFT] = GRAB_LIFT[_shape]
		_at(w, 0.62, 0.20, 0.30, 0.15)
	else:
		w[PLANK_LIFT] = 0.25
		_at(w, 0.60, 0.15, 0.75, 0.45)
	var hold := grab_point(p.grab_name)
	var side: float = hold[0]
	if p.grab_name == profile.grab_brake:
		w[SPINE_YAW] += side * -0.4  # the shoulder back towards the tail
	_hand(w, -side, 0.48, 1.05, 0.12)
	w[POLE_ANGLE] = 1.1
	var plank := Transform3D(Basis.from_euler(Vector3(w[PLANK_PITCH], w[PLANK_YAW], 0.0)), Vector3(0.0, w[PLANK_LIFT], 0.0))
	_hand_at(w, side, plank * (hold[1] as Vector3))


func _on_snow(w: PackedFloat64Array, p: Pose, right: Vector3) -> void:
	var v := p.velocity.length()
	var skid := _skid_of(p, right)
	if p.charge > 0.0:
		var c := p.charge
		_at(w, lerpf(0.82, 0.60, c), lerpf(0.08, 0.18, c), lerpf(0.35, 0.65, c), lerpf(0.10, 0.30, c))
		_hands(w, 0.30, lerpf(0.95, 0.75, c), lerpf(0.10, -0.22, c))
		w[POLE_ANGLE] = 1.0
	elif p.manual:
		_manual(w, p)
	elif p.tuck and v > profile.skate_max:
		_tucked(w)
	elif skid > 0.0:
		_skidding(w, p, right, skid)
	# Over in a carve the legs give, the outside one long and the inside one bent, and the upper body stands
	# back up over them (angulation).
	var over := absf(_lean) / EDGE_MAX
	w[PELVIS_Y] -= 0.06 * over
	w[PELVIS_X] -= signf(_lean) * 0.05 * over * cos(_hips_yaw)
	_counter_lean(w, _lean * 0.35)


func _tucked(w: PackedFloat64Array) -> void:
	if profile.stance == 0:  # the hands ahead of the chin, the back flat, the poles under the arms
		_at(w, 0.60, 0.22, 0.75, 0.55)
		_hands(w, 0.10, 0.68, 0.58)
		w[POLE_ANGLE] = 1.5
	else:  # across a plank there is no folding flat: the world records' drag areas (README) say as much
		_at(w, 0.66, 0.16, 0.55, 0.35)
		_hands(w, 0.20, 0.82, 0.42)


## The deck's nose up and its tail on the snow, or the other way, with the weight over the end that's down.
func _manual(w: PackedFloat64Array, p: Pose) -> void:
	var nose_up := not p.manual_nose  # by the way it is going, which ridden switch is the deck's tail
	if p.riding_switch:
		nose_up = not nose_up
	var tip := deg_to_rad(MANUAL_DEG) * (1.0 if nose_up else -1.0)
	w[PLANK_PITCH] = tip
	w[PLANK_LIFT] = 0.41 * sin(absf(tip))
	w[PELVIS_Z] += 0.12 if nose_up else -0.12
	_hands(w, 0.55, 1.12, 0.05)


## Weight back against the slide, knees deep, the shoulders towards the way it is sliding. Skis braking
## with no slide in a wedge, the tails out.
func _skidding(w: PackedFloat64Array, p: Pose, right: Vector3, skid: float) -> void:
	_at(w, lerpf(w[PELVIS_Y], 0.76, skid), lerpf(0.06, 0.18, skid), 0.35, 0.15)
	var flat := Vector3(p.velocity.x, 0.0, p.velocity.z)
	var slip := clampf(p.heading.signed_angle_to(flat, Vector3.UP), -1.2, 1.2)
	w[SPINE_YAW] += slip * 0.5 * skid
	if profile.stance == 0 and p.brake and absf(p.velocity.dot(right)) < 0.3 * p.velocity.length():
		w[WEDGE] = 0.22


## Down on its side: the rig drawn in over the capsule so the body lies where the rider is, and raised off
## the snow by the body's own thickness. Curled up with the arms out. A board and a deck sit back instead.
func _down(w: PackedFloat64Array, p: Pose) -> void:
	if _sits_back(p):
		_sitting_back(w, p)
		return
	_at(w, 0.72, 0.14, 0.60, 0.35)
	_hand(w, -1.0, 0.38, 1.30, 0.28)
	_hand(w, 1.0, 0.46, 0.80, 0.10)
	w[POLE_ANGLE] = 1.2
	w[RIG_Y] = -0.75
	w[RIG_X] = -_fall_side * 0.18


## Coming up: knees deep and a hand on the snow, rolling back over the plank as the lean comes off. On a board or a
## deck the plank stays flat while the body comes up off the snow onto it, and a deck comes back under the feet.
func _getting_up(w: PackedFloat64Array, p: Pose) -> void:
	var t := _getup / GETUP_S
	if _sits_back(p):
		var down := w.duplicate()
		_sitting_back(down, p)
		_at(w, 0.58, 0.20, 0.70, 0.40)
		_hands(w, 0.40, 0.70, 0.30)
		for i in NUMBERS:
			w[i] = lerpf(w[i], down[i], t)
		w[PLANK_FLAT] = 1.0
		return
	_at(w, 0.58, 0.20, 0.70, 0.40)
	_hand(w, _fall_side, 0.46, lerpf(0.60, 0.25, t), 0.20)
	_hand(w, -_fall_side, 0.34, 0.90, 0.30)
	w[POLE_ANGLE] = 1.2
	w[RIG_Y] = -0.75 * t
	w[RIG_X] = -_fall_side * 0.18 * t


## Whether a crash sits back off a board or a deck: a body across the plank. On foot it falls as a skier does.
func _sits_back(p: Pose) -> bool:
	return profile.stance != 0 and not p.on_foot


## Down on a board or a deck: sat back off the heel edge and over onto the back, chin in, the arms out on the snow and
## the knees up, the plank flat on the snow at the feet (Burton's heelside fall, README). It is the same lean over the
## heading as a skier's, which across a plank is back, not sideways, so the body lies on its back to the heel side
## and the plank turns back flat. A deck has no bindings: it has left the feet on the snow and slid on ahead.
## The points are placed on the snow as the root will be once over, and turned into the rig's frame.
func _sitting_back(w: PackedFloat64Array, p: Pose) -> void:
	var roll := _roll(_fall_side * FALL_LEAN)
	var rig := roll.inverse() * Vector3(-_fall_side * SAT_PLANK, 0.0, 0.0)
	var to_snow := Transform3D(roll, Vector3.ZERO) * Transform3D(Basis(Vector3.UP, PI if p.riding_switch else 0.0), rig)
	var from_snow := to_snow.affine_inverse()
	var pelvis: Vector3 = from_snow * Vector3(_fall_side * SAT_PELVIS, 0.12, 0.0)
	w[PELVIS_X] = pelvis.x
	w[PELVIS_Y] = pelvis.y
	w[PELVIS_Z] = pelvis.z
	w[PELVIS_PITCH] = 0.20  # the trunk up off the snow by this, the spine's and the lean's 10°: about 30°, onto the elbows
	w[SPINE_PITCH] = 0.15
	w[HEAD_PITCH] = 0.45    # the chin in
	w[HEAD_YAW] = 0.0
	w[RIG_X] = rig.x
	w[RIG_Y] = rig.y
	w[RIG_Z] = rig.z
	w[PLANK_FLAT] = 1.0
	w[KNEE_UP] = 1.0
	var spine := _spine_transform(w)
	for side in [-1.0, 1.0]:  # each hand out from its shoulder, past it towards the head, on the snow
		var shoulder: Vector3 = to_snow * (spine * Vector3(side * SHOULDER_X, TRUNK_LENGTH, 0.0))
		var out: Vector3 = to_snow.basis * spine.basis.x * side
		out = Vector3(out.x, 0.0, out.z).normalized()
		var hand := shoulder + out * 0.40 + Vector3(_fall_side * 0.10, 0.0, 0.0)
		_hand_at(w, side, from_snow * Vector3(hand.x, 0.07, hand.z))
	if _deck:
		w[DECK_OUT] = DECK_SLIDE * (1.0 if p.riding_switch else -1.0)  # along the slide, which ridden switch is the deck's tail
		w[FOOT_LIFT] = -_top


## The root's lean over the heading, + to the right, as _place_root() turns it: in its own frame, before the turn.
func _roll(lean: float) -> Basis:
	return Basis(Vector3(cos(lean), -sin(lean), 0.0), Vector3(sin(lean), cos(lean), 0.0), Vector3.BACK)


func _frame_prone() -> void:
	_torso_yaw = 0.0
	_hips_yaw = 0.0
	_look_yaw = 0.0


## Flat on the mat, square to the lane, with the head where the sights are: 0.35 m up (biathlon.gd's
## EYE_Y_M) over the rider's own spot, so the rig is drawn back behind it and down to the mat. Up on the
## elbows over the rifle, toes down in the bindings; a board and a deck lie across, behind the feet.
func _lying(w: PackedFloat64Array) -> void:
	var back := 1.45
	_at(w, 0.13, -0.80, 1.50, -0.12)
	w[HEAD_PITCH] = -1.15
	w[HEAD_YAW] = 0.0
	w[PLANK_YAW] = profile.stance * PI / 2.0
	w[FOOT_LIFT] = 0.10
	w[FOOT_PITCH] = 1.0
	w[KNEE_DOWN] = 1.0
	w[ELBOW_DOWN] = 1.0
	w[RIG_Y] = -_ground_below
	w[RIG_Z] = back
	_hand_at(w, -1.0, Vector3(0.05, 0.21, -0.36 - back))
	_hand_at(w, 1.0, Vector3(0.10, 0.24, -0.12 - back))


## The pelvis, then the spine on it, in the rig's frame, from a row of numbers.
func _pelvis_transform(s: PackedFloat64Array) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(-s[PELVIS_PITCH], s[PELVIS_YAW], s[PELVIS_ROLL])),
			Vector3(s[PELVIS_X], s[PELVIS_Y], s[PELVIS_Z]))


func _spine_transform(s: PackedFloat64Array) -> Transform3D:
	return _pelvis_transform(s) * Transform3D(Basis.from_euler(Vector3(-s[SPINE_PITCH], s[SPINE_YAW], s[SPINE_ROLL])), Vector3.ZERO)


## Sets every joint from the row, the feet and hands by two-bone IK.
func _apply(p: Pose) -> void:
	var s := _now
	_rig.position = Vector3(s[RIG_X], s[RIG_Y], s[RIG_Z])
	_rig.rotation = Vector3(0.0, (PI if p.riding_switch else 0.0) + _yaw_ease, 0.0)
	_plank.position = Vector3(0.0, s[PLANK_LIFT], 0.0)
	# Down off a board or a deck the plank turns back by the lean, flat on the snow. Ridden switch the rig is turned
	# round, and the lean with it.
	_plank.rotation = Vector3(s[PLANK_PITCH], s[PLANK_YAW], _lean * s[PLANK_FLAT] * (-1.0 if p.riding_switch else 1.0))
	var plank_xf := _plank.transform
	var pelvis_xf := _pelvis_transform(s)
	_pelvis.transform = pelvis_xf
	_spine.rotation = Vector3(-s[SPINE_PITCH], s[SPINE_YAW], s[SPINE_ROLL])
	var spine_xf := pelvis_xf * _spine.transform
	_neck.rotation = Vector3(-s[HEAD_PITCH], s[HEAD_YAW], 0.0)
	if _deck:
		_pose_deck(p, s)
	# The way up off the snow in the rig's frame, which the knees go towards when they come up.
	var sky := (_roll(_lean) * _rig.basis).inverse() * Vector3.UP
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_leg(i, side, s, plank_xf, pelvis_xf, p.on_foot, sky)
		_arm(i, side, s, spine_xf)


## A leg from the hip to its ankle on the plank, or on foot to its ankle under the hip with the toes ahead.
func _leg(i: int, side: float, s: PackedFloat64Array, plank_xf: Transform3D, pelvis_xf: Transform3D, on_foot: bool, sky: Vector3) -> void:
	var wedge := s[WEDGE] * side
	if not _skis.is_empty():
		_skis[i].rotation = Vector3(0.0, wedge, 0.0)
		_skis[i].position = Vector3(side * (0.13 + s[WEDGE] * 0.4), 0.0, side * s[STRIDE])
	var at := Vector3(side * WALK_FEET, ANKLE_Y, BOOT_BACK) if on_foot else _foot_rest[i]
	var rest := at + Vector3(side * s[WEDGE] * 0.4, s[FOOT_LIFT] + s[FOOT_LY + 2 * i], side * s[STRIDE] + s[FOOT_LZ + 2 * i])
	var foot_basis := plank_xf.basis * Basis(Vector3.UP, (0.0 if on_foot else _foot_yaw[i]) + wedge)
	var ankle: Vector3 = plank_xf * rest
	var hip: Vector3 = pelvis_xf * Vector3(side * HIP_WIDTH / 2.0, 0.0, 0.0)
	var toes := (foot_basis * Vector3.FORWARD).slide(Vector3.UP)
	var pole := toes.lerp(Vector3.DOWN, s[KNEE_DOWN]).lerp(sky, s[KNEE_UP]) + pelvis_xf.basis.x * side * 0.12
	var knee := _middle(hip, ankle, THIGH, SHIN, pole)
	var end := knee + (ankle - knee).limit_length(SHIN)
	var thigh_xf := Transform3D(_bone(knee - hip, pole), hip)
	_thigh[i].transform = pelvis_xf.affine_inverse() * thigh_xf
	var shin_xf := Transform3D(_bone(end - knee, pole), knee)
	_shin[i].transform = thigh_xf.affine_inverse() * shin_xf
	var boot_xf := Transform3D(foot_basis * Basis(Vector3.RIGHT, -s[FOOT_PITCH]), end)
	_boot[i].transform = shin_xf.affine_inverse() * boot_xf


func _arm(i: int, side: float, s: PackedFloat64Array, spine_xf: Transform3D) -> void:
	var shoulder: Vector3 = spine_xf * Vector3(side * SHOULDER_X, TRUNK_LENGTH, 0.0)
	var k := HAND_LX if i == 0 else HAND_RX
	var hand := Vector3(s[k], s[k + 1], s[k + 2])
	var hang := spine_xf.basis * Vector3(side * 0.5, -1.0, 0.5)
	var pole := hang.lerp(Vector3(side * 0.6, -1.0, 0.0), s[ELBOW_DOWN])
	var reach := FOREARM + HAND_LENGTH * 0.5  # to the middle of the hand, which goes where the pose says
	var elbow := _middle(shoulder, hand, UPPER_ARM, reach, pole)
	var upper_xf := Transform3D(_bone(elbow - shoulder, pole), shoulder)
	_upper[i].transform = spine_xf.affine_inverse() * upper_xf
	var fore_xf := Transform3D(_bone(hand - elbow, pole), elbow)
	_fore[i].transform = upper_xf.affine_inverse() * fore_xf
	if not _pole.is_empty():
		var a := s[POLE_ANGLE]
		var yaw := _torso_yaw if not _prone else 0.0
		var d := Vector3(side * 0.08, -cos(a), sin(a)).rotated(Vector3.UP, yaw)
		_pole[i].transform = Transform3D(_bone(d, Vector3.FORWARD), fore_xf * Vector3(0.0, -FOREARM - HAND_LENGTH * 0.5, 0.0))
		_pole[i].visible = s[ELBOW_DOWN] < 0.5 and not (_carried and _carried.visible)  # left stuck in the snow beside the mat, or on the back


## The middle joint of a limb from a to b with bones l1 and l2, bent towards pole.
func _middle(a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to := b - a
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var dir := to.normalized() if to.length() > 1e-4 else Vector3.DOWN
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var off := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var side := pole - dir * pole.dot(dir)
	if side.length() < 1e-4:
		side = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK)
	return a + dir * along + side.normalized() * off


## A bone's frame: it hangs along -y towards `along`, with -z towards `front`.
func _bone(along: Vector3, front: Vector3) -> Basis:
	var y := -along.normalized()
	var z := -(front - y * front.dot(y))
	if z.length() < 1e-4:
		z = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK)
	z = z.normalized()
	return Basis(y.cross(z), y, z)


## The deck's turn apart from the rider: under the feet, then about its long axis. Its lift and a manual's
## tip are the plank's; a crash slides it out from under the feet.
func _pose_deck(p: Pose, s: PackedFloat64Array) -> void:
	var yaw := p.deck_rest_yaw + p.deck_yaw
	_deck.basis = Basis(Vector3.UP, -yaw) * Basis(Vector3.FORWARD, p.deck_roll * profile.stance)
	_deck.position = Vector3(0.0, 0.0, s[DECK_OUT])


## The joints a pose can be read by, in radians. Flexes grow from 0 at a straight limb.
func angles() -> Dictionary:
	var out := {"lean": _lean, "spine_pitch": -_spine.rotation.x, "spine_yaw": _spine.rotation.y, "spine_roll": _spine.rotation.z,
			"pelvis_pitch": -_pelvis.rotation.x, "pelvis_yaw": _pelvis.rotation.y, "head_pitch": -_neck.rotation.x,
			"head_yaw": _neck.rotation.y, "plank_pitch": _plank.rotation.x, "plank_yaw": _plank.rotation.y,
			"rig_yaw": _rig.rotation.y, "pelvis_y": _pelvis.position.y}
	for i in 2:
		var tag := "_l" if i == 0 else "_r"
		out["hip" + tag] = (-_thigh[i].basis.y).angle_to(Vector3.DOWN)
		out["knee" + tag] = (-_shin[i].basis.y).angle_to(Vector3.DOWN)
		out["shoulder" + tag] = (-_upper[i].basis.y).angle_to(Vector3.DOWN)
		out["elbow" + tag] = (-_fore[i].basis.y).angle_to(Vector3.DOWN)
	return out


## A joint by name (Pelvis, HipL, KneeR, WristL ...), for the biathlon's rifle (ride_mode.gd) and for a test.
func joint(joint_name: String) -> Node3D:
	return find_child(joint_name, true, false)


## The middle of the head and of a hand (side -1 left, +1 right), in world space.
func head_position() -> Vector3:
	return _neck.global_transform * Vector3(0.0, NECK_LENGTH * 0.5 + HEAD_LENGTH / 2.0, 0.0)


func hand_position(side: float) -> Vector3:
	return _fore[0 if side < 0.0 else 1].global_transform * Vector3(0.0, -FOREARM - HAND_LENGTH * 0.5, 0.0)


## A point of the plank, in world space: x across it, z along it, nose at -z, from where the feet stand.
func plank_position(at: Vector3) -> Vector3:
	return _plank.global_transform * at


## The ankle's rest on the plank (side -1 left, +1 right), and where the ankle is, in world space.
func foot_rest_position(side: float) -> Vector3:
	return _plank.global_transform * (_foot_rest[0 if side < 0.0 else 1] + Vector3(0.0, 0.0, side * _now[STRIDE]))


func ankle_position(side: float) -> Vector3:
	return _boot[0 if side < 0.0 else 1].global_position


## Spray thrown up behind skis planing on water, and a splash when the rider goes in.
func _build_water_fx() -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.06
	drop.height = 0.12
	drop.radial_segments = 6
	drop.rings = 3
	var foam := _paint(Color(0.93, 0.96, 1.0))
	for k in 2:
		var p := CPUParticles3D.new()
		p.mesh = drop
		p.material_override = foam
		p.local_coords = false
		p.gravity = Vector3(0.0, -G, 0.0)
		if k == 0:
			p.amount = 60
			p.lifetime = 0.6
			p.direction = Vector3(0.0, 1.0, 1.5)  # up and back: the figure looks along -z
			p.spread = 20.0
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 4.5
			p.emitting = false
			add_child(p)
			_spray = p
		else:
			p.amount = 120
			p.lifetime = 1.2
			p.one_shot = true
			p.explosiveness = 0.9
			p.direction = Vector3.UP
			p.spread = 50.0
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 6.0
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.5
			p.emitting = false
			p.position.y = 0.3
			add_child(p)
			_splash = p


func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scaled := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scaled
	parent.add_child(mi)


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 12
	m.rings = 3
	return m


func _cylinder(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 8
	m.rings = 1
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2.0 * r
	m.radial_segments = 16
	m.rings = 8
	return m
