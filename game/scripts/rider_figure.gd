extends Node3D
## Visual articulated rider figure on skis, a snowboard, a splitboard, or a snowskate deck.
##
## Physics and collision stay on the rider body (`rider.gd`). Each physics frame the caller hands this
## figure a [Pose] snapshot of the current motion state. The figure holds no reference back to the
## rider and creates no colliders, so nothing it does can affect physics or the chase camera ray.
##
## Every pose is represented as a packed row of scalar channels (see the channel enum below) covering
## pelvis placement, spine and head angles, plank orientation, and hand targets. Each frame picks target
## channel values for the current state, blends smoothly toward them over [constant BLEND_S], and solves
## two-bone inverse kinematics for the legs and arms so feet stay planted on the plank and grabbed hands
## stay on the target edge.
##
## Coordinate conventions: this root node faces `-Z` along the heading and rolls with carve or fall lean.
## The child `Rig` node rotates 180 degrees when riding switch so `-Z` in rig space always points toward
## the plank nose. Limb bones hang along their joint's `-Y` axis with `-Z` facing forward.

## Snapshot of one physics frame passed from a rider, walker, or ghost to [method pose].
## Filled by the caller and treated as read-only by this figure.
class Pose:
	## Unit horizontal direction the rider is facing or traveling.
	var heading := Vector3.FORWARD
	## World-space linear velocity in m/s.
	var velocity := Vector3.ZERO
	## Surface normal under the rider when grounded.
	var ground_normal := Vector3.UP
	## Target up vector the body aligns with while airborne.
	var spot_up := Vector3.UP
	## Outward normal of the wall during a wall ride, or [constant Vector3.ZERO].
	var wall_normal := Vector3.ZERO
	## True when grounded on snow or walkable terrain.
	var on_snow := false
	## True while planing across water, enabling wake spray particles.
	var on_water := false
	## True once sunk in deep water, triggering a one-shot splash burst.
	var sunk := false
	## True while holding an aerodynamic tuck or striding forward on skins.
	var tuck := false
	## True while braking.
	var brake := false
	## True while down after a crash.
	var fallen := false
	## True while grinding a rail or ledge.
	var grinding := false
	## True while riding along a vertical wall.
	var wall_riding := false
	## True when riding tail-first on a board or deck.
	var riding_switch := false
	## True while balancing a snowskate manual.
	var manual := false
	## True when a manual balances on the leading end (nose manual) rather than the tail.
	var manual_nose := false
	## True when the current jump began from an intentional pop.
	var popped := false
	## Normalized steering input in `[-1, 1]`, positive to the right.
	var steer := 0.0
	## Instantaneous yaw rate in rad/s from steering at the current speed, positive to the right.
	var turn := 0.0
	## Jump crouch charge progress in `[0, 1]`.
	var charge := 0.0
	## Time spent continuously airborne in seconds.
	var air_s := 0.0
	## Forward flip pitch angle while airborne in radians, positive pitching forward.
	var air_pitch := 0.0
	## Spin input from -1 (left) to +1 (right). Airborne it turns the rider; on snow while a jump charges, the shoulders and
	## arms wind up against it.
	var spin := 0.0
	## Active flip input while airborne.
	var flip := 0.0
	## Name of the currently held grab as defined on the rider profile, or empty.
	var grab_name := ""
	## Balance lean angle while grinding in radians, positive to the right.
	var grind_lean := 0.0
	## Snowskate deck roll angle in radians about its long axis (positive for kickflip).
	var deck_roll := 0.0
	## Snowskate deck yaw angle in radians during an airborne shove-it.
	var deck_yaw := 0.0
	## Resting snowskate deck yaw offset in radians after an odd shove-it rotation.
	var deck_rest_yaw := 0.0
	## True while a snowskate deck still has remaining flip or shove-it rotation in the air.
	var deck_turning := false
	## True while transitioning between climbing skins and downhill mode.
	var changing := false
	## True when walking or climbing on foot with the plank carried on the back.
	var on_foot := false
	## Half-stride fore-aft swing amplitude in meters while walking on foot.
	var stride := 0.0
	## Walking gait phase in radians controlling left/right foot swing.
	var step_phase := 0.0
	## Peak foot clearance height in meters during a walking step.
	var step_lift := 0.0
	## True while climbing a building facade or mantling onto a ledge.
	var climbing := false
	## Height in meters above the soles for the left hand climbing hold.
	var hold_l := 0.0
	## Height in meters above the soles for the right hand climbing hold.
	var hold_r := 0.0
	## Unit vector from the holding hand toward an active web anchor, or [constant Vector3.ZERO].
	var rope_up := Vector3.ZERO


## Rider stature in meters. Segment fractions below follow Drillis and Contini (1966), as tabulated
## in Winter's Biomechanics and Motor Control of Human Movement (Figure 4.1).
const H := 1.75
## Head height from chin to crown in meters.
const HEAD_LENGTH := 0.130 * H
## Neck height from shoulder line to chin in meters.
const NECK_LENGTH := (0.870 - 0.818) * H
## Trunk length from hip line to shoulder line in meters.
const TRUNK_LENGTH := (0.818 - 0.530) * H
## Half shoulder width from spine centerline to shoulder joint in meters.
const SHOULDER_X := 0.129 * H
## Torso chest width in meters.
const CHEST_WIDTH := 0.174 * H
## Distance between left and right hip joints in meters.
const HIP_WIDTH := 0.191 * H
## Upper arm length from shoulder to elbow in meters.
const UPPER_ARM := 0.186 * H
## Forearm length from elbow to wrist in meters.
const FOREARM := 0.146 * H
## Hand length from wrist to fingertips in meters.
const HAND_LENGTH := 0.108 * H
## Thigh length from hip to knee in meters.
const THIGH := (0.530 - 0.285) * H
## Shin length from knee to ankle in meters.
const SHIN := (0.285 - 0.039) * H
## Ankle height above the sole in meters.
const ANKLE_Y := 0.039 * H
## Foot length from heel to toe in meters.
const FOOT_LENGTH := 0.152 * H
## Foot width in meters.
const FOOT_WIDTH := 0.055 * H

## Standard gravity in m/s^2 used for carve lean angle and particle fall.
const G := 9.81
## Time in seconds for pose blending to cover 95 percent of a transition.
const BLEND_S := 0.15
## Exponential blend rate corresponding to [constant BLEND_S].
const BLEND_RATE := 3.0 / BLEND_S
## Exponential smoothing rate in 1/s for body carve lean so steering chatter does not shake the figure.
const LEAN_RATE := 12.0
## Exponential smoothing rate in 1/s for aligning the figure up vector with the snow normal.
const UP_RATE := 12.0
## Single-frame heading jump threshold in radians above which the visual yaw eases instead of snapping.
const SNAP_RAD := 0.2
## Maximum carve lean angle in radians (about 50 degrees).
const EDGE_MAX := 0.87
## Speed in m/s below which carve lean fades out into an upright pivot.
const LEAN_V := 12.0
## Roll lean angle in radians when lying fallen on the snow.
const FALL_LEAN := 1.4
## Duration in seconds of the recovery pose after standing back up from a fall.
const GETUP_S := 0.5
## Time in seconds after a jump pop during which the legs stay extended.
const EXTEND_S := 0.2
## Minimum airtime in seconds before switching to airborne poses, filtering small terrain bumps.
const AIR_POSE_S := 0.1
## Vertical blend factor mixed into the web hang axis so it never becomes collinear with heading.
const HANG_UP := 0.25
## Pivot height in meters above the soles when swinging beneath a web line.
const HANG_Y := 1.0
## Pitch angle in degrees for a snowskate manual.
const MANUAL_DEG := 12.0
## Vertical lift in meters applied to a snowskate deck while flipping or spinning in the air.
const DECK_LIFT := 0.25
## Horizontal offset in meters placing the ankle behind the foot center.
const BOOT_BACK := 0.083
## Distance in meters along the plank from foot center to the tip or tail grab point, keyed by shape.
const GRAB_HALF := {"ski": 0.72, "snowboard": 0.68, "snowskate": 0.36}
## Plank pitch angle in radians used to bring the tip or tail into reach during a grab, keyed by shape.
const GRAB_TIP := {"ski": 0.95, "snowboard": 0.80, "snowskate": 0.50}
## Knee tuck lift in meters during tip or tail grabs, keyed by shape.
const GRAB_LIFT := {"ski": 0.15, "snowboard": 0.15, "snowskate": 0.38}
## Maps variant profile kinds to one of the three base plank geometries (`ski`, `snowboard`, `snowskate`).
const SHAPE_OF := {"splitboard": "snowboard", "skins": "ski"}
## Travel distance in meters per full left-right touring stride on climbing skins.
const STRIDE_M := 0.88
## Maximum fore-aft ski slide offset in meters during a climbing-skin stride.
const STRIDE_HALF := 0.22
## Accent color for climbing skin plush, tip loops, and tail clips.
const SKIN_COLOR := Color(0.10, 0.36, 0.85)
## Lateral offset in meters placing a fallen board or deck flat on the toe side of the capsule.
const SAT_PLANK := 0.30
## Lateral offset in meters placing the pelvis on the heel side during a heelside fall.
const SAT_PELVIS := 0.25
## Distance in meters a loose snowskate deck slides ahead of the rider during a fall.
const DECK_SLIDE := 1.1
## Half stance width in meters between ankles when walking on foot.
const WALK_FEET := 0.12
## Half the spacing between the skis' centre lines on snow (m): 35 cm apart, a little over the 33 cm between the hip
## joints. snow_contact.gd lays its two grooves at the same.
const SKI_X := 0.175
## The same in the air and just after a landing (m): 40 cm, a wider base to come down on.
const SKI_X_AIR := 0.20
## How far ahead of the outside ski the inside one runs at [constant EDGE_MAX] (m).
const TIP_LEAD := 0.14
## How far beyond its ski's centre line a safety grab's hand takes the outside edge (m).
const SAFETY_OUT := 0.06
## How far the shoulders and arms wind up against a spin while a jump charges with a spin key held (rad, at full charge).
const WINDUP := 0.9
## The extra twist the other way, into the spin, as they whip through off the lip (rad), gone by [constant WHIP_S] s.
const WHIP := 0.6
const WHIP_S := 0.35
## Seconds a grab is held to reach its full tweak.
const TWEAK_S := 1.2
## Vertical height in meters from pack anchor ([constant CARRY_Y]) to the crossed tips of an A-frame ski carry.
const A_TOP := 1.10
## Lateral offset in meters for each ski tail in an A-frame back carry.
const A_TAIL := 0.40
## Backward pitch angle in radians tilting an A-frame ski carry behind the head.
const A_BACK := 0.12
## Spine height in meters where carried gear attaches to the back.
const CARRY_Y := TRUNK_LENGTH * 0.45
## Vertical offset in meters from [constant CARRY_Y] to a horizontally strapped snowboard or snowskate.
const ACROSS_Y := -0.16

## Channel indices into the internal pose state arrays blended each frame.
enum {
	PELVIS_X, PELVIS_Y, PELVIS_Z, PELVIS_PITCH, PELVIS_YAW, PELVIS_ROLL,
	SPINE_PITCH, SPINE_YAW, SPINE_ROLL, HEAD_PITCH, HEAD_YAW,
	PLANK_LIFT, PLANK_PITCH, PLANK_YAW, WEDGE, FOOT_LIFT, FOOT_PITCH, KNEE_DOWN,
	HAND_LX, HAND_LY, HAND_LZ, HAND_RX, HAND_RY, HAND_RZ, ELBOW_DOWN, POLE_ANGLE,
	RIG_X, RIG_Y, RIG_Z, STRIDE, FOOT_LY, FOOT_LZ, FOOT_RY, FOOT_RZ,
	PLANK_FLAT, KNEE_UP, DECK_OUT, PLANK_ROLL, SKI_HALF, CARVE, CROSS, NUMBERS,
}

## Active rider profile resource driving equipment geometry, stance, and colors.
var profile: Resource
## Collision capsule radius in meters used to offset the figure onto walls during wall rides.
var body_radius := 0.3
## Hand side currently holding a web line (`-1.0` left, `+1.0` right), preferring the hand free of any grab.
var rope_hand := 1.0

var _shape := "ski"         # base geometry kind: "ski", "snowboard", or "snowskate"
var _top := 0.03            # plank top surface height above snow in meters
var _stride_at := 0.0       # climbing-skin stride phase in radians

var _rig: Node3D
var _plank: Node3D          # skis, snowboard, or snowskate root
var _skis: Array[Node3D] = []
var _deck: Node3D           # snowskate deck rotated independently of the feet
var _pelvis: Node3D
var _spine: Node3D
var _neck: Node3D
var _thigh: Array[Node3D] = []  # [left, right]
var _shin: Array[Node3D] = []
var _boot: Array[Node3D] = []
var _upper: Array[Node3D] = []
var _fore: Array[Node3D] = []
var _pole: Array[Node3D] = []
var _foot_rest: Array[Vector3] = []  # resting ankle positions in plank space
var _foot_yaw: Array[float] = []

var _want := PackedFloat64Array()
var _now := PackedFloat64Array()
var _last := Pose.new()
var _posed_on := -1         # physics frame index of the last external pose() call
var _unposed := 0           # autonomous blend frames elapsed while caller is paused
var _spray: CPUParticles3D
var _splash: CPUParticles3D
var _splashed := false
var _lean := 0.0
var _up := Vector3.UP
var _wall_lean := 0.0       # blend weight toward wall-ride orientation in [0, 1]
var _hang := 0.0            # blend weight toward web-hanging orientation in [0, 1]
var _ease := Vector3.ZERO   # visual offset eased to zero after a snap (such as locking onto a rail)
var _yaw_ease := 0.0        # visual yaw offset eased to zero after a sudden heading change
var _plank_heading := Vector3.ZERO  # plank nose direction from the previous frame
var _prone := false
var _ground_below := 0.0    # meters the body is held above the mat while lying prone
var _fall_side := 1.0       # side the rider fell onto (-1 left, +1 right)
var _was_fallen := false
var _getup := 0.0           # remaining get-up animation time in seconds
var _last_air := 0.0
var _absorb := 0.0          # landing compression weight, 1.0 on touchdown and decaying over time
var _grab_s := 0.0          # seconds the grab under way has been held
var _grab_was := ""         # the grab held at the last pose
var _torso_yaw := 0.0       # chest yaw relative to plank nose for the current frame
var _hips_yaw := 0.0        # pelvis yaw relative to plank nose for the current frame
var _look_yaw := 0.0        # head yaw relative to chest looking along travel direction
var _carried: Node3D        # plank geometry mounted on the back when on foot
var _snap_next := false     # when true, the next visible pose() applies immediately without blending


## Builds the articulated body, equipment meshes, and water particle effects for [param prof].
##
## Constructs skis with poles, a snowboard or splitboard with bindings (front +15 degrees, rear
## -6 degrees off perpendicular), or a 21.6 by 82.6 cm snowskate deck with kicked nose and tail.
## Climbing-skin profiles add plush undersides, tip loops, and tail clips to the skis.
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
		for x in [-SKI_X, SKI_X]:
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


# Adds climbing-skin geometry under and over a ski: plush base, upturned tip loop, and tail clip strap.
# Ski base and tip parts come first as children of the ski node, followed by these skin meshes.
func _build_skin(ski: Node3D, size: Vector2) -> void:
	var skin := _paint(SKIN_COLOR)
	_part(ski, _box(Vector3(size.x * 0.8, 0.006, size.y * 0.92)), skin, Vector3(0.0, 0.0, -0.1))
	var tip := Basis.from_euler(Vector3(0.45, 0.0, 0.0))  # matches the ski tip tilt created in build()
	_part(ski, _box(Vector3(size.x + 0.012, 0.012, 0.025)), skin, Vector3(0.0, 0.05, -0.14 - size.y / 2.0) + tip * Vector3(0.0, 0.016, -0.035), Vector3(0.45, 0.0, 0.0))
	var tail := -0.1 + size.y / 2.0
	_part(ski, _box(Vector3(size.x * 0.5, 0.008, 0.16)), skin, Vector3(0.0, 0.034, tail - 0.08))
	_part(ski, _box(Vector3(size.x * 0.5, 0.038, 0.008)), skin, Vector3(0.0, 0.019, tail + 0.004))


# Computes the resting ankle offset and yaw on the plank for one foot (-1 left, +1 right).
func _rest_foot(side: float, top: float) -> void:
	var yaw := 0.0
	var at := Vector3(side * SKI_X, top + ANKLE_Y, 0.0)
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


## Copies the current blended pose state from [param was] so swapping profiles transitions seamlessly.
func carry_from(was: Node3D) -> void:
	_now = was._now.duplicate()
	_up = was._up
	_lean = was._lean
	_plank_heading = was._plank_heading
	_stride_at = was._stride_at


## Toggles back-carry mode for walking and climbing on foot.
##
## When [param on] is true, hides the underfoot plank and ski poles and displays the pack-mounted carry
## geometry on the spine.
func carry_plank(on: bool) -> void:
	if on and _carried == null:
		_build_carried()
	for c in _plank.get_children():
		c.visible = not on
	if _carried:
		_carried.visible = on


# Builds back-mounted gear cleared from the chase camera sightline to the head and chest: an A-frame
# carry for skis or splitboard halves (poles strapped outside), or a horizontal carry for a board/deck.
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


## Resets smoothing state after a teleport or respawn so the next visible [method pose] snaps immediately.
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
	_grab_s = 0.0
	_grab_was = ""
	_snap_next = true


## Adds a visual translation offset in meters that decays smoothly to zero, hiding sudden body snaps
## such as locking onto a rail or aligning to a climbing bay.
func ease_by(offset: Vector3) -> void:
	_ease += offset


## Transitions the figure into or out of a prone shooting posture on a biathlon mat.
##
## Because the rider physics body is paused while prone, the figure keeps blending from its last
## [Pose] inside `_physics_process` while lowered by [param ground_below] meters to rest on the mat.
func lie_down(down: bool, ground_below := 0.0) -> void:
	_prone = down
	_ground_below = ground_below
	_unposed = 0


func _physics_process(delta: float) -> void:
	if _posed_on == Engine.get_physics_frames() or _unposed > 30:  # 30 frames finish any blend
		return
	var unposed := _unposed + 1
	var held_s := _grab_s
	pose(_last, delta)
	_grab_s = held_s  # a paused rider's grab grows no further
	_posed_on = -1
	_unposed = unposed


## Updates the root orientation, blends pose channels toward [param p], solves limb IK, and drives
## water particle emitters for a physics step of [param delta] seconds.
func pose(p: Pose, delta: float) -> void:
	_last = p
	_posed_on = Engine.get_physics_frames()
	_unposed = 0
	if not is_visible_in_tree():  # hidden rival or walker placed before being shown
		return
	if _snap_next:  # honor reset() even if it occurred while hidden
		delta = 1.0
		_snap_next = false
	var held := "" if p.on_snow else p.grab_name
	_grab_s = _grab_s + delta if held != "" and held == _grab_was else 0.0
	_grab_was = held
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


# Orients and offsets the root node from surface normals, flips, wall rides, web hangs, and carve lean.
# Returns the rider's horizontal right vector before air pitch.
func _place_root(p: Pose, delta: float) -> Vector3:
	var n := p.ground_normal if p.on_snow else p.spot_up
	# On a wall the figure leans out from it, placing its soles on the wall instead of a radius away.
	if p.wall_riding:
		n = p.wall_normal.lerp(Vector3.UP, 0.35).normalized()
	# Off the snow on a web the body hangs along the line, with feet swinging beneath the holding hand.
	var hanging := not p.on_snow and p.rope_up.y > 0.0
	if hanging:
		n = p.rope_up.lerp(Vector3.UP, HANG_UP).normalized()
	_hang = lerpf(_hang, 1.0 if hanging else 0.0, 1.0 - exp(-delta * UP_RATE))
	_wall_lean = lerpf(_wall_lean, 1.0 if p.wall_riding else 0.0, 1.0 - exp(-delta * UP_RATE))
	_up = _up.lerp(n, 1.0 - exp(-delta * UP_RATE)).normalized()
	var fwd := (p.heading - _up * p.heading.dot(_up)).normalized()
	var up := _up
	var right := fwd.cross(up)
	if not p.on_snow and p.air_pitch != 0.0:  # airborne flip rotation about the lateral axis
		var f := fwd
		fwd = f * cos(p.air_pitch) - up * sin(p.air_pitch)
		up = up * cos(p.air_pitch) + f * sin(p.air_pitch)
	if _was_fallen and not p.fallen:
		_getup = GETUP_S
	_was_fallen = p.fallen
	_getup = maxf(_getup - delta, 0.0)
	var lean := _lean_for(p, right)
	_lean = lerpf(_lean, lean, 1.0 - exp(-delta * LEAN_RATE))
	_ease *= exp(-delta * UP_RATE)  # ease out visual translation snap over time
	position = _ease - p.wall_normal * body_radius * _wall_lean + (Vector3.UP - _up) * HANG_Y * _hang
	global_basis = Basis.looking_at(fwd, up * cos(_lean) + fwd.cross(up) * sin(_lean))
	# Smooth out sudden heading snaps (such as landing alignment or crash slide rotation).
	var nose := p.heading * (-1.0 if p.riding_switch else 1.0)
	if _plank_heading != Vector3.ZERO:
		var step := _plank_heading.signed_angle_to(nose, Vector3.UP)
		if absf(step) > SNAP_RAD:
			_yaw_ease -= step
	_plank_heading = nose
	_yaw_ease *= exp(-delta * BLEND_RATE)
	return right


# Computes target roll lean angle about the heading in radians, positive to the right.
func _lean_for(p: Pose, right: Vector3) -> float:
	if p.fallen:
		if _sits_back(p):  # boards and decks fall back onto the heel side regardless of prior lean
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
	# Carve lean balances lateral centripetal acceleration against gravity up to the profile edge limit.
	var accel: float = minf(v * absf(p.turn), profile.edge_hold * G)
	var carve: float = signf(p.turn) * minf(atan2(accel, G), EDGE_MAX) * clampf(v / LEAN_V, 0.0, 1.0)
	# When skidding or braking, shift lean uphill against the sideways slip.
	var skid := _skid_of(p, right)
	if skid > 0.0:
		var across := p.velocity.dot(right)
		return lerpf(carve, -signf(across) * 0.35 * clampf(absf(across) / 2.0, 0.0, 1.0), skid)
	return carve


# Returns skid intensity in [0, 1], from clean carving (0) to sideways sliding or hard braking (1).
func _skid_of(p: Pose, right: Vector3) -> float:
	var v := p.velocity.length()
	if not p.on_snow or v < 1.5:
		return 0.0
	var share := smoothstep(0.25, 0.7, absf(p.velocity.dot(right)) / v)
	return maxf(share, 0.8 if p.brake else 0.0)


# Computes torso, hip, and head yaw offsets for the current stance, facing forward on skis, on foot, or prone.
func _frame_for(p: Pose) -> void:
	if profile.stance == 0 or p.on_foot or _prone:
		_torso_yaw = 0.0
		_hips_yaw = 0.0
		_look_yaw = 0.0
		return
	var open: float = deg_to_rad(profile.shoulder_open_deg) * (-1.0 if p.riding_switch else 1.0)
	_torso_yaw = -profile.stance * (PI / 2.0 - open)
	_hips_yaw = -profile.stance * (PI / 2.0 - open * 0.4)
	var look := PI if p.riding_switch else 0.0
	_look_yaw = clampf(wrapf(look - _torso_yaw, -PI, PI), -1.4, 1.4)


# Sets pelvis height, rear setback along the hip frame, pelvic/spinal pitch, and compensating head pitch.
func _at(w: PackedFloat64Array, y: float, back: float, pitch: float, spine: float) -> void:
	var at := Vector3(0.0, y, back).rotated(Vector3.UP, _hips_yaw)
	w[PELVIS_X] = at.x
	w[PELVIS_Y] = y
	w[PELVIS_Z] = at.z
	w[PELVIS_PITCH] = pitch
	w[SPINE_PITCH] = spine
	w[HEAD_PITCH] = -(pitch + spine) * 0.85


# Sets one hand target relative to the torso frame (side -1 left, +1 right).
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


# Angulates the upper body against a lean of `a` radians to the right, projected into torso roll and pitch.
func _counter_lean(w: PackedFloat64Array, a: float) -> void:
	w[SPINE_ROLL] += a * cos(_torso_yaw)
	w[SPINE_PITCH] += a * sin(_torso_yaw)


# Writes the neutral upright riding pose into `w` as the baseline for the frame.
func _stand(w: PackedFloat64Array) -> void:
	w.fill(0.0)
	w[PELVIS_YAW] = _hips_yaw
	w[SPINE_YAW] = _torso_yaw - _hips_yaw
	w[HEAD_YAW] = _look_yaw
	w[POLE_ANGLE] = 0.5
	w[SKI_HALF] = SKI_X
	_at(w, 0.90 if profile.stance == 0 else 0.87, 0.06, 0.25, 0.10)
	if profile.stance == 0:
		_hands(w, 0.30, 1.02, 0.27)
	else:
		_hands(w, 0.34, 0.98, 0.14)


# Selects target pose channel values from the Pose flags in priority order, independent of rider.gd
# so walkers, ghosts, and capture tools can drive the figure without a rider instance.
func _choose(p: Pose, delta: float, right: Vector3) -> void:
	var w := _want
	_frame_for(p)
	if not p.on_snow:
		_last_air = p.air_s
	elif _last_air > 0.15:
		_last_air = 0.0
		_absorb = 1.0
	_absorb *= exp(-delta * 6.0)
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
		var side := signf(-p.wall_normal.dot(right))  # +1 when the wall is on the rider's right
		_at(w, 0.80, 0.06, 0.30, 0.10)
		# With soles on the wall, raise the upper hand and reach the lower hand toward the wall.
		_hand(w, side, 0.45, 1.25, 0.10)
		_hand(w, -side, 0.50, 0.70, 0.10)
		w[POLE_ANGLE] = 1.0
	elif not p.on_snow and (p.air_s > AIR_POSE_S or p.popped or p.grab_name != ""):
		_in_air(w, p)
	elif p.changing:
		# Bent down toward the plank while applying or removing climbing skins.
		_at(w, 0.62, 0.10, 0.85, 0.35)
		_hands(w, 0.20, 0.40, 0.20)
		w[POLE_ANGLE] = 1.3
	elif profile.on_skins():
		_skinning(w, p, delta)
	else:
		_on_snow(w, p, right)
	if p.rope_up != Vector3.ZERO and not (_prone or p.fallen or p.grinding or p.wall_riding):
		_on_the_web(w, p)
	w[PELVIS_Y] -= 0.16 * _absorb if not _prone else 0.0
	w[SKI_HALF] = lerpf(w[SKI_HALF], SKI_X_AIR, _absorb)  # a wider base under a landing


# Upright touring stride on climbing skins, sliding alternate skis forward with opposing arm swing.
func _skinning(w: PackedFloat64Array, p: Pose, delta: float) -> void:
	_at(w, 0.93, 0.04, 0.12, 0.06)
	_stride_at = fmod(_stride_at + maxf(p.velocity.dot(p.heading), 0.0) * delta / STRIDE_M * TAU, TAU)
	var swing := sin(_stride_at) if p.tuck else 0.0
	w[STRIDE] = STRIDE_HALF * swing
	_hand(w, -1.0, 0.30, 1.02, 0.27 - 0.12 * swing)
	_hand(w, 1.0, 0.30, 1.02, 0.27 + 0.12 * swing)


# On-foot poses for walking, facade climbing, and brief airborne drops while carrying the plank.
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
	w[SKI_HALF] = SKI_X_AIR
	if p.grab_name != "":
		_grabbing(w, p)
	elif p.flip != 0.0:
		_at(w, 0.55, 0.12, 0.85, 0.35)
		_hands(w, 0.22, 0.62, 0.36)
		w[POLE_ANGLE] = 1.3
	elif p.popped and p.air_s < EXTEND_S:  # legs still extended right after pop
		_at(w, 0.93, -0.02, -0.05, 0.0)
		_hands(w, 0.32, 1.34, 0.30)
		w[POLE_ANGLE] = 0.9
	else:
		_at(w, 0.74, 0.10, 0.30, 0.15)
		_hands(w, 0.42, 1.12, 0.12)
		w[POLE_ANGLE] = 1.0
	w[SPINE_YAW] -= p.spin * 0.45  # shoulders lead the spin
	if p.popped and p.air_s < WHIP_S and p.grab_name == "" and _shape != "snowskate":
		# Off the lip the arms swing through into the spin, out of any wind-up, and settle by WHIP_S.
		_twist(w, -p.spin * WHIP * (1.0 - smoothstep(EXTEND_S / 2.0, WHIP_S, p.air_s)))
	if _deck and p.deck_turning:
		# Lift the deck clear of the snow and raise the feet above it while it flips or spins.
		w[PLANK_LIFT] = DECK_LIFT
		w[FOOT_LIFT] = 0.14
		_at(w, 0.80, 0.10, 0.30, 0.15)


# Reaches the free hand along the web line and lets the legs hang when airborne without a trick.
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


## Returns `[hand_side, local_point]` for [param grab], where `hand_side` is `-1.0` (left) or `+1.0`
## (right) and `local_point` is the target [Vector3] in plank space.
##
## Tip and nose grabs use the leading hand, tail grabs use the trailing hand, and plain grabs use
## the trailing hand near the bindings (outside the ski for safety, toe edge for indy). On skis the
## right hand performs every grab.
func grab_point(grab: String) -> Array:
	var stance: int = profile.stance
	var back_hand := -1.0 if stance < 0 else 1.0
	var half: float = GRAB_HALF[_shape]
	var on_ski := SKI_X if stance == 0 else 0.0
	if grab == profile.grab_tuck:
		var hand := back_hand if stance == 0 else -back_hand
		return [hand, Vector3(hand * on_ski, 0.03, -half)]
	if grab == profile.grab_brake:
		return [back_hand, Vector3(back_hand * on_ski, 0.03, half)]
	if stance == 0:
		return [back_hand, Vector3(back_hand * (SKI_X + SAFETY_OUT), 0.03, 0.05)]
	return [back_hand, Vector3(stance * 0.125, 0.03, 0.05)]


# Tucks the knees, pitches the plank to meet the grabbing hand, and extends the opposite arm for balance. Held on, the
# grab grows into a tweak (not on a deck): see _tweak().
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
	var side: float = grab_point(p.grab_name)[0]
	var tweak := 0.0 if _shape == "snowskate" else smoothstep(0.0, TWEAK_S, _grab_s)
	_tweak(w, p.grab_name, tweak)
	if p.grab_name == profile.grab_brake:
		w[SPINE_YAW] += side * -0.4  # open the shoulder back toward the tail
	_hand(w, -side, 0.48 + 0.18 * tweak, 1.05 + 0.28 * tweak, 0.12 - 0.20 * tweak)  # thrown wide as it grows
	w[POLE_ANGLE] = 1.1
	var plank := Transform3D(Basis.from_euler(Vector3(w[PLANK_PITCH], w[PLANK_YAW], w[PLANK_ROLL])), Vector3(0.0, w[PLANK_LIFT], 0.0))
	_hand_at(w, side, plank * _grip(p.grab_name, w))


# How a held grab grows, `t` from 0 to 1: the knees fold a little further and the planks move under the hand. Skis
# cross on a tip grab. Otherwise the plank swings out sideways, tipping further on a tail grab and rolling on a safety
# or an indy.
func _tweak(w: PackedFloat64Array, grab: String, t: float) -> void:
	var fold := 1.0 if grab == profile.grab_tuck or grab == profile.grab_brake else 0.6  # a safety or indy is deep already
	# The grabs' knees are at 144 to 149° before any tweak, so the plank comes up only a little more: 155° at most.
	w[PLANK_LIFT] += 0.05 * fold * t
	w[PELVIS_Y] -= 0.03 * fold * t
	var mirror := -1.0 if profile.stance < 0 else 1.0
	if grab == profile.grab_tuck:
		if _skis.is_empty():
			w[PLANK_YAW] = -0.45 * mirror * t
		else:
			w[CROSS] = 0.35 * t
	elif grab == profile.grab_brake:
		w[PLANK_YAW] = 0.45 * mirror * t
		w[PLANK_PITCH] -= 0.15 * t
	else:
		w[PLANK_ROLL] = 0.30 * mirror * t
		w[PLANK_YAW] = 0.35 * mirror * t


# The plank-space spot a grab's hand holds for the channel values `s`, carried with its ski where the skis have moved.
func _grip(grab: String, s: PackedFloat64Array) -> Vector3:
	var hold := grab_point(grab)
	var at: Vector3 = hold[1]
	if _skis.is_empty():
		return at
	var i := 0 if hold[0] < 0.0 else 1  # on skis the hand holds its own side's ski
	return _ski_xf(i, s) * (at - Vector3(SKI_X if i == 1 else -SKI_X, 0.0, 0.0))


func _on_snow(w: PackedFloat64Array, p: Pose, right: Vector3) -> void:
	var v := p.velocity.length()
	var skid := _skid_of(p, right)
	if p.charge > 0.0:
		var c := p.charge
		_at(w, lerpf(0.82, 0.60, c), lerpf(0.08, 0.18, c), lerpf(0.35, 0.65, c), lerpf(0.10, 0.30, c))
		_hands(w, 0.30, lerpf(0.95, 0.75, c), lerpf(0.10, -0.22, c))
		w[POLE_ANGLE] = 1.0
		if p.spin != 0.0 and _shape != "snowskate":
			_twist(w, p.spin * WINDUP * lerpf(0.5, 1.0, c))  # wound up against the spin to come
	elif p.manual:
		_manual(w, p)
	elif p.tuck and v > profile.skate_max:
		_tucked(w)
	elif skid > 0.0:
		_skidding(w, p, right, skid)
	# Angulate the upper body upright during a carve. On a board the hips give. On skis both stay on the snow under the
	# lean (_ski_xf): the inside leg folds up, the hips high enough to leave it room, and the outside one stays long.
	if _skis.is_empty():
		var over := absf(_lean) / EDGE_MAX
		w[PELVIS_Y] -= 0.06 * over
		w[PELVIS_X] -= signf(_lean) * 0.05 * over * cos(_hips_yaw)
	else:
		w[CARVE] = 1.0
		w[PELVIS_Y] = maxf(w[PELVIS_Y], 2.0 * SKI_X * sin(minf(absf(_lean), EDGE_MAX)) + 0.50)
	_counter_lean(w, _lean * 0.35)


# Turns the shoulders and both hands about the spine by `a` rad (positive to the left), the head held back toward where
# it looked.
func _twist(w: PackedFloat64Array, a: float) -> void:
	w[SPINE_YAW] += a
	w[HEAD_YAW] -= a * 0.7
	var pivot := Vector3(w[PELVIS_X], 0.0, w[PELVIS_Z])
	for side in [-1.0, 1.0]:
		var i := HAND_LX if side < 0.0 else HAND_RX
		_hand_at(w, side, (Vector3(w[i], w[i + 1], w[i + 2]) - pivot).rotated(Vector3.UP, a) + pivot)


func _tucked(w: PackedFloat64Array) -> void:
	if profile.stance == 0:  # hands ahead of chin, flat back, poles tucked under arms
		_at(w, 0.60, 0.22, 0.75, 0.55)
		_hands(w, 0.10, 0.68, 0.58)
		w[POLE_ANGLE] = 1.5
	else:  # sideways stance cannot fold as flat as a ski tuck
		_at(w, 0.66, 0.16, 0.55, 0.35)
		_hands(w, 0.20, 0.82, 0.42)


# Tips the snowskate deck onto its tail (or nose) and shifts the pelvis over the grounded end.
func _manual(w: PackedFloat64Array, p: Pose) -> void:
	var nose_up := not p.manual_nose  # relative to travel direction, reversed when switch
	if p.riding_switch:
		nose_up = not nose_up
	var tip := deg_to_rad(MANUAL_DEG) * (1.0 if nose_up else -1.0)
	w[PLANK_PITCH] = tip
	w[PLANK_LIFT] = 0.41 * sin(absf(tip))
	w[PELVIS_Z] += 0.12 if nose_up else -0.12
	_hands(w, 0.55, 1.12, 0.05)


# Drops the hips back against a sideways skid and opens a ski wedge when braking straight ahead.
func _skidding(w: PackedFloat64Array, p: Pose, right: Vector3, skid: float) -> void:
	_at(w, lerpf(w[PELVIS_Y], 0.76, skid), lerpf(0.06, 0.18, skid), 0.35, 0.15)
	var flat := Vector3(p.velocity.x, 0.0, p.velocity.z)
	var slip := clampf(p.heading.signed_angle_to(flat, Vector3.UP), -1.2, 1.2)
	w[SPINE_YAW] += slip * 0.5 * skid
	if profile.stance == 0 and p.brake and absf(p.velocity.dot(right)) < 0.3 * p.velocity.length():
		w[WEDGE] = 0.22


# Curled side-lying crash pose for skis and walking falls, delegating boards and decks to _sitting_back.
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


# Recovery pose rising out of a fall, keeping boards flat while rolling back over the plank.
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


# Returns true when a sideways stance falls back onto the heel side (not on skis or on foot).
func _sits_back(p: Pose) -> bool:
	return profile.stance != 0 and not p.on_foot


# Heelside fall pose for snowboards and snowskates (Burton's heelside fall): sat back onto the snow
# with chin tucked, arms out, knees bent up, and the plank laid flat (a loose deck slides ahead).
func _sitting_back(w: PackedFloat64Array, p: Pose) -> void:
	var roll := _roll(_fall_side * FALL_LEAN)
	var rig := roll.inverse() * Vector3(-_fall_side * SAT_PLANK, 0.0, 0.0)
	var to_snow := Transform3D(roll, Vector3.ZERO) * Transform3D(Basis(Vector3.UP, PI if p.riding_switch else 0.0), rig)
	var from_snow := to_snow.affine_inverse()
	var pelvis: Vector3 = from_snow * Vector3(_fall_side * SAT_PELVIS, 0.12, 0.0)
	w[PELVIS_X] = pelvis.x
	w[PELVIS_Y] = pelvis.y
	w[PELVIS_Z] = pelvis.z
	w[PELVIS_PITCH] = 0.20  # raises trunk about 30 degrees off the snow onto the elbows
	w[SPINE_PITCH] = 0.15
	w[HEAD_PITCH] = 0.45    # chin tucked
	w[HEAD_YAW] = 0.0
	w[RIG_X] = rig.x
	w[RIG_Y] = rig.y
	w[RIG_Z] = rig.z
	w[PLANK_FLAT] = 1.0
	w[KNEE_UP] = 1.0
	var spine := _pelvis_transform(w) * Transform3D(Basis.from_euler(Vector3(-w[SPINE_PITCH], w[SPINE_YAW], w[SPINE_ROLL])), Vector3.ZERO)
	for side in [-1.0, 1.0]:  # place each hand on the snow out from its shoulder
		var shoulder: Vector3 = to_snow * (spine * Vector3(side * SHOULDER_X, TRUNK_LENGTH, 0.0))
		var out: Vector3 = to_snow.basis * spine.basis.x * side
		out = Vector3(out.x, 0.0, out.z).normalized()
		var hand := shoulder + out * 0.40 + Vector3(_fall_side * 0.10, 0.0, 0.0)
		_hand_at(w, side, from_snow * Vector3(hand.x, 0.07, hand.z))
	if _deck:
		w[DECK_OUT] = DECK_SLIDE * (1.0 if p.riding_switch else -1.0)  # slide ahead along the travel axis
		w[FOOT_LIFT] = -_top


# Returns the root roll basis matching _place_root() for a lean in radians (positive to the right).
func _roll(lean: float) -> Basis:
	return Basis(Vector3(cos(lean), -sin(lean), 0.0), Vector3(sin(lean), cos(lean), 0.0), Vector3.BACK)


# Prone biathlon shooting pose squared to the lane, placing the head near sight height (0.35 m) over the rider.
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


# Builds the pelvis transform in rig space from a pose channel array.
func _pelvis_transform(s: PackedFloat64Array) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(-s[PELVIS_PITCH], s[PELVIS_YAW], s[PELVIS_ROLL])),
			Vector3(s[PELVIS_X], s[PELVIS_Y], s[PELVIS_Z]))


# Applies blended channel values to the rig, plank, spine, neck, snowskate deck, and two-bone limb IK.
func _apply(p: Pose) -> void:
	var s := _now
	# The outside ski of a carve stays on the snow (_ski_xf): the rig moves out and down with it.
	var lean := clampf(_lean, -EDGE_MAX, EDGE_MAX)
	var carve := Vector3(signf(lean) * (1.0 - cos(lean)), -sin(absf(lean)), 0.0) * s[SKI_HALF] * s[CARVE]
	_rig.position = Vector3(s[RIG_X], s[RIG_Y], s[RIG_Z]) + carve
	_rig.rotation = Vector3(0.0, (PI if p.riding_switch else 0.0) + _yaw_ease, 0.0)
	_plank.position = Vector3(0.0, s[PLANK_LIFT], 0.0)
	# Flatten the plank back onto the snow during a heelside fall, accounting for switch rig rotation.
	_plank.rotation = Vector3(s[PLANK_PITCH], s[PLANK_YAW], _lean * s[PLANK_FLAT] * (-1.0 if p.riding_switch else 1.0) + s[PLANK_ROLL])
	var plank_xf := _plank.transform
	var pelvis_xf := _pelvis_transform(s)
	_pelvis.transform = pelvis_xf
	_spine.rotation = Vector3(-s[SPINE_PITCH], s[SPINE_YAW], s[SPINE_ROLL])
	var spine_xf := pelvis_xf * _spine.transform
	_neck.rotation = Vector3(-s[HEAD_PITCH], s[HEAD_YAW], 0.0)
	if _deck:
		var yaw := p.deck_rest_yaw + p.deck_yaw
		_deck.basis = Basis(Vector3.UP, -yaw) * Basis(Vector3.FORWARD, p.deck_roll * profile.stance)
		_deck.position = Vector3(0.0, 0.0, s[DECK_OUT])
	# World-up expressed in rig space so raised knees point away from the snow during a heelside fall.
	var sky := (_roll(_lean) * _rig.basis).inverse() * Vector3.UP
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_leg(i, side, s, plank_xf, pelvis_xf, p.on_foot, sky)
		_arm(i, side, s, spine_xf)


# Where ski `i` (0 the left, 1 the right) lies in plank space for the channel values `s`: its half of the spacing out,
# yawed in by the wedge or crossed over by a tweak, slid by a skinning stride. Carving, both stay on the snow under the
# leaning body: the one inside the turn is drawn up and in and runs ahead, and _apply() moves the rig out and down.
# That takes plank x to be the figure's x, which holds since no skis ride switch (rider_profile.gd's rides_switch).
func _ski_xf(i: int, s: PackedFloat64Array) -> Transform3D:
	var side := -1.0 if i == 0 else 1.0
	var at := Vector3(side * (s[SKI_HALF] + s[WEDGE] * 0.4), side * s[CROSS] * 0.12, side * s[STRIDE])
	var lean := clampf(_lean, -EDGE_MAX, EDGE_MAX)
	if side * lean > 0.0:
		var half := s[SKI_HALF]
		at += Vector3(-2.0 * side * half * (1.0 - cos(lean)), 2.0 * half * sin(absf(lean)), -TIP_LEAD * absf(lean) / EDGE_MAX) * s[CARVE]
	return Transform3D(Basis(Vector3.UP, side * (s[WEDGE] + s[CROSS])), at)


# Where ankle `i` rests in plank space: on its ski, or on the board's or deck's bindings.
func _sole(i: int, s: PackedFloat64Array) -> Vector3:
	if not _skis.is_empty():
		return _ski_xf(i, s) * Vector3(0.0, _top + ANKLE_Y, BOOT_BACK)
	return _foot_rest[i] + Vector3(0.0, 0.0, (-1.0 if i == 0 else 1.0) * s[STRIDE])


# Solves two-bone leg IK from hip to ankle on the plank, or under the hip when walking on foot.
func _leg(i: int, side: float, s: PackedFloat64Array, plank_xf: Transform3D, pelvis_xf: Transform3D, on_foot: bool, sky: Vector3) -> void:
	if not _skis.is_empty():
		_skis[i].transform = _ski_xf(i, s)
	var rest := Vector3(side * WALK_FEET, ANKLE_Y, BOOT_BACK) if on_foot else _sole(i, s)
	rest += Vector3(0.0, s[FOOT_LIFT] + s[FOOT_LY + 2 * i], s[FOOT_LZ + 2 * i])
	var foot := Basis.IDENTITY
	if not on_foot:
		foot = _skis[i].basis if not _skis.is_empty() else Basis(Vector3.UP, _foot_yaw[i])
	var foot_basis := plank_xf.basis * foot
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
	var reach := FOREARM + HAND_LENGTH * 0.5  # solve to the palm center targeted by the pose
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
		_pole[i].visible = s[ELBOW_DOWN] < 0.5 and not (_carried and _carried.visible)  # hidden when prone or carried


# Solves the middle joint position of a two-bone limb from `a` to `b` with lengths `l1` and `l2`, bent toward `pole`.
func _middle(a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to := b - a
	var dist := to.length()
	var d := clampf(dist, absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
	var dir := to / dist if dist > 1e-4 else Vector3.DOWN
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var off := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var side := pole - dir * pole.dot(dir)
	if side.length() < 1e-4:
		side = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK)
	return a + dir * along + side.normalized() * off


# Builds a bone basis pointing -Y along `along` and -Z toward `front`.
func _bone(along: Vector3, front: Vector3) -> Basis:
	var y := -along.normalized()
	var z := -(front - y * front.dot(y))
	if z.length() < 1e-4:
		z = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK)
	z = z.normalized()
	return Basis(y.cross(z), y, z)


## Returns a dictionary of current joint angles in radians (plus `pelvis_y` in meters) for diagnostics
## and tests. Limb flex angles (`hip_*`, `knee_*`, `shoulder_*`, `elbow_*`) increase from 0 at straight.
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


## Finds a named joint or rig node (such as `"Pelvis"`, `"Spine"`, `"HipL"`, `"KneeR"`, or `"Plank"`).
func joint(joint_name: String) -> Node3D:
	return find_child(joint_name, true, false)


## Returns the center of the head in world space.
func head_position() -> Vector3:
	return _neck.global_transform * Vector3(0.0, NECK_LENGTH * 0.5 + HEAD_LENGTH / 2.0, 0.0)


## Returns the palm center of the left (`side < 0`) or right (`side >= 0`) hand in world space.
func hand_position(side: float) -> Vector3:
	return _fore[0 if side < 0.0 else 1].global_transform * Vector3(0.0, -FOREARM - HAND_LENGTH * 0.5, 0.0)


## Transforms a point [param at] from plank space (`+X` right, `-Z` toward nose) into world space.
func plank_position(at: Vector3) -> Vector3:
	return _plank.global_transform * at


## Returns the resting ankle position on the plank for the left (`side < 0`) or right (`side >= 0`)
## foot in world space, on its ski where the skis carry it, including any active skin stride offset.
func foot_rest_position(side: float) -> Vector3:
	return _plank.global_transform * _sole(0 if side < 0.0 else 1, _now)


## Returns the world-space spot the hand holds in [param grab], moved with its ski where the skis have moved.
func grip_position(grab: String) -> Vector3:
	return _plank.global_transform * _grip(grab, _now)


## Returns the solved world-space ankle position for the left (`side < 0`) or right (`side >= 0`) boot.
func ankle_position(side: float) -> Vector3:
	return _boot[0 if side < 0.0 else 1].global_position


# Creates water-planing wake spray and deep-water splash particle emitters.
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
		p.emitting = false
		add_child(p)
		if k == 0:
			p.amount = 60
			p.lifetime = 0.6
			p.direction = Vector3(0.0, 1.0, 1.5)  # up and back relative to -Z forward
			p.spread = 20.0
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 4.5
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
			p.position.y = 0.3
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
