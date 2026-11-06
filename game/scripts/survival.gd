extends RefCounted
## Zombie survival (task Z1): ride a map full of zombies while the guns fire on their own. ride.gd
## rides it as an event (events.json, format "survival"); this file holds the run as plain logic with a
## seed (the clock, the spawner, the zombies, the weapons, the XP, the courses that stay live), and what
## draws it. Run takes the rider's position and speed as plain values and holds no reference to the rider,
## so nothing here can write to its physics, and no zombie is a body it can meet.
##
## Borrowed: weapons that fire by themselves, slots filled from level-ups and then only upgrades (Vampire
## Survivors holds six weapons and six passives; Megabonk's weapons and tomes work alike), a timer and then
## a Final Swarm that speeds up until it kills you (Megabonk guides). Guides disagree in places, so every
## number below is a game value unless it says otherwise, and the README cites what is borrowed.
##
## Run reads the map through a world: height(x, z), spot(x, h, z), blocked(from, to) and clear(a, b).
## CityWorld is the real map; a test passes its own.

const Biathlon = preload("res://scripts/biathlon.gd")

## The clock, s. Medals are in events.json, by time survived.
const TIMER_S := 600.0            # then the Final Swarm
const ELITES_S := [180.0, 360.0, 540.0]
const WAVE_S := 60.0              # one wave a minute, as Vampire Survivors
const HEALTH := 100.0
const BACK_COST := 10.0           # health for being put back on the ground (off the map, sunk, R)

## The spawner: a ring round the rider at rest. At speed most spawns are ahead, or a rider at 20 m/s
## would outrun all of them.
const RING_MIN_M := 40.0
const RING_MAX_M := 70.0
const AHEAD_FULL_MS := 20.0       # at this speed AHEAD_SHARE of spawns are in the sector ahead ...
const AHEAD_SHARE := 0.85         # ... and the rest are on the even ring
const AHEAD_HALF := 0.87          # rad (50 deg) either side of the way the rider is going
const RECYCLE_M := 120.0          # this far behind, a zombie is put back on the ring
const RECYCLE_FAR_M := 250.0      # this far in any direction, too: the hash stays local
const CAP := 300                  # alive at once (the budget check in test_survival.gd has room to raise it)
const FIRST_WAVE := 15            # alive in the first minute ...
const WAVE_GROWTH := 32           # ... and more each wave after, reaching CAP in the last minute
const SPAWN_PER_S := 12.0         # how fast the ring fills towards the wave's size ...
const SWARM_PER_S := 30.0         # ... and in the swarm, at its start
const SWARM_RAMP_S := 20.0        # the swarm's spawn rate gains its starting rate again every this long
const SPAWN_TRIES := 4            # spawn points tried a tick
const ROOF_M := 1.0               # a ray from above landing this far over the ground is a roof

## The zombies, by kind. Walkers at a brisk walk, runners from 3:00, sprinters in the swarm faster
## than skate_max (6 m/s on skis), so flat ground is unsafe late and the hill is the escape.
enum { WALKER, RUNNER, SPRINTER, ELITE }
const KIND_MS: Array[float] = [2.5, 5.0, 8.0, 3.5]
const KIND_HP: Array[float] = [10.0, 14.0, 12.0, 120.0]
const KIND_DPS: Array[float] = [2.5, 4.0, 6.0, 10.0]
const KIND_XP: Array[int] = [1, 2, 3, 20]
const KIND_SCALE: Array[float] = [1.0, 1.0, 0.95, 1.6]
const RUNNERS_S := 180.0
const HP_RAMP_S := 300.0          # a zombie's health gains its starting health every this long
const SWARM_POWER_S := 15.0       # touching costs this much more ...
const SWARM_POWER := 1.5          # ... by this factor, every SWARM_POWER_S in the swarm
const SWARM_SPEED_MSS := 0.03     # m/s a swarm's sprinter gains per second of swarm
const WALKER_BOWL_MS := 15.0      # above this the rider bowls a walker over, for a kill
const TOUCH_M := 0.9              # m between centres that counts as touching
const TOUCH_Y_M := 2.0            # m of height, so a rider on a deck or in the air isn't touched
const TOUCH_MAX := 8              # as many bodies as fit round the rider at once
const BODY_HALF_W := 0.25         # m: a 0.5 m wide zombie, 1.7 m tall
const BODY_H := 1.7
const CHEST_Y := 1.1              # m over its feet, where a shot aims

## How a zombie walks: straight at the rider, one LEG_S at a time, down a line a ray has just checked.
const LEG_S := 0.5
const HEIGHT_S := 0.1             # the ground is read every this long, per zombie
const RAY_Y := 1.0                # m over the ground the ray starts
const RAY_END_Y := 0.2            # ... and ends, so a water surface ahead crosses it
const BODY_R := 0.4               # m the ray runs on past the leg's end
const SHORE_M := 0.15             # m over the Sound's level the ground along a leg must stand ...
const SHORE_STEP_M := 1.5         # ... read every this far along it, inside the terrain's 2 m grid
const SOUND_HIT_M := 0.01         # m off the Sound's level a ray's hit may be and still be its plane
const SEPARATE_M := 1.0           # zombies closer than this lean apart

const HASH_CELL := 4.0            # m
const HASH_N := 64                # cells a side; the hash wraps, and a distance test follows every lookup
const HASH_OFF := 100000.0        # so a coordinate is positive and int() floors it

## XP. To the next level from level L: XP_FIRST + XP_STEP (L - 1). test_survival.gd prints the pace
## against a guide's level 10 at 5:00 and level 20 at 10:00.
const XP_FIRST := 5
const XP_STEP := 15
const TRICK_XP := 5               # per trick, landed clean; half for a hard landing or a stumble, none for a crash
const CHECKPOINT_XP := 4
const MED_CHANCE := 0.02          # of a kill dropping a med kit
const MED_HEAL := 15.0
const CHEST_HEAL := 20.0
const FIRST_AID_HEAL := 10.0
const DROPS_MAX := 256
const PICKUP_M := 15.0            # m a drop comes to the rider from: a rider at speed never rides back for one ...
const CHEST_PICKUP_M := 60.0      # ... a chest, which is worth going back for ...
const COLLECT_M := 1.5            # ... and picked up at this range
const HOME_MS := 40.0             # how fast it comes
const DROP_FAR_M := 150.0         # further than this and it is gone, a chest at twice that
enum { GEM, MED, CHEST }

## Level-ups. They don't pause: a pause would break a jump in flight.
const OFFER := 3
const SLOW := 0.3                 # time runs at this until chosen ...
const OFFER_S := 5.0              # ... or the first is picked after this long, of real time
const WEAPON_SLOTS := 4
const PASSIVE_SLOTS := 4
const LEVEL_MAX := 5

## Aim. B1's standing sway is 40 to 63 mm rms at 50 m (about 1 mrad), which never misses a 0.5 m wide
## zombie. AIM_SCALE scales it up for shooting on the move, and AIM_HEART adds to it with the heart rate,
## because the sway's own 1.6 from rest to maximum can't span the table on its own. They are set from the
## table test_survival.gd prints: about 90 % at rest and about 60 % at maximum, on a walker at 30 m.
const AIM_SCALE := 6.3
const AIM_HEART := 0.3
const MUZZLE_Y := 1.4
const AIM_REF_M := 50.0           # the sway's offset is metres at this range
const RETRY_S := 0.1              # s before a gun with no clear target looks again
const LOS_TRIES := 3              # targets tried a shot, nearest first

## The weapons. Each level past the first adds what its row says; "every" is a multiple on the rate.
const WEAPONS := {
	"rifle": {"name": "Biathlon rifle", "text": "the nearest; each level adds pierce or rate", "damage": 10.0,
			"cooldown": 0.8, "range": 50.0, "pierce": 0, "sway": true,
			"levels": [{"rate": 1.25}, {"pierce": 1}, {"rate": 1.25}, {"pierce": 1, "damage": 5.0}]},
	"sniper": {"name": "Sniper rifle", "text": "slow; the toughest in range, through a whole line", "damage": 50.0,
			"cooldown": 3.0, "range": 110.0, "pierce": 8, "sway": true,
			"levels": [{"damage": 25.0}, {"rate": 1.25}, {"damage": 25.0}, {"rate": 1.25, "pierce": 4}]},
	"avalauncher": {"name": "Avalauncher", "text": "lobs a shell at the thickest crowd", "damage": 25.0,
			"cooldown": 3.0, "range": 70.0, "min_range": 12.0, "radius": 5.0, "flight": 1.2,
			"levels": [{"radius": 1.0}, {"damage": 15.0}, {"rate": 1.25}, {"radius": 1.0, "damage": 15.0}]},
	"rooster": {"name": "Rooster tail", "text": "snow off a carve hits what is behind; stronger with speed", "damage": 18.0,
			"cooldown": 0.2, "reach": 6.0, "reach_per_ms": 0.4, "half_angle": 0.52, "min_ms": 5.0,
			"levels": [{"damage": 8.0}, {"reach": 3.0}, {"damage": 8.0}, {"reach": 3.0, "damage": 8.0}]},
}
const ROOSTER_REF_MS := 20.0      # its damage (per second) is for this speed, on a straight line ...
const ROOSTER_STRAIGHT := 0.4     # ... at this share, and in a full carve at
const ROOSTER_CARVE := 2.0        # this share

## The passives. **No upgrade touches the rider** (docs/GAME_LOOP.md: the physics is real and bought
## stats would break it): speed, friction and grip are not on this list.
const PASSIVES := {
	"damage": {"name": "Damage", "text": "+15 % damage, all weapons", "each": 0.15},
	"rate": {"name": "Fire rate", "text": "+10 % fire rate, all weapons", "each": 0.1},
	"projectiles": {"name": "Projectiles", "text": "+1 shot a volley; a wider rooster tail", "each": 1.0},
	"pickup": {"name": "Pickup radius", "text": "+40 % pickup radius", "each": 0.4},
	"max_health": {"name": "Max health", "text": "+20 health and max health", "each": 20.0},
}
const ROOSTER_WIDEN := 0.09       # rad of half angle per level of projectiles

## The courses. Every one stays live: a start banner starts it with no count, each 100 m checkpoint pays
## XP, its finish pays a chest, and a shuttle there is the way back up.
const CHECKPOINT_M := 100.0
const START_R_M := 8.0            # m round a start banner that counts as through it
const CHECK_R_M := 12.0           # ... round a checkpoint, and either side of it the poles stand
const FINISH_R_M := 15.0
const SHUTTLE_R_M := 12.0
const MARK_Y_M := 15.0            # m of height, so a bridge over a line doesn't count
const SHUTTLE_S := 3.0            # s stopped in the marker
const STOP_MS := 1.0              # m/s that counts as stopped
const MARK_CELL := 32.0           # m, of the hash the marks are looked up in
const GATE_JOIN_M := 40.0         # m along its course past the nearest point the way on from a gate joins it
const LINE_STEP_M := 4.0
enum { MARK_START, MARK_CHECK, MARK_FINISH, MARK_SHUTTLE }


## The Sound's surface on map root, or -INF on a map with no Sound. Ground under this height is under the
## water drawn over it. Its collider reaches the whole map (project.godot's world_boundary_shape_size, task O1),
## so a ray finds the water, but the level is still read here: the map overlay draws water from the ground's
## heights alone, the heli turns down ground under it without a ray, a zombie's leg checks the ground along
## it, where a ray over a narrow dip passes over the water, and spot() skips its ray where the ground is under.
static func sound_y(root: Node) -> float:
	var sound: Node3D = root.get_node_or_null("PugetSoundWater")
	return sound.global_position.y if sound else -INF


## The real map: the terrain's heights and the physics world's rays.
class CityWorld:
	const LAND := 1
	const WATER := 4
	var _terrain: Node
	var _space: PhysicsDirectSpaceState3D
	var _sound_y := -INF
	var _q := PhysicsRayQueryParameters3D.new()

	func _init(terrain: Node, space: PhysicsDirectSpaceState3D, level := -INF) -> void:
		_terrain = terrain
		_space = space
		_sound_y = level

	## Whether a ray's water hit at hit_y is the Sound's plane under ground that stands at h, so not water there.
	## The plane lies under all the land at the Sound's level (task O1), and a ray down meets it there wherever
	## Terrain3D has built no collider, which it builds only round the camera. A lake's or a pool's mesh is water
	## wherever a ray meets it first, as before, even where the terrain was filled over it.
	static func sound_under(hit_y: float, h: float, level: float) -> bool:
		return absf(hit_y - level) < SOUND_HIT_M and h >= level

	## The ground's height, NaN off the map or over a hole.
	func height(x: float, z: float) -> float:
		return NAN if _terrain == null else _terrain.data.get_height(Vector3(x, 0.0, z))

	## What a ray from above lands on at (x, z), the ground being at h: 0 the ground, 1 water, 2 a roof.
	func spot(x: float, h: float, z: float) -> int:
		if h < _sound_y:
			return 1
		_q.from = Vector3(x, h + 300.0, z)
		_q.to = Vector3(x, h - 1.0, z)
		_q.collision_mask = LAND | WATER
		var hit := _space.intersect_ray(_q)
		if hit.is_empty():
			return 0
		if hit.collider is CollisionObject3D and (hit.collider.collision_layer & WATER) != 0:
			return 0 if sound_under(hit.position.y, h, _sound_y) else 1
		return 2 if hit.position.y > h + ROOF_M else 0

	## The normal of what stops a walk from a to b: a wall or water, not a slope. null if nothing does.
	func blocked(a: Vector3, b: Vector3) -> Variant:
		var flat := Vector2(b.x - a.x, b.z - a.z)
		var steps := maxi(ceili(flat.length() / SHORE_STEP_M), 1)
		for k in range(1, steps + 1):  # a narrow dip between a leg's ends would take a zombie under
			var f := float(k) / steps
			if height(a.x + flat.x * f, a.z + flat.y * f) < _sound_y + SHORE_M:
				return Vector3.UP
		_q.from = a
		_q.to = b
		_q.collision_mask = LAND | WATER
		var hit := _space.intersect_ray(_q)
		if hit.is_empty():
			return null
		if hit.collider is CollisionObject3D and (hit.collider.collision_layer & WATER) != 0:
			return Vector3.UP
		return hit.normal if hit.normal.y < 0.5 else null

	## Whether a shot from a reaches b.
	func clear(a: Vector3, b: Vector3) -> bool:
		_q.from = a
		_q.to = b
		_q.collision_mask = LAND
		return _space.intersect_ray(_q).is_empty()


## The run.
class Run:
	var world
	var rng := RandomNumberGenerator.new()
	var t := 0.0                  # s survived
	var health := HEALTH
	var max_health := HEALTH
	var dead := false
	var kills := 0
	var bowled := 0
	var level := 1
	var xp := 0
	var pending := 0              # level-ups and chests still to choose from
	var offer: Array = []         # the choices on offer: [{id, type, level, name, text}]
	var offer_left := 0.0         # s of real time before the first is picked
	var speed := 1.0              # the time scale it wants: the caller runs the next tick's delta at this
	var instant_pick := false     # a test: take the first choice at once, and never slow time
	var spawning := true          # a test: no spawner
	var weapons := {"rifle": 1}   # id -> level
	var passives := {}            # id -> level
	var heart := Biathlon.Heart.new()
	var sway: Biathlon.Sway
	var aim_off := false          # a test: no aim error
	var wave := 0
	var chests := 0
	var checkpoints := 0
	var courses_done := 0
	var damage_taken := 0.0
	var backs := 0                # times put back on the ground
	var offers := 0
	var stats := {"spawned": 0, "water": 0, "roof": 0, "hole": 0, "recycled": 0, "shots": 0, "hits": 0}
	var keep_spawns := false      # a test: keep every spawn point and its kind
	var spawns: Array = []
	var record_fx := false        # the view: keep the shots to draw them
	var fx: Array = []            # [{a, b, kind}], since the view last took them
	var shuttle_s := 0.0          # s stopped in a shuttle marker so far
	var shuttle_ready = null      # the course a finished stop drops the rider at, until moved() is called
	var rooster_on := false

	## The zombies, in packed arrays: no node per zombie.
	var n := 0
	var x := PackedFloat32Array()
	var y := PackedFloat32Array()
	var z := PackedFloat32Array()
	var vx := PackedFloat32Array()
	var vz := PackedFloat32Array()
	var fx_dir := PackedFloat32Array()  # the way it faces, kept when it stops
	var fz_dir := PackedFloat32Array()
	var hp := PackedFloat32Array()
	var kind := PackedByteArray()
	var side := PackedByteArray()  # the way round a wall it is following: 0 none, 1 or 2
	var cell := PackedInt32Array()

	## The hash: head[cell] is the first zombie in it, next_i[i] the one after, count[cell] how many.
	var head := PackedInt32Array()
	var next_i := PackedInt32Array()
	var count := PackedInt32Array()
	var _found := PackedInt32Array()
	var _found_n := 0

	## Drops on the ground: gems, med kits and chests.
	var dn := 0
	var dx := PackedFloat32Array()
	var dy := PackedFloat32Array()
	var dz := PackedFloat32Array()
	var dv := PackedInt32Array()
	var dk := PackedByteArray()

	var shells: Array = []        # [{x, y, z, left, damage, radius}]
	var tracks: Array = []        # per course: {course, started, paid, runs}
	var shuttle_order: Array = []  # the courses a shuttle drops at, in turn
	var _marks := {}              # Vector2i -> [[x, y, z, r2, type, track, k], ...]
	var _pos := Vector3.ZERO
	var _vel := Vector3.ZERO
	var _speed := 0.0
	var _dead_any := false
	var _h_budget := 0.0
	var _h_i := 0
	var _leg_budget := 0.0
	var _leg_i := 0
	var _spawn_budget := 0.0
	var _elite_i := 0
	var _cool := {}               # id -> s until it can fire
	var _swarm_ms := 0.0
	var _hit_list: Array = []

	func _init(w, seed_value: int) -> void:
		world = w
		rng.seed = seed_value
		sway = Biathlon.Sway.new(seed_value ^ 0x5a5a)
		for arr in [x, y, z, vx, vz, fx_dir, fz_dir, hp]:
			arr.resize(CAP)
		kind.resize(CAP)
		side.resize(CAP)
		cell.resize(CAP)
		next_i.resize(CAP)
		_found.resize(CAP)
		head.resize(HASH_N * HASH_N)
		head.fill(-1)
		count.resize(HASH_N * HASH_N)
		dx.resize(DROPS_MAX)
		dy.resize(DROPS_MAX)
		dz.resize(DROPS_MAX)
		dv.resize(DROPS_MAX)
		dk.resize(DROPS_MAX)

	func in_swarm() -> bool:
		return t >= TIMER_S

	func swarm_s() -> float:
		return maxf(t - TIMER_S, 0.0)

	## A tick. delta is scaled by the speed the last tick asked for.
	func tick(delta: float, pos: Vector3, vel: Vector3, on_snow: bool, work: float, carve: float) -> void:
		if dead:
			return
		_offer_tick(delta)
		t += delta
		_pos = pos
		_vel = vel
		_speed = vel.length()
		heart.update(delta, work)
		sway.advance(delta, heart.bpm, "standing", false)
		wave = floori(t / WAVE_S)
		_swarm_ms = SWARM_SPEED_MSS * swarm_s()
		if spawning:
			_spawn_tick(delta)
		_walk(delta)
		_build_hash()
		_contact(delta)
		_fire(delta, on_snow, carve)
		_shell_tick(delta)
		_sweep()
		_drop_tick(delta)
		_track_tick(delta)
		if health <= 0.0:
			_die()

	## Out of health: the run ends where it stands, nothing on offer and time at full speed.
	func _die() -> void:
		health = 0.0
		dead = true
		speed = 1.0
		offer = []
		pending = 0

	# --- The spawner ---

	## How many should be alive now: this wave's size, and the cap in the swarm.
	func wave_size() -> int:
		if in_swarm():
			return CAP
		return mini(FIRST_WAVE + WAVE_GROWTH * floori(t / WAVE_S), CAP)

	func _spawn_tick(delta: float) -> void:
		var rate := SPAWN_PER_S
		if in_swarm():
			rate = SWARM_PER_S * (1.0 + swarm_s() / SWARM_RAMP_S)
		_spawn_budget = minf(_spawn_budget + rate * delta, 20.0)
		while _elite_i < ELITES_S.size() and t >= ELITES_S[_elite_i]:
			if n >= CAP:
				_remove(n - 1)
			if not _spawn_one(ELITE):
				break
			_elite_i += 1
		var want := wave_size()
		var tries := 0
		while n < want and _spawn_budget >= 1.0 and tries < SPAWN_TRIES:
			tries += 1
			if _spawn_one(_pick_kind()):
				_spawn_budget -= 1.0

	## What this spawn is: walkers, runners from 3:00 in growing number, then a swarm of sprinters.
	func _pick_kind() -> int:
		var roll := rng.randf()
		if in_swarm():
			return SPRINTER if roll < 0.7 else RUNNER
		if t < RUNNERS_S:
			return WALKER
		return RUNNER if roll < 0.25 + 0.5 * (t - RUNNERS_S) / (TIMER_S - RUNNERS_S) else WALKER

	## A point on the ring: even at rest, ahead at speed. Returns its angle and radius.
	func ring_point() -> Vector2:
		var ang := rng.randf() * TAU
		if _speed > 0.5 and rng.randf() < AHEAD_SHARE * minf(_speed / AHEAD_FULL_MS, 1.0):
			ang = atan2(_vel.z, _vel.x) + rng.randf_range(-AHEAD_HALF, AHEAD_HALF)
		return Vector2(ang, rng.randf_range(RING_MIN_M, RING_MAX_M))

	## A zombie of this kind at a ring point, unless the point is water, a roof or off the map: then no
	## zombie, and the spawner tries again.
	func _spawn_one(k: int) -> bool:
		if not _ring_spot(k):
			return false
		_add(k, _spot.x, _spot.y, _spot.z)
		stats.spawned += 1
		return true

	var _spot := Vector3.ZERO     # the place the last _ring_spot() found

	## Looks for a place on the ring; false if the one it tried is water, a roof or off the map.
	func _ring_spot(k: int) -> bool:
		var p := ring_point()
		var sx := _pos.x + cos(p.x) * p.y
		var sz := _pos.z + sin(p.x) * p.y
		var h: float = world.height(sx, sz)
		if is_nan(h):
			stats.hole += 1
			return false
		var what: int = world.spot(sx, h, sz)
		if what == 1:
			stats.water += 1
			return false
		if what == 2:
			stats.roof += 1
			return false
		_spot = Vector3(sx, h, sz)
		if keep_spawns:
			spawns.append({"pos": _spot, "kind": k, "angle": p.x, "radius": p.y})
		return true

	## A zombie at this place, full of health for the time. Returns its index, or -1 at the cap.
	func _add(k: int, px: float, py: float, pz: float) -> int:
		if n >= CAP:
			return -1
		var i := n
		n += 1
		x[i] = px
		y[i] = py
		z[i] = pz
		vx[i] = 0.0
		vz[i] = 0.0
		fx_dir[i] = 1.0
		fz_dir[i] = 0.0
		kind[i] = k
		side[i] = 0
		hp[i] = _full_hp(k)
		return i

	func _full_hp(k: int) -> float:
		return KIND_HP[k] * (1.0 + t / HP_RAMP_S)

	func _remove(i: int) -> void:
		n -= 1
		if i == n:
			return
		x[i] = x[n]
		y[i] = y[n]
		z[i] = z[n]
		vx[i] = vx[n]
		vz[i] = vz[n]
		fx_dir[i] = fx_dir[n]
		fz_dir[i] = fz_dir[n]
		hp[i] = hp[n]
		kind[i] = kind[n]
		side[i] = side[n]

	## Behind and far off: back on the ring, the same zombie. If this try lands badly, the next leg tries again.
	func _recycle(i: int) -> void:
		var k: int = kind[i]
		if not _ring_spot(k):
			vx[i] = 0.0
			vz[i] = 0.0
			return
		x[i] = _spot.x
		y[i] = _spot.y
		z[i] = _spot.z
		vx[i] = 0.0
		vz[i] = 0.0
		side[i] = 0
		if k != ELITE:
			hp[i] = _full_hp(k)
		stats.recycled += 1

	# --- Walking ---

	func _walk(delta: float) -> void:
		for i in n:
			x[i] += vx[i] * delta
			z[i] += vz[i] * delta
		if n == 0:
			return
		_h_budget += n * delta / HEIGHT_S
		while _h_budget >= 1.0:
			_h_budget -= 1.0
			_h_i = (_h_i + 1) % n
			var h: float = world.height(x[_h_i], z[_h_i])
			if not is_nan(h):
				y[_h_i] = h
		_leg_budget += n * delta / LEG_S
		while _leg_budget >= 1.0:
			_leg_budget -= 1.0
			_leg_i = (_leg_i + 1) % n
			_leg(_leg_i)

	## A zombie's next LEG_S: straight at the rider if a ray says the way is clear. If not, along the wall,
	## keeping the same way round it until the way to the rider is clear, and if that is blocked too, it
	## stops. Its direction holds for the whole leg, so a zombie never walks where no ray has looked.
	func _leg(i: int) -> void:
		var to_x := _pos.x - x[i]
		var to_z := _pos.z - z[i]
		var d2 := to_x * to_x + to_z * to_z
		if d2 > RECYCLE_FAR_M * RECYCLE_FAR_M or (d2 > RECYCLE_M * RECYCLE_M and to_x * _vel.x + to_z * _vel.z >= 0.0):
			_recycle(i)
			return
		var d := sqrt(d2)
		if d < 1e-3:
			vx[i] = 0.0
			vz[i] = 0.0
			return
		var ux := to_x / d
		var uz := to_z / d
		_separate(i)
		ux += _push_x
		uz += _push_z
		var ul := sqrt(ux * ux + uz * uz)
		if ul > 1e-3:
			ux /= ul
			uz /= ul
		var ms := _zombie_ms(kind[i])
		var v := minf(ms, maxf(d - TOUCH_M * 0.5, 0.0) / LEG_S)  # stops at the rider, not through it
		var reach := ms * LEG_S + BODY_R
		var wall: Variant = _way(i, ux, uz, reach)
		if wall == null:
			side[i] = 0
			_go(i, ux, uz, v)
			return
		var n_h := Vector2(wall.x, wall.z)
		if n_h.length() < 1e-3:  # water's flat: along it, across the way to the rider
			n_h = Vector2(-ux, -uz)
		n_h = n_h.normalized()
		var tx := -n_h.y
		var tz := n_h.x
		if side[i] == 0:
			var dot := tx * ux + tz * uz
			side[i] = 1 if (dot > 0.02 or (absf(dot) <= 0.02 and i % 2 == 0)) else 2
		var sgn := 1.0 if side[i] == 1 else -1.0
		if _way(i, tx * sgn, tz * sgn, reach) == null:
			_go(i, tx * sgn, tz * sgn, ms)
		elif _way(i, -tx * sgn, -tz * sgn, reach) == null:
			side[i] = 2 if side[i] == 1 else 1
			_go(i, -tx * sgn, -tz * sgn, ms)
		else:
			vx[i] = 0.0
			vz[i] = 0.0

	func _go(i: int, ux: float, uz: float, v: float) -> void:
		vx[i] = ux * v
		vz[i] = uz * v
		fx_dir[i] = ux
		fz_dir[i] = uz

	## What stops zombie i walking reach m along (ux, uz): a normal, or null.
	func _way(i: int, ux: float, uz: float, reach: float) -> Variant:
		var ex := x[i] + ux * reach
		var ez := z[i] + uz * reach
		var h: float = world.height(ex, ez)
		if is_nan(h):
			return Vector3(-ux, 0.0, -uz)  # the edge of the map stops it as a wall does
		return world.blocked(Vector3(x[i], y[i] + RAY_Y, z[i]), Vector3(ex, h + RAY_END_Y, ez))

	var _push_x := 0.0
	var _push_z := 0.0

	## How zombie i leans away from the others in its cell, so that a crowd doesn't stack up.
	func _separate(i: int) -> void:
		_push_x = 0.0
		_push_z = 0.0
		var j := head[cell[i]]
		var seen := 0
		while j >= 0 and seen < 6:
			if j != i and j < n:
				var ax := x[i] - x[j]
				var az := z[i] - z[j]
				var a2 := ax * ax + az * az
				if a2 < SEPARATE_M * SEPARATE_M and a2 > 1e-6:
					var al := sqrt(a2)
					_push_x += ax / al * (1.0 - al / SEPARATE_M)
					_push_z += az / al * (1.0 - al / SEPARATE_M)
				seen += 1
			j = next_i[j]

	func _zombie_ms(k: int) -> float:
		return KIND_MS[k] + (_swarm_ms if k == SPRINTER else 0.0)

	# --- The hash ---

	func _build_hash() -> void:
		head.fill(-1)
		count.fill(0)
		for i in n:
			var c := ((int((x[i] + HASH_OFF) / HASH_CELL) & (HASH_N - 1)) * HASH_N) | (int((z[i] + HASH_OFF) / HASH_CELL) & (HASH_N - 1))
			cell[i] = c
			next_i[i] = head[c]
			head[c] = i
			count[c] += 1

	## Fills _found with the zombies within r of (px, pz). Cells wrap, so the same cell can't come up
	## twice as long as r is under half the hash's span (128 m).
	func _query(px: float, pz: float, r: float) -> void:
		_found_n = 0
		var r2 := r * r
		var ix0 := int((px - r + HASH_OFF) / HASH_CELL)
		var ix1 := int((px + r + HASH_OFF) / HASH_CELL)
		var iz0 := int((pz - r + HASH_OFF) / HASH_CELL)
		var iz1 := int((pz + r + HASH_OFF) / HASH_CELL)
		for ix in range(ix0, ix1 + 1):
			for iz in range(iz0, iz1 + 1):
				var j := head[((ix & (HASH_N - 1)) * HASH_N) | (iz & (HASH_N - 1))]
				while j >= 0:
					var ax := x[j] - px
					var az := z[j] - pz
					if ax * ax + az * az <= r2:
						_found[_found_n] = j
						_found_n += 1
					j = next_i[j]

	# --- Touching ---

	## An overlap test only: it takes health from the run and leaves the rider alone. A fast pass costs
	## little because health goes by the second, and above WALKER_BOWL_MS a walker goes down instead.
	func _contact(delta: float) -> void:
		_query(_pos.x, _pos.z, TOUCH_M)
		var touching := 0
		for f in _found_n:
			var i := _found[f]
			if hp[i] <= 0.0 or absf(y[i] - _pos.y) > TOUCH_Y_M:
				continue
			if kind[i] == WALKER and _speed > WALKER_BOWL_MS:
				bowled += 1
				_hurt(i, INF)
				continue
			if touching < TOUCH_MAX:
				touching += 1
				var hurt := KIND_DPS[kind[i]] * delta * touch_power()
				health -= hurt
				damage_taken += hurt

	## What touching costs, against its starting cost: more all through the swarm.
	func touch_power() -> float:
		return pow(SWARM_POWER, swarm_s() / SWARM_POWER_S)

	func _hurt(i: int, damage: float) -> void:
		hp[i] -= damage
		_dead_any = _dead_any or hp[i] <= 0.0

	## The dead come out of the arrays once the tick's weapons have done, and drop what they drop.
	func _sweep() -> void:
		if not _dead_any:
			return
		_dead_any = false
		var i := n - 1
		while i >= 0:
			if hp[i] <= 0.0:
				_killed(i)
				_remove(i)
			i -= 1

	func _killed(i: int) -> void:
		kills += 1
		var k: int = kind[i]
		_drop(GEM, x[i], y[i], z[i], KIND_XP[k])
		if k == ELITE:
			_drop(CHEST, x[i], y[i], z[i], 1)
		elif rng.randf() < MED_CHANCE:
			_drop(MED, x[i], y[i], z[i], 1)

	# --- The weapons ---

	func _fire(delta: float, on_snow: bool, carve: float) -> void:
		for id in weapons:
			_cool[id] = float(_cool.get(id, 0.0)) - delta
			if _cool[id] > 0.0:
				continue
			var fired := false
			match id:
				"rifle":
					fired = fire_rifle()
				"sniper":
					fired = fire_sniper()
				"avalauncher":
					fired = fire_avalauncher()
				"rooster":
					fired = fire_rooster(on_snow, carve)
			_cool[id] = stat(id, "cooldown") if fired else RETRY_S

	## A weapon's stat at its level, with the passives: damage, cooldown, or what its row names.
	func stat(id: String, key: String) -> float:
		var w: Dictionary = WEAPONS[id]
		var lvl: int = weapons.get(id, 1)
		var v: float = float(w.get(key, 0.0))
		var rate := 1.0
		for i in lvl - 1:
			var row: Dictionary = w.levels[i]
			rate *= float(row.get("rate", 1.0))
			if key != "rate" and row.has(key):
				v += float(row[key])
		match key:
			"damage":
				v *= 1.0 + PASSIVES.damage.each * passives.get("damage", 0)
			"cooldown":
				v /= rate * (1.0 + PASSIVES.rate.each * passives.get("rate", 0))
		return v

	## The extra shots a volley fires.
	func extra_shots() -> int:
		return int(PASSIVES.projectiles.each) * passives.get("projectiles", 0)

	func pickup_m() -> float:
		return PICKUP_M * (1.0 + PASSIVES.pickup.each * passives.get("pickup", 0))

	func fire_rifle() -> bool:
		var fired := false
		var skip: Array = []
		var reach := stat("rifle", "range")
		for shot in 1 + extra_shots():
			var i := _nearest(reach, skip)
			if i < 0:
				break
			skip.append(i)
			_shoot_at(i, reach, int(stat("rifle", "pierce")), stat("rifle", "damage"), "rifle")
			fired = true
		return fired

	func fire_sniper() -> bool:
		var fired := false
		var skip: Array = []
		var reach := stat("sniper", "range")
		for shot in 1 + extra_shots():
			var i := _toughest(reach, skip)
			if i < 0:
				break
			skip.append(i)
			_shoot_at(i, reach, int(stat("sniper", "pierce")), stat("sniper", "damage"), "sniper")
			fired = true
		return fired

	## The nearest in reach, with a clear shot, trying up to LOS_TRIES of them; -1 if none.
	func _nearest(reach: float, skip: Array) -> int:
		for tries in LOS_TRIES:
			var best := -1
			var best_d := reach * reach
			for i in n:
				if hp[i] <= 0.0:
					continue
				var ax := x[i] - _pos.x
				var az := z[i] - _pos.z
				var a2 := ax * ax + az * az
				if a2 < best_d and not skip.has(i):
					best_d = a2
					best = i
			if best < 0:
				return -1
			if world.clear(_muzzle(), _chest(best)):
				return best
			skip.append(best)
		return -1

	## The toughest in reach, ties to the nearest, with a clear shot; -1 if none.
	func _toughest(reach: float, skip: Array) -> int:
		for tries in LOS_TRIES:
			var best := -1
			var best_hp := 0.0
			var best_d := INF
			var r2 := reach * reach
			for i in n:
				if hp[i] <= 0.0:
					continue
				var ax := x[i] - _pos.x
				var az := z[i] - _pos.z
				var a2 := ax * ax + az * az
				if a2 > r2 or skip.has(i):
					continue
				if hp[i] > best_hp or (hp[i] == best_hp and a2 < best_d):
					best_hp = hp[i]
					best_d = a2
					best = i
			if best < 0:
				return -1
			if world.clear(_muzzle(), _chest(best)):
				return best
			skip.append(best)
		return -1

	func _muzzle() -> Vector3:
		return _pos + Vector3.UP * MUZZLE_Y

	func _chest(i: int) -> Vector3:
		return Vector3(x[i], y[i] + CHEST_Y, z[i])

	## The aim's error now, in radians on each axis: B1's sway, scaled for shooting on the move.
	func aim_error() -> Vector2:
		if aim_off:
			return Vector2.ZERO
		return sway.offset / AIM_REF_M * aim_scale(heart.bpm)

	## The scale on the sway at this heart rate.
	static func aim_scale(bpm: float) -> float:
		return AIM_SCALE * (1.0 + AIM_HEART * clampf((bpm - Biathlon.HR_REST) / (Biathlon.HR_MAX - Biathlon.HR_REST), 0.0, 1.0))

	## Fires down the line through zombie i's chest, the aim's error included, out to reach. It hits what
	## that line crosses, the first first, 1 + pierce of them. Returns the hits.
	func _shoot_at(i: int, reach: float, pierce: int, damage: float, what: String) -> int:
		stats.shots += 1
		var from := _muzzle()
		var dir := (_chest(i) - from).normalized()
		var right := dir.cross(Vector3.UP).normalized()
		var up := right.cross(dir)
		var err := aim_error()
		var line := (dir + right * err.x + up * err.y).normalized()
		var hits := shoot_line(from, line, reach, pierce, damage)
		stats.hits += hits
		if record_fx:
			fx.append({"a": from, "b": from + line * reach, "kind": what})
		return hits

	## What a shot down this line does: every body it crosses out to reach, nearest first, up to 1 + pierce.
	func shoot_line(from: Vector3, line: Vector3, reach: float, pierce: int, damage: float) -> int:
		var flat := Vector2(line.x, line.z)
		var fl := flat.length()
		if fl < 1e-4:
			return 0
		var lx := flat.x / fl
		var lz := flat.y / fl
		var slope := line.y / fl
		_hit_list.clear()
		for i in n:
			if hp[i] <= 0.0:
				continue
			var ax := x[i] - from.x
			var az := z[i] - from.z
			var along := ax * lx + az * lz
			if along < 0.0 or along > reach:
				continue
			var half := BODY_HALF_W * KIND_SCALE[kind[i]]
			if absf(ax * lz - az * lx) > half:
				continue
			var ly := from.y + slope * along
			if ly < y[i] or ly > y[i] + BODY_H * KIND_SCALE[kind[i]]:
				continue
			_hit_list.append([along, i])
		_hit_list.sort_custom(func(a, b): return a[0] < b[0])
		var hits := mini(_hit_list.size(), 1 + pierce)
		for h in hits:
			_hurt(_hit_list[h][1], damage)
		return hits

	func fire_avalauncher() -> bool:
		var fired := false
		var reach := stat("avalauncher", "range")
		var near: float = WEAPONS.avalauncher.min_range
		var skip_cell := -1
		for shot in 1 + extra_shots():
			var i := _thickest(reach, near, skip_cell)
			if i < 0:
				break
			skip_cell = cell[i]
			shells.append({"x": x[i], "y": y[i], "z": z[i], "left": float(WEAPONS.avalauncher.flight),
					"damage": stat("avalauncher", "damage"), "radius": stat("avalauncher", "radius")})
			if record_fx:
				fx.append({"a": _muzzle(), "b": _chest(i), "kind": "avalauncher"})
			fired = true
		return fired

	## A zombie in the thickest cell between near and reach, ties to the nearest; -1 if none. It is
	## lobbed: it needs no clear line.
	func _thickest(reach: float, near: float, skip_cell: int) -> int:
		var best := -1
		var best_n := 0
		var best_d := INF
		var r2 := reach * reach
		var n2 := near * near
		for i in n:
			if hp[i] <= 0.0 or cell[i] == skip_cell:
				continue
			var ax := x[i] - _pos.x
			var az := z[i] - _pos.z
			var a2 := ax * ax + az * az
			if a2 > r2 or a2 < n2:
				continue
			var c := count[cell[i]]
			if c > best_n or (c == best_n and a2 < best_d):
				best_n = c
				best_d = a2
				best = i
		return best

	func _shell_tick(delta: float) -> void:
		var i := shells.size() - 1
		while i >= 0:
			var s: Dictionary = shells[i]
			s.left -= delta
			if s.left <= 0.0:
				blast(s.x, s.z, s.radius, s.damage)
				if record_fx:
					fx.append({"a": Vector3(s.x, s.y, s.z), "b": Vector3(s.x + s.radius, s.y, s.z), "kind": "blast"})
				shells.remove_at(i)
			i -= 1

	## A shell landing: damage to all within radius. Returns how many.
	func blast(px: float, pz: float, radius: float, damage: float) -> int:
		_query(px, pz, radius)
		var got := 0
		for f in _found_n:
			if hp[_found[f]] > 0.0:
				_hurt(_found[f], damage)
				got += 1
		return got

	## Snow off the carve: a cone behind the rider, longer and harder with speed, harder in a carve. It
	## needs snow under the skis and the speed to throw it.
	func fire_rooster(on_snow: bool, carve: float) -> bool:
		rooster_on = on_snow and _speed >= float(WEAPONS.rooster.min_ms)
		if not rooster_on:
			return false
		var reach: float = stat("rooster", "reach") + float(WEAPONS.rooster.reach_per_ms) * _speed
		var half: float = float(WEAPONS.rooster.half_angle) + ROOSTER_WIDEN * passives.get("projectiles", 0)
		var cos_half := cos(half)
		var back := Vector2(-_vel.x, -_vel.z).normalized()
		var share := lerpf(ROOSTER_STRAIGHT, ROOSTER_CARVE, clampf(carve, 0.0, 1.0)) * _speed / ROOSTER_REF_MS
		var damage: float = stat("rooster", "damage") * float(WEAPONS.rooster.cooldown) * share  # its rows are per second
		_query(_pos.x, _pos.z, reach)
		for f in _found_n:
			var i := _found[f]
			if hp[i] <= 0.0:
				continue
			var ax := x[i] - _pos.x
			var az := z[i] - _pos.z
			var al := sqrt(ax * ax + az * az)
			if al > 1e-3 and (ax * back.x + az * back.y) / al >= cos_half:
				_hurt(i, damage)
		return true

	# --- Drops and XP ---

	func _drop(k: int, px: float, py: float, pz: float, value: int) -> void:
		if dn >= DROPS_MAX:  # no room on the ground: its XP counts anyway
			if k == GEM:
				add_xp(value)
			return
		dx[dn] = px
		dy[dn] = py
		dz[dn] = pz
		dv[dn] = value
		dk[dn] = k
		dn += 1

	func _drop_tick(delta: float) -> void:
		var pick2 := pickup_m() * pickup_m()
		var collect2 := COLLECT_M * COLLECT_M
		var far2 := DROP_FAR_M * DROP_FAR_M
		var chest2 := maxf(CHEST_PICKUP_M, pickup_m()) ** 2
		var step := HOME_MS * delta
		var i := dn - 1
		while i >= 0:
			var ax := _pos.x - dx[i]
			var az := _pos.z - dz[i]
			var a2 := ax * ax + az * az
			var is_chest: bool = dk[i] == CHEST
			if a2 <= collect2:
				_collect(i)
			elif a2 > (far2 * 4.0 if is_chest else far2):
				_remove_drop(i)
			elif a2 <= (chest2 if is_chest else pick2):
				var al := sqrt(a2)
				var move := minf(step, al) / al
				dx[i] += ax * move
				dz[i] += az * move
				dy[i] += (_pos.y - dy[i]) * minf(move, 1.0)
			i -= 1

	func _collect(i: int) -> void:
		match dk[i]:
			GEM:
				add_xp(dv[i])
			MED:
				health = minf(health + MED_HEAL, max_health)
			CHEST:
				open_chest()
		_remove_drop(i)

	func _remove_drop(i: int) -> void:
		dn -= 1
		dx[i] = dx[dn]
		dy[i] = dy[dn]
		dz[i] = dz[dn]
		dv[i] = dv[dn]
		dk[i] = dk[dn]

	## A chest: health, and a choice for nothing.
	func open_chest() -> void:
		chests += 1
		health = minf(health + CHEST_HEAL, max_health)
		pending += 1

	func xp_needed() -> int:
		return xp_to_next(level)

	static func xp_to_next(l: int) -> int:
		return XP_FIRST + XP_STEP * (l - 1)

	func add_xp(value: int) -> void:
		xp += value
		while xp >= xp_needed():
			xp -= xp_needed()
			level += 1
			pending += 1

	## A landing, from the rider's `landed` signal: XP for the tricks in it.
	func landed(result: String, tricks: int) -> void:
		if dead:  # killed in the air: the result is already in the career file
			return
		if result == "clean":
			add_xp(TRICK_XP * tricks)
		elif result in ["hard", "stumble"]:
			add_xp(TRICK_XP * tricks / 2)

	## The rider has been put back on the ground, for what that costs.
	func put_back() -> void:
		backs += 1
		health -= BACK_COST
		damage_taken += BACK_COST
		if health <= 0.0 and not dead:  # paid between ticks: dead now, before the next tick's heals
			_die()

	# --- Level-ups ---

	func _offer_tick(delta: float) -> void:
		if not offer.is_empty():
			offer_left -= delta / speed
			if offer_left <= 0.0:
				choose(0)
			return
		_next_offer()

	## Puts the next pending choice on offer, if one is waiting. With nothing left to upgrade it is first
	## aid and no slow time, as there is nothing to choose.
	func _next_offer() -> void:
		speed = 1.0
		while pending > 0 and offer.is_empty():
			pending -= 1
			var list := make_offer()
			if list.is_empty():
				health = minf(health + FIRST_AID_HEAL, max_health)
				continue
			offers += 1
			if instant_pick:
				_apply(list[0])
				continue
			offer = list
			offer_left = OFFER_S
			speed = SLOW

	## What a level-up offers: three of what can still be had, at random, a new gun first while there is
	## one, or all of them plus first aid when fewer are left. Slots fill from level-ups; with a kind's
	## slots full only what is held comes up.
	func make_offer() -> Array:
		var pool := upgrade_pool()
		var out: Array = []
		var new_guns := pool.filter(func(c): return c.type == "weapon" and c.level == 1)
		if not new_guns.is_empty():  # first, so that the pick after 5 s fills the gun slots
			var gun: Dictionary = new_guns[rng.randi_range(0, new_guns.size() - 1)]
			pool.erase(gun)
			out.append(gun)
		while not pool.is_empty() and out.size() < OFFER:
			out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
		if out.is_empty():
			return out
		if out.size() < OFFER:
			out.append({"id": "first_aid", "type": "first_aid", "level": 0, "name": "First aid",
					"text": "+%d health" % int(FIRST_AID_HEAL)})
		return out

	## Everything a level-up could give now.
	func upgrade_pool() -> Array:
		var pool: Array = []
		for id in WEAPONS:
			var lvl: int = weapons.get(id, 0)
			if lvl >= LEVEL_MAX or (lvl == 0 and weapons.size() >= WEAPON_SLOTS):
				continue
			pool.append({"id": id, "type": "weapon", "level": lvl + 1, "name": WEAPONS[id].name, "text": WEAPONS[id].text})
		for id in PASSIVES:
			var lvl: int = passives.get(id, 0)
			if lvl >= LEVEL_MAX or (lvl == 0 and passives.size() >= PASSIVE_SLOTS):
				continue
			pool.append({"id": id, "type": "passive", "level": lvl + 1, "name": PASSIVES[id].name, "text": PASSIVES[id].text})
		return pool

	## Takes choice i of what is on offer.
	func choose(i: int) -> void:
		if i < 0 or i >= offer.size():
			return
		_apply(offer[i])
		offer = []
		_next_offer()

	## An upgrade: into the run's own tables. There is no rider here to write to.
	func _apply(c: Dictionary) -> void:
		match c.type:
			"weapon":
				weapons[c.id] = c.level
			"passive":
				passives[c.id] = c.level
				if c.id == "max_health":
					max_health += PASSIVES.max_health.each
					health += PASSIVES.max_health.each
			"first_aid":
				health = minf(health + FIRST_AID_HEAL, max_health)

	# --- The courses ---

	## The courses that stay live, the order a shuttle drops the rider in, and the line the gate points
	## down, counted as started at arc length gate_s.
	func add_courses(list: Array, order: Array, first = null, gate_s := 0.0) -> void:
		tracks = []
		_marks = {}
		shuttle_order = order
		for c in list:
			var ti := tracks.size()
			tracks.append({"course": c, "started": c == first, "paid": floori(gate_s / CHECKPOINT_M) if c == first else 0, "runs": 0})
			_mark(c.points[0], START_R_M, MARK_START, ti, 0)
			var k := 1
			while k * CHECKPOINT_M <= c.length:
				_mark(c.point_at(k * CHECKPOINT_M), CHECK_R_M, MARK_CHECK, ti, k)
				k += 1
			_mark(c.points[-1], FINISH_R_M, MARK_FINISH, ti, 0)
			_mark(c.points[-1], SHUTTLE_R_M, MARK_SHUTTLE, ti, 0)

	func _mark(p: Vector3, r: float, type: int, ti: int, k: int) -> void:
		var row := [p.x, p.y, p.z, r * r, type, ti, k]
		for cx in range(floori((p.x - r) / MARK_CELL), floori((p.x + r) / MARK_CELL) + 1):
			for cz in range(floori((p.z - r) / MARK_CELL), floori((p.z + r) / MARK_CELL) + 1):
				var key := Vector2i(cx, cz)
				if not _marks.has(key):
					_marks[key] = []
				_marks[key].append(row)

	## What the rider is riding through now. Marks are looked up by where the rider is, so 19 courses and
	## their 400 checkpoints cost one dictionary read.
	func _track_tick(delta: float) -> void:
		var in_shuttle := -1
		var list: Variant = _marks.get(Vector2i(floori(_pos.x / MARK_CELL), floori(_pos.z / MARK_CELL)))
		if list != null:
			for m in list:
				var ax: float = m[0] - _pos.x
				var az: float = m[2] - _pos.z
				if ax * ax + az * az > m[3] or absf(m[1] - _pos.y) > MARK_Y_M:
					continue
				var tr: Dictionary = tracks[m[5]]
				match m[4]:
					MARK_START:
						if not tr.started or tr.paid > 0:
							tr.started = true
							tr.paid = 0
					MARK_CHECK:
						if tr.started and m[6] > tr.paid:  # a later one than any paid: pay it, and those skipped are gone
							tr.paid = m[6]
							checkpoints += 1
							add_xp(CHECKPOINT_XP)
					MARK_FINISH:
						if tr.started:
							tr.started = false
							tr.paid = 0
							tr.runs += 1
							courses_done += 1
							open_chest()
					MARK_SHUTTLE:
						in_shuttle = m[5]
		if in_shuttle >= 0 and _speed < STOP_MS:
			shuttle_s += delta
			if shuttle_s >= SHUTTLE_S and shuttle_ready == null:
				shuttle_ready = next_course(tracks[in_shuttle].course)
		else:
			shuttle_s = 0.0

	## The course a shuttle at c's finish drops the rider at: the next in the order, the first of it for
	## a course not on it.
	func next_course(c):
		if shuttle_order.is_empty():
			return tracks[(_track_of(c) + 1) % tracks.size()].course
		var at := shuttle_order.find(c)
		return shuttle_order[(at + 1) % shuttle_order.size()]

	func _track_of(c) -> int:
		for i in tracks.size():
			if tracks[i].course == c:
				return i
		return -1

	## The rider has been moved (a shuttle's drop): the stop is over. The zombies round the last place stay
	## there, and the leg after next finds them behind and far off.
	func moved() -> void:
		shuttle_ready = null
		shuttle_s = 0.0

	## The nearest start not yet under way: {name, m, dir (horizontal unit)}, or {}.
	func nearest_start(pos: Vector3) -> Dictionary:
		var best := {}
		var best_d := INF
		for tr in tracks:
			if tr.started:
				continue
			var p: Vector3 = tr.course.points[0]
			var d := Vector2(p.x - pos.x, p.z - pos.z).length()
			if d < best_d:
				best_d = d
				best = {"name": tr.course.name, "m": d, "dir": Vector3(p.x - pos.x, 0.0, p.z - pos.z).normalized()}
		return best


## How hard the rider is carving, 0 to 1: read from it, for the rooster tail. The steer put through the
## edges, on the snow and with no brake.
static func carve_of(r) -> float:
	if not r.on_snow or r.brake or r.fallen:
		return 0.0
	return absf(r.steer)


## The line a gate on event e rides: from the gate across to course c and on down it. c itself if the
## event has no gate. join_s() gives where on c it joins.
static func way_on(e: Dictionary, c, terrain: Node):
	if not e.has("gate"):
		return c
	var join := join_s(e, c)
	var o = c.get_script().new()
	o.name = c.name
	o.kind = c.kind
	var a := Vector2(e.gate[0], e.gate[1])
	var end: Vector3 = c.point_at(join)
	var b := Vector2(end.x, end.z)
	var steps := maxi(ceili(a.distance_to(b) / LINE_STEP_M), 1)
	for k in steps:
		var q := a.lerp(b, float(k) / steps)
		o.points.append(Vector3(q.x, terrain.data.get_height(Vector3(q.x, 0.0, q.y)) + 1.0, q.y))
	o.points.append(end)
	for i in c.points.size():
		if c.s[i] > join + 0.01:
			o.points.append(c.points[i])
	o._measure()
	return o


## The arc length on c that a gate's way on joins it at; 0 with no gate.
static func join_s(e: Dictionary, c) -> float:
	if not e.has("gate"):
		return 0.0
	return minf(float(c.locate(Vector3(e.gate[0], 0.0, e.gate[1])).s) + GATE_JOIN_M, c.length)


## What draws a run: one MultiMeshInstance3D of zombies, one of what they drop, a line for each shot and
## snow off the rooster tail. It reads the run; nothing in the run knows it is there.
class View extends Node3D:
	const FLOATS := 16            # an instance in a MultiMesh buffer: 12 of transform and 4 of colour
	const COLORS: Array[Color] = [Color(0.36, 0.5, 0.3), Color(0.62, 0.48, 0.22), Color(0.72, 0.2, 0.14), Color(0.42, 0.15, 0.5)]
	const DROP_COLORS: Array[Color] = [Color(0.3, 0.75, 1.0), Color(0.95, 0.15, 0.2), Color(1.0, 0.8, 0.2)]
	const DROP_SCALE: Array[float] = [0.3, 0.45, 1.1]
	const FX_S := 0.08            # s a shot's line shows
	const FX_COLORS := {"rifle": Color(1.0, 0.95, 0.6), "sniper": Color(0.7, 0.95, 1.0), "avalauncher": Color(1.0, 0.6, 0.2), "blast": Color(1.0, 0.4, 0.1)}

	var _zombies := MultiMesh.new()
	var _drops := MultiMesh.new()
	var _zbuf := PackedFloat32Array()
	var _dbuf := PackedFloat32Array()
	var _lines := ImmediateMesh.new()
	var _shots: Array = []        # [{a, b, kind, left}]
	var _snow: CPUParticles3D

	func _init() -> void:
		name = "SurvivalView"
		_zombies = _multimesh(_zombie_mesh(), CAP)
		_zbuf.resize(CAP * FLOATS)
		var gem := SphereMesh.new()
		gem.radius = 0.5
		gem.height = 1.0
		gem.radial_segments = 6
		gem.rings = 3
		_drops = _multimesh(gem, DROPS_MAX)
		_dbuf.resize(DROPS_MAX * FLOATS)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		var lines := MeshInstance3D.new()
		lines.mesh = _lines
		lines.material_override = mat
		lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lines.extra_cull_margin = 300.0
		add_child(lines)
		_snow = CPUParticles3D.new()
		_snow.amount = 80
		_snow.lifetime = 0.5
		_snow.emitting = false
		_snow.local_coords = false
		_snow.spread = 25.0
		_snow.gravity = Vector3(0.0, -9.8, 0.0)
		_snow.initial_velocity_min = 6.0
		_snow.initial_velocity_max = 12.0
		var flake := SphereMesh.new()
		flake.radius = 0.06
		flake.height = 0.12
		flake.radial_segments = 4
		flake.rings = 2
		_snow.mesh = flake
		add_child(_snow)

	func _multimesh(mesh: Mesh, cap: int) -> MultiMesh:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = cap
		mm.visible_instance_count = 0
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		add_child(mmi)
		return mm

	## A figure with its feet at the origin, arms out along -z: boxes in one surface.
	func _zombie_mesh() -> Mesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in [[Vector3(0.14, 0.8, 0.16), Vector3(-0.12, 0.4, 0.0)], [Vector3(0.14, 0.8, 0.16), Vector3(0.12, 0.4, 0.0)],
				[Vector3(0.42, 0.62, 0.22), Vector3(0.0, 1.11, 0.0)], [Vector3(0.22, 0.24, 0.24), Vector3(0.0, 1.56, -0.03)],
				[Vector3(0.1, 0.1, 0.6), Vector3(-0.26, 1.28, -0.3)], [Vector3(0.1, 0.1, 0.6), Vector3(0.26, 1.28, -0.3)]]:
			var box := BoxMesh.new()
			box.size = part[0]
			st.append_from(box, 0, Transform3D(Basis.IDENTITY, part[1]))
		st.generate_normals()
		return st.commit()

	## Shows the run as it is now.
	func sync(r, delta: float, snow_from: Vector3, snow_dir: Vector3) -> void:
		for i in r.n:
			var b: int = i * FLOATS
			var k: int = r.kind[i]
			var s: float = KIND_SCALE[k]
			var fx: float = r.fx_dir[i]
			var fz: float = r.fz_dir[i]
			_zbuf[b] = -fz * s
			_zbuf[b + 1] = 0.0
			_zbuf[b + 2] = -fx * s
			_zbuf[b + 3] = r.x[i]
			_zbuf[b + 4] = 0.0
			_zbuf[b + 5] = s
			_zbuf[b + 6] = 0.0
			_zbuf[b + 7] = r.y[i]
			_zbuf[b + 8] = fx * s
			_zbuf[b + 9] = 0.0
			_zbuf[b + 10] = -fz * s
			_zbuf[b + 11] = r.z[i]
			var c: Color = COLORS[k]
			_zbuf[b + 12] = c.r
			_zbuf[b + 13] = c.g
			_zbuf[b + 14] = c.b
			_zbuf[b + 15] = 1.0
		_zombies.buffer = _zbuf
		_zombies.visible_instance_count = r.n
		for i in r.dn:
			var b: int = i * FLOATS
			var k: int = r.dk[i]
			var s: float = DROP_SCALE[k]
			_dbuf[b] = s
			_dbuf[b + 1] = 0.0
			_dbuf[b + 2] = 0.0
			_dbuf[b + 3] = r.dx[i]
			_dbuf[b + 4] = 0.0
			_dbuf[b + 5] = s
			_dbuf[b + 6] = 0.0
			_dbuf[b + 7] = r.dy[i] + 0.6
			_dbuf[b + 8] = 0.0
			_dbuf[b + 9] = 0.0
			_dbuf[b + 10] = s
			_dbuf[b + 11] = r.dz[i]
			var c: Color = DROP_COLORS[k]
			_dbuf[b + 12] = c.r
			_dbuf[b + 13] = c.g
			_dbuf[b + 14] = c.b
			_dbuf[b + 15] = 1.0
		_drops.buffer = _dbuf
		_drops.visible_instance_count = r.dn
		_draw_shots(r, delta)
		_snow.emitting = r.rooster_on
		if r.rooster_on:
			_snow.global_position = snow_from
			_snow.direction = snow_dir + Vector3.UP * 0.5

	func _draw_shots(r, delta: float) -> void:
		for f in r.fx:
			f["left"] = FX_S * (6.0 if f.kind == "blast" else 1.0)
			_shots.append(f)
		r.fx.clear()
		_lines.clear_surfaces()
		var i := _shots.size() - 1
		while i >= 0:
			_shots[i].left -= delta
			if _shots[i].left <= 0.0:
				_shots.remove_at(i)
			i -= 1
		if _shots.is_empty():
			return
		_lines.surface_begin(Mesh.PRIMITIVE_LINES)
		for f in _shots:
			_lines.surface_set_color(FX_COLORS.get(f.kind, Color.WHITE))
			if f.kind == "blast":
				var radius: float = f.a.distance_to(f.b)
				for k in 16:
					_lines.surface_add_vertex(f.a + Vector3(cos(k * TAU / 16.0), 0.3, sin(k * TAU / 16.0)) * Vector3(radius, 1.0, radius))
					_lines.surface_add_vertex(f.a + Vector3(cos((k + 1) * TAU / 16.0), 0.3, sin((k + 1) * TAU / 16.0)) * Vector3(radius, 1.0, radius))
			else:
				_lines.surface_add_vertex(f.a)
				_lines.surface_add_vertex(f.b)
		_lines.surface_end()
