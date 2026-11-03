extends Node
## The sound layer (autoload "Sound", task A1). It reads the rider, the ride and the bus each physics
## frame, after they have moved, and plays what they did; it writes to none of them, so a ride comes out
## the same with it or without it (tools/validate.sh compares the two, frame by frame). The sounds are
## made in code (scripts/sound_synth.gd). An autoload, so the bus's engine outlives the map it leaves.
##
## The loudness of what the rider does is one rule, the power the rider's own physics spends on it:
## 10 log10(P / P_FULL_W) on the player, so a term twice as strong is 3 dB louder. That a fixed share of
## that power becomes sound is a choice, not a measurement, and P_FULL_W sets where it sits in the mix.
##   - the wind: drag power, ½ ρ C_dA v³ (rider.gd's _drag), so a tuck is 3.6 dB under standing;
##   - the snow: friction power, μ m g n_y v, with the μ rider.gd's _on_snow uses: the glide's for the
##     hiss, the skid's share and the brake's for the scrape;
##   - on water, the rush: the planing drag's power (rider.gd's planing_drag), and no snow;
##   - on a rail or ledge, the steel's or the concrete's μ, held while `grinding`;
##   - in the air, on a wall and sunk, no snow.
## A landing is the energy into the snow, m g EFH, on the same footing: 10 log10(EFH / EFH_FULL_M).
##
## Buses (default_bus_layout.tres): Effects and Wind go to Master; Settings sets their volumes. The
## rider's own sounds have no position. The other riders and the zombies do, heard at the camera.

const Synth = preload("res://scripts/sound_synth.gd")
const Rider = preload("res://scripts/rider.gd")

const EFFECTS := &"Effects"
const WIND := &"Wind"
const P_FULL_W := 10000.0   # W at 0 dB: the brake's friction power at 20 m/s (0.65 m g v, riders/ski.tres)
const EFH_FULL_M := 6.0     # m at 0 dB: twice EFH_CRASH, so a crash at the limit has 3 dB left over
const CRASH_MIN_DB := -12.0 # a crash always reads, however low it came down from; a choice
const SILENT_DB := -60.0    # at or under this a loop stops
const RISE_DB_S := 300.0    # how fast a loop's level follows: a silent loop is up in a fifth of a second ...
const FALL_DB_S := 150.0    # ... and down again in under half a second
const GATE_M := 25.0        # ride.gd's GATE_M: its poles stand at the middle of each stretch
const PITCH_V := 30.0       # m/s at which the hiss and wind are at their brightest
const OTHER_VOICES := 3     # the other riders in a heat of four
const GROAN_VOICES := 3     # zombies heard at once: "one player for the nearest few"
const GROAN_M := 60.0       # the furthest a zombie is heard from
const RIFLE_GAP_S := 0.05   # s between rifle sounds, when guns fire together
const HEARD_MAX := 64

## Levels of what has no rule of its own, a choice.
const LEVEL := {"wall": -12.0, "manual": -16.0, "steel_on": -10.0, "concrete_on": -10.0, "beep": -8.0,
		"go": -6.0, "gate": -24.0, "gate_miss": -14.0, "checkpoint": -14.0, "finish": -6.0, "best": -4.0,
		"door": -8.0, "shot": -12.0, "target": -14.0, "rifle": -16.0, "groan": 0.0}
const ENGINE_DB := -8.0
const LOOPS := {"hiss": EFFECTS, "scrape": EFFECTS, "rush": EFFECTS, "steel": EFFECTS, "concrete": EFFECTS,
		"engine": EFFECTS, "wind": WIND}
const QUIET := {"hiss": SILENT_DB, "scrape": SILENT_DB, "rush": SILENT_DB, "steel": SILENT_DB,
		"concrete": SILENT_DB, "wind": SILENT_DB}

## The last sounds played: {name, db, frame (physics), pos (a Vector3, or null for the rider's own)}.
## What the test reads.
var heard: Array = []
## name -> Loop, the running sounds (LOOPS).
var loops := {}
var others: Array = []      # Loop per other rider, with AudioStreamPlayer3D
var groans: Array = []      # AudioStreamPlayer3D per zombie heard

var _bank := {}
var _voices: Array = []     # AudioStreamPlayer for the rider's own one-shots
var _voices_3d: Array = []  # AudioStreamPlayer3D for the others' landings
var _rng := RandomNumberGenerator.new()  # its own: the global generator stays as the game left it
var _maps: Node
var _on_bus := false
var _preview_wind_s := 0.0
var _ride: Node
var _rider: Node
var _state := -1
var _count_shown := -1
var _best_before := INF
var _gate := 0
var _missed := 0
var _checkpoint := 0.0
var _was_grinding := false
var _grind_rail := false    # what it is on: a grind's end comes after the rider has let go of it
var _race_shots := 0
var _race_standing := -1
var _zombie_shots := 0
var _zombie_checks := 0
var _rifle_wait := 0.0
var _groan_wait := 0.0
var _groan_next := 0
var _other_seen := {}


class Loop:
	var player: Node        # AudioStreamPlayer or AudioStreamPlayer3D, which play alike
	var db := SILENT_DB

	func _init(p: Node) -> void:
		player = p
		player.volume_db = db

	## Move towards a level, playing only while there is something to hear.
	func level(target: float, delta: float, pitch := 1.0) -> void:
		db = move_toward(db, target, (RISE_DB_S if target > db else FALL_DB_S) * delta)
		player.volume_db = db
		player.pitch_scale = pitch
		if db <= SILENT_DB:
			if player.playing:
				player.stop()
		elif not player.playing:
			player.play()


func _ready() -> void:
	process_physics_priority = 1000  # after the rider and the ride, so it reads this frame's
	_rng.seed = 0x51
	_maps = get_node_or_null("/root/Maps")


## dB for a power (W) the rider's physics spends.
static func power_db(watts: float) -> float:
	if watts <= 0.0:
		return SILENT_DB
	return clampf(10.0 * log(watts / P_FULL_W) / log(10.0), SILENT_DB, 0.0)


## Drag power, ½ ρ C_dA v³ (W).
static func wind_watts(v: float, cda: float) -> float:
	return 0.5 * Rider.RHO * cda * v * v * v


## Friction power, μ m g n_y v (W).
static func friction_watts(mu: float, v: float, ny := 1.0) -> float:
	return mu * Rider.MASS * Rider.G * maxf(ny, 0.0) * v


## dB of a landing at this EFH (m): the energy into the snow, m g EFH.
static func thump_db(efh: float) -> float:
	return clampf(10.0 * log(maxf(efh, 1e-6) / EFH_FULL_M) / log(10.0), SILENT_DB, 0.0)


## dB of a crash at this EFH (m): as a landing, but always heard.
static func crash_db(efh: float) -> float:
	return maxf(thump_db(efh), CRASH_MIN_DB)


## Share of the rider's speed across the plank, 0 on a clean carve: as rider.gd's _on_snow reads it.
static func skid_of(r: Node) -> float:
	var spd: float = r.velocity.length()
	if spd < 0.05:
		return 0.0
	var n: Vector3 = r.ground_normal
	var fwd: Vector3 = (r.heading - n * r.heading.dot(n)).normalized()
	return absf(r.velocity.dot(fwd.cross(n))) / spd


## The level (dB) each running sound of this rider should be at now.
static func levels(r: Node) -> Dictionary:
	var out := QUIET.duplicate()
	if r.sunk:
		return out
	var p: Resource = r.profile
	var v: float = r.velocity.length()
	if r.grinding:
		v = maxf(v, absf(r.grind_v))
	out.wind = power_db(wind_watts(v, p.cda_tuck if r.tuck else p.cda_up))
	if r.grinding:
		if r._grind_body is Node and r._grind_body.is_in_group("rail"):
			out.steel = power_db(friction_watts(p.mu_steel, v))
		else:
			out.concrete = power_db(friction_watts(p.mu_concrete, v))
	elif r.on_water:
		out.rush = power_db(Rider.MASS * r.planing_drag(v) * v)
	elif r.on_snow and not r.wall_riding:
		var ny: float = r.ground_normal.y
		if r.fallen:
			out.scrape = power_db(friction_watts(Rider.MU_FALL, v, ny))
		else:
			out.hiss = power_db(friction_watts(p.mu_glide, v, ny))
			out.scrape = power_db(friction_watts(p.mu_skid * skid_of(r) + (p.mu_brake if r.brake else 0.0), v, ny))
	return out


## Plays a one-shot, on the rider unless it has a place. Level from LEVEL unless given.
func play(what: String, db := NAN, at: Variant = null, pitch := 1.0) -> void:
	_build()
	var level: float = LEVEL.get(what, 0.0) if is_nan(db) else db
	var voice: Node = _free_voice(_voices if at == null else _voices_3d)
	voice.stream = _bank[what]
	voice.volume_db = level
	voice.pitch_scale = pitch
	if at != null:
		voice.global_position = at
	voice.play()
	_note(what, level, at)


## A taste of a volume just changed on the settings screen.
func preview(setting: String) -> void:
	_build()
	if setting == "volume_wind":
		_preview_wind_s = 0.6
	else:
		play("beep")


func _note(what: String, level: float, at: Variant) -> void:
	heard.append({"name": what, "db": level, "frame": Engine.get_physics_frames(), "pos": at})
	if heard.size() > HEARD_MAX:
		heard.pop_front()


## One not playing, or the one that has played longest.
func _free_voice(pool: Array) -> Node:
	for v in pool:
		if not v.playing:
			return v
	var longest: Node = pool[0]
	for v in pool:
		if v.get_playback_position() > longest.get_playback_position():
			longest = v
	return longest


## The bank and the players, once, the first time a map or a sound wants them.
func _build() -> void:
	if not _bank.is_empty():
		return
	_bank = Synth.make_all()
	for what in LOOPS:
		var p := AudioStreamPlayer.new()
		p.name = "Loop_%s" % what
		p.stream = _bank[what]
		p.bus = LOOPS[what]
		add_child(p)
		loops[what] = Loop.new(p)
	for i in 8:
		var v := AudioStreamPlayer.new()
		v.bus = EFFECTS
		add_child(v)
		_voices.append(v)
	for i in 4:
		_voices_3d.append(_player_3d())
	for i in OTHER_VOICES:
		var o := _player_3d()
		o.stream = _bank.hiss
		others.append(Loop.new(o))
	for i in GROAN_VOICES:
		var g := _player_3d()
		g.stream = _bank.groan
		groans.append(g)


func _player_3d() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = EFFECTS
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.unit_size = 8.0       # at its level within 8 m, then 6 dB down each time the distance doubles
	p.max_distance = GROAN_M * 2.0
	add_child(p)
	return p


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_ride):
		_find_ride()
	if _bank.is_empty():
		return
	_read_bus(delta)
	_preview_wind_s = maxf(_preview_wind_s - delta, 0.0)
	var want: Dictionary = QUIET
	if is_instance_valid(_ride) and is_instance_valid(_rider):
		var st: int = _ride.state
		if not _on_bus and st in [_ride.State.RIDE, _ride.State.DONE]:
			want = levels(_rider)
		_read_ride(st)
		_read_grind()
		_read_biathlon()
		_read_survival(delta)
		_read_others(delta)
		_state = st
	var v: float = _rider.velocity.length() if is_instance_valid(_rider) else 0.0
	var pitch := lerpf(0.85, 1.3, clampf(v / PITCH_V, 0.0, 1.0))
	for what in QUIET:
		var target: float = want[what]
		if what == "wind" and _preview_wind_s > 0.0:
			target = maxf(target, -12.0)
		loops[what].level(target, delta, pitch)


## The map's Ride node, once it has made its rider: a map loaded by the bus has a new one, and a test's
## scene may have none (test_runs.gd rides its own rider, and then there is nothing to hear).
func _find_ride() -> void:
	_ride = null
	_rider = null
	for child in get_tree().root.get_children():
		var ride: Node = child.get_node_or_null("Ride")
		if ride and ride.get("rider") != null:
			_build()
			_ride = ride
			_rider = ride.rider
			_rider.landed.connect(_on_landed)
			_rider.crashed.connect(_on_crashed)
			_rider.wall_rode.connect(_on_wall_rode)
			_rider.grinded.connect(_on_grinded)
			_rider.manualled.connect(_on_manualled)
			_state = -1
			_count_shown = -1
			_was_grinding = false
			_other_seen = {}
			return


## The count's beeps on the frames its number changes, as the HUD shows it; a gate; a checkpoint; the finish.
func _read_ride(st: int) -> void:
	var states: Dictionary = _ride.State
	if st == states.COUNT:
		var shown := ceili(_ride.count)
		if shown != _count_shown and shown > 0:
			play("beep")
		_count_shown = shown
	else:
		_count_shown = -1
		if st == states.RIDE and _state == states.COUNT:
			play("go")
			# A free ride (R2) counts down with no course, so it has no best to beat.
			_best_before = INF if _ride.course == null else _ride.best.get(_ride._best_key(_ride.course), INF)
	if st == states.DONE and _state == states.RIDE:
		var now: float = INF if _ride.course == null else _ride.best.get(_ride._best_key(_ride.course), INF)
		play("best" if now < _best_before else "finish")
	if _ride.course == null:
		return
	# A slalom counts its gates; any other run has its poles every GATE_M (ride.gd's _gates).
	var gate: int = _ride._next_gate if not _ride.course.gates.is_empty() else floori(_ride.s / GATE_M + 0.5)
	if st == states.RIDE and _ride.survival == null and _ride.active_event.get("format", "") != "freeride":
		if _ride._missed > _missed:
			play("gate_miss")
		elif gate > _gate:
			play("gate")
		if _ride.checkpoint > _checkpoint:
			play("checkpoint")
	# s can step back as the rider skids about, and that's no new gate; a respawn is further back.
	if gate > _gate or gate < _gate - 1:
		_gate = gate
	_missed = _ride._missed
	_checkpoint = _ride.checkpoint


## A clank as the rider locks onto a rail or ledge; the running sound itself is in levels().
func _read_grind() -> void:
	if _rider.grinding and not _was_grinding:
		_grind_rail = _rider._grind_body is Node and _rider._grind_body.is_in_group("rail")
		play("steel_on" if _grind_rail else "concrete_on")
	_was_grinding = _rider.grinding


func _read_biathlon() -> void:
	var race: Variant = _ride.race
	if race == null:
		_race_shots = 0
		_race_standing = -1
		return
	if race.shots > _race_shots:
		play("shot")
	_race_shots = race.shots
	var standing: int = race.bank.standing()
	if _race_standing >= 0 and standing < _race_standing:
		play("target")
	_race_standing = standing


## The rifle when the guns have fired, a checkpoint when a run pays one, and a groan now and then from
## one of the nearest few zombies, where it stands, with its own pitch.
func _read_survival(delta: float) -> void:
	var run: Variant = _ride.survival
	if run == null:
		_zombie_shots = 0
		_zombie_checks = 0
		return
	_rifle_wait -= delta
	if run.stats.shots > _zombie_shots and _rifle_wait <= 0.0:
		play("rifle")
		_rifle_wait = RIFLE_GAP_S
	_zombie_shots = run.stats.shots
	if run.checkpoints > _zombie_checks:
		play("checkpoint")
	_zombie_checks = run.checkpoints
	_groan_wait -= delta
	if _groan_wait > 0.0:
		return
	_groan_wait = _rng.randf_range(0.5, 1.5)
	var near := _nearest_zombies(run)
	if near.is_empty():
		return
	_groan_next = (_groan_next + 1) % near.size()
	var at: Vector3 = near[_groan_next]
	for g in groans:
		if not g.playing:
			g.global_position = at
			g.volume_db = LEVEL.groan
			g.pitch_scale = _rng.randf_range(0.85, 1.15)
			g.play()
			_note("groan", LEVEL.groan, at)
			return


## The places of the GROAN_VOICES nearest zombies within GROAN_M of the rider, nearest first.
func _nearest_zombies(run: Variant) -> Array:
	var from: Vector3 = _rider.global_position
	var near: Array = []    # [dist², Vector3]
	for i in run.n:
		var d2 := Vector3(run.x[i], run.y[i], run.z[i]).distance_squared_to(from)
		if d2 < GROAN_M * GROAN_M and (near.size() < GROAN_VOICES or d2 < near[-1][0]):
			near.append([d2, Vector3(run.x[i], run.y[i], run.z[i])])
			near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			if near.size() > GROAN_VOICES:
				near.pop_back()
	return near.map(func(e: Array) -> Vector3: return e[1])


## Each other rider's snow where it is, and its landings and crashes there.
func _read_others(delta: float) -> void:
	var list: Array = _ride.others
	for i in others.size():
		var loop: Loop = others[i]
		if i >= list.size() or not is_instance_valid(list[i].rider):
			loop.level(SILENT_DB, delta)
			continue
		var r: Node = list[i].rider
		var id := r.get_instance_id()
		if not _other_seen.has(id):
			_other_seen[id] = true
			r.landed.connect(_on_other_landed)
			r.crashed.connect(_on_other_crashed)
		var lv := levels(r)
		loop.player.global_position = r.global_position
		loop.level(maxf(lv.hiss, lv.scrape), delta)


## The bus: the door as it is boarded and as it arrives, the engine through the loading screen.
func _read_bus(delta: float) -> void:
	var on: bool = _maps != null and _maps._loading != ""
	if on != _on_bus:
		_on_bus = on
		play("door")
	loops.engine.level(ENGINE_DB if on else SILENT_DB, delta)


func _on_landed(l: Dictionary) -> void:
	if l.result == "crash":
		play("crash", crash_db(l.efh))
	else:
		play("thump", thump_db(l.efh))


## Only a wall: a crash on landing has had its sound from `landed`. A wall's hit is taken as a landing
## from the height that gives its speed into the wall, v²/2g (rider.gd's WALL_CRASH_V and EFH_CRASH).
func _on_crashed(c: Dictionary) -> void:
	if c.why == "wall":
		play("wall_crash", crash_db(c.into * c.into / (2.0 * Rider.G)))


func _on_wall_rode(_w: Dictionary) -> void:
	play("wall")


func _on_grinded(_g: Dictionary) -> void:
	play("steel_on" if _grind_rail else "concrete_on", LEVEL.steel_on - 6.0)


func _on_manualled(_m: Dictionary) -> void:
	play("manual")


func _on_other_landed(l: Dictionary) -> void:
	if l.result == "crash":
		play("crash", crash_db(l.efh), l.pos)
	else:
		play("thump", thump_db(l.efh), l.pos)


func _on_other_crashed(c: Dictionary) -> void:
	if c.why == "wall":
		play("wall_crash", crash_db(c.into * c.into / (2.0 * Rider.G)), c.pos)
