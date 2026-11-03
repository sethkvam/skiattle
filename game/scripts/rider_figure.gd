extends Node3D
## What the player sees of a rider. rider.gd keeps the body and the physics; each physics frame it hands
## this figure a Pose, a plain copy of the state the figure needs. The figure holds nothing of the
## rider's, so nothing it does can reach the physics, and it has no collision of its own.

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
	var fallen := false
	var grinding := false
	var wall_riding := false
	var grabbing := false
	var manual := false
	var manual_nose := false
	var steer := 0.0
	var charge := 0.0               # s the jump has been held
	var air_pitch := 0.0            # rad, + forward
	var grind_lean := 0.0           # rad, + right
	var chest := 0                  # which edge the chest faces: + the right, - the left, 0 forward (skis)
	var deck_roll := 0.0            # rad, this air's turn of the deck about its long axis, + kickflip ...
	var deck_yaw := 0.0             # ... and under the feet
	var deck_rest_yaw := 0.0        # rad, tail first after an odd shove-it
	var deck_turning := false       # it has further to turn


const G := 9.81
const MANUAL_DEG := 12.0    # how far the deck tips up on a manual

var profile: Resource
var body_radius := 0.3      # m, rider.gd's RADIUS

var _body: Node3D           # what turns with the chest
var _legs: Node3D           # a boarder's legs stand on the bindings, outside the turned body
var _deck: Node3D           # a snowskate's deck, turned apart from the rider
var _spray: CPUParticles3D
var _splash: CPUParticles3D
var _splashed := false
var _lean := 0.0
var _crouch := 0.0
var _up := Vector3.UP
var _wall_lean := 0.0       # how far the figure has gone over onto the wall, 0..1
var _ease := Vector3.ZERO   # what a grind's lock moved the body by, eased out of the figure
var _deck_tip := 0.0        # the deck, tipped up on a manual (rad)
var _prone_y := -1.0        # the body's height while it lies prone


## The figure from primitives for the profile's kind: two skis with poles, one board with its bindings
## (front +15°, back -6° off across the board, a common all-mountain setting) and no poles, or a
## snowskate's deck, 21.6 by 82.6 cm with its kicked nose and tail, and the feet loose on it. It looks
## along -z, the nose; `_body` holds what turns with the chest.
func build(prof: Resource, radius: float) -> void:
	profile = prof
	body_radius = radius
	var jacket := _paint(profile.jacket_color)
	var pants := _paint(Color(0.10, 0.12, 0.18))
	var plank := _paint(profile.plank_color)
	var helmet := _paint(Color(0.95, 0.95, 0.97))
	_body = Node3D.new()
	_body.position.y = 0.18
	add_child(_body)
	_legs = null
	_deck = null
	if profile.kind == "snowskate":
		_deck = Node3D.new()
		_deck.name = "Deck"
		add_child(_deck)
		_part(_deck, _box(Vector3(0.216, 0.025, 0.56)), plank, Vector3(0.0, 0.05, 0.0))
		for z in [-1.0, 1.0]:  # the kicks, nose at -z
			_part(_deck, _box(Vector3(0.216, 0.025, 0.14)), plank, Vector3(0.0, 0.07, z * 0.343), Vector3(z * -0.3, 0.0, 0.0))
		_legs = Node3D.new()
		_legs.position.y = 0.18
		add_child(_legs)
		for z in [-0.22, 0.22]:
			_part(self, _box(Vector3(0.26, 0.09, 0.11)), pants, Vector3(0.0, 0.11, z))
			_part(_legs, _capsule(0.08, 0.8), pants, Vector3(0.0, 0.38, z))
		for x in [-0.12, 0.12]:
			_part(_body, _capsule(0.055, 0.62), jacket, Vector3(x * 2.6, 0.95, 0.0), Vector3(0.0, 0.0, -x * 4.0))
	elif profile.kind == "snowboard":
		_part(self, _box(Vector3(0.25, 0.03, 1.56)), plank, Vector3(0.0, 0.015, 0.0))
		_legs = Node3D.new()
		_legs.position.y = 0.18
		add_child(_legs)
		for z in [-0.28, 0.28]:  # the front binding at the nose
			var angle: float = deg_to_rad(15.0 if z < 0.0 else -6.0) * profile.stance
			_part(self, _box(Vector3(0.30, 0.16, 0.12)), pants, Vector3(0.0, 0.11, z), Vector3(0.0, angle, 0.0))
			_part(_legs, _capsule(0.08, 0.8), pants, Vector3(0.0, 0.38, z))
		for x in [-0.12, 0.12]:
			_part(_body, _capsule(0.055, 0.62), jacket, Vector3(x * 2.6, 0.95, 0.0), Vector3(0.0, 0.0, -x * 4.0))
	else:
		var poles := _paint(Color(0.55, 0.57, 0.60))
		for x in [-0.13, 0.13]:
			_part(self, _box(Vector3(0.09, 0.03, 1.7)), plank, Vector3(x, 0.015, -0.1))
			_part(self, _box(Vector3(0.12, 0.16, 0.30)), pants, Vector3(x, 0.11, 0.0))
		for x in [-0.12, 0.12]:
			_part(_body, _capsule(0.08, 0.8), pants, Vector3(x, 0.38, 0.0))
			_part(_body, _capsule(0.055, 0.62), jacket, Vector3(x * 2.4, 0.95, -0.12), Vector3(-0.9, 0.0, 0.0))
			_part(_body, _cylinder(0.01, 1.15), poles, Vector3(x * 2.9, 0.55, 0.05), Vector3(0.35, 0.0, 0.0))
	_part(_body, _capsule(0.19, 0.7), jacket, Vector3(0.0, 1.05, 0.0))
	_part(_body, _sphere(0.13), helmet, Vector3(0.0, 1.52, -0.04))
	_build_water_fx()


## Back to rest after a place(): the next pose starts from upright.
func reset() -> void:
	_up = Vector3.UP
	_lean = 0.0
	_ease = Vector3.ZERO


## A grind's lock moved the body by offset; the figure comes after it.
func ease_by(offset: Vector3) -> void:
	_ease += offset


## Flat over the skis, square to the lane, or back up (biathlon's mat). The next pose sets the rest once
## the rider runs again, except the body's height, which it never changes.
func lie_down(down: bool) -> void:
	if down:
		_prone_y = _body.position.y
		_body.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
		_body.position.y = _prone_y + 0.12
	elif _prone_y >= 0.0:
		_body.position.y = _prone_y
		_prone_y = -1.0


func pose(p: Pose, delta: float) -> void:
	var n := p.ground_normal if p.on_snow else p.spot_up
	# On a wall the figure leans out from it, its soles at the wall rather than a body's radius off it.
	if p.wall_riding:
		n = p.wall_normal.lerp(Vector3.UP, 0.35).normalized()
	_wall_lean = lerpf(_wall_lean, 1.0 if p.wall_riding else 0.0, 1.0 - exp(-delta * 12.0))
	_up = _up.lerp(n, 1.0 - exp(-delta * 12.0)).normalized()
	var fwd := (p.heading - _up * p.heading.dot(_up)).normalized()
	var up := _up
	if not p.on_snow and p.air_pitch != 0.0:  # the flip turns the body about its side
		var f := fwd
		fwd = f * cos(p.air_pitch) - up * sin(p.air_pitch)
		up = up * cos(p.air_pitch) + f * sin(p.air_pitch)
	var lean := p.steer * clampf(p.velocity.length() / 12.0, 0.0, 1.0) * 0.45 if p.on_snow else 0.0
	if p.fallen:
		lean = 1.4  # down on its side
	elif p.grinding:
		lean = p.grind_lean
	_lean = lerpf(_lean, lean, 1.0 - exp(-delta * 8.0))
	_ease *= exp(-delta * 12.0)  # the lock's jump to the line is the body's; the figure comes after
	position = _ease - p.wall_normal * body_radius * _wall_lean
	global_basis = Basis.looking_at(fwd, up * cos(_lean) + fwd.cross(up) * sin(_lean))
	var crouch := 1.0 if (p.tuck and p.velocity.length() > profile.skate_max) or p.charge > 0.0 or p.grabbing or p.grinding else 0.0
	_crouch = lerpf(_crouch, crouch, 1.0 - exp(-delta * 10.0))
	_body.scale = Vector3(1.0, 1.0 - 0.3 * _crouch, 1.0)
	_body.rotation.x = -0.25 - 0.45 * _crouch
	# A boarder stands across the plank, chest to one edge, shoulders opened towards the nose.
	_body.rotation.y = -p.chest * deg_to_rad(90.0 - profile.shoulder_open_deg)
	if _legs:
		_legs.scale = _body.scale
	if _deck:
		_pose_deck(p, delta)
	_spray.emitting = p.on_water
	if p.sunk and not _splashed:
		_splashed = true
		_splash.restart()
	elif not p.sunk:
		_splashed = false


## The deck's turn apart from the rider: under the feet, then about its long axis, lifted clear of
## the snow while it turns; tipped up on a manual.
func _pose_deck(p: Pose, delta: float) -> void:
	var yaw := p.deck_rest_yaw + p.deck_yaw
	_deck.basis = Basis(Vector3.UP, -yaw) * Basis(Vector3.FORWARD, p.deck_roll * p.chest)
	var tip := 0.0
	if p.manual:
		tip = deg_to_rad(-MANUAL_DEG if p.manual_nose else MANUAL_DEG)
	_deck_tip = lerpf(_deck_tip, tip, 1.0 - exp(-delta * 14.0))
	_deck.basis = Basis(Vector3.RIGHT, _deck_tip) * _deck.basis
	_deck.position.y = 0.25 if p.deck_turning else 0.0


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


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m


func _cylinder(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = 2.0 * r
	return m
