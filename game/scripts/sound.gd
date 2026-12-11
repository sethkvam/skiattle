extends Node
## Procedural audio controller autoload ("Sound").
##
## Runs after the rider and ride manager each physics tick (`process_physics_priority = 1000`),
## strictly reading their state without mutating any gameplay object or the global RNG so physics
## traces remain frame-for-frame identical with or without audio. All audio clips are synthesized in
## code by `scripts/sound_synth.gd`. Living as an autoload lets the bus engine loop persist across
## map scene transitions.
##
## Continuous sound loudness follows one physics-based rule: `10 * log10(P / P_FULL_W)` where `P` is
## the mechanical power dissipated by that interaction (doubling power adds 3 dB):
## - Wind: aerodynamic drag power `0.5 * rho * C_dA * v^3` (tucking drops wind by about 3.6 dB).
## - Snow: surface friction power `mu * m * g * n_y * v` split into glide hiss and skid/brake scrape.
## - Water: planing drag power for the water rush loop, silencing snow loops.
## - Grinds: steel or concrete friction power while grinding a rail or ledge.
## - Airborne, wall-riding, or sunk: snow loops silent.
## Landing thumps and crashes follow impact energy (`m * g * EFH`) via `10 * log10(EFH / EFH_FULL_M)`.
##
## Audio routes through the `Effects` and `Wind` buses (controlled by Settings) into `Master`.
## Player sounds are non-positional, while rival riders and survival zombies use 3D positional audio.

const Synth = preload("res://scripts/sound_synth.gd")
const Rider = preload("res://scripts/rider.gd")

## AudioServer bus name for surface, impact, UI, and world sound effects.
const EFFECTS := &"Effects"
## AudioServer bus name for the rider wind loop.
const WIND := &"Wind"
## Reference dissipation power in watts corresponding to 0 dB (brake friction at 20 m/s on skis).
const P_FULL_W := 10000.0
## Reference equivalent fall height in metres corresponding to 0 dB (twice EFH_CRASH).
const EFH_FULL_M := 6.0
## Minimum crash loudness in dB so low-height crashes remain clearly audible.
const CRASH_MIN_DB := -12.0
## Threshold in dB at or below which continuous loops stop playback.
const SILENT_DB := -60.0
## Slew rate in dB/s when ramping a continuous loop upward.
const RISE_DB_S := 300.0
## Slew rate in dB/s when ramping a continuous loop downward.
const FALL_DB_S := 150.0
## Gate spacing in metres matching `markers.gd` so regular course poles tick as the rider passes them.
const GATE_M := 25.0
## Reference speed in m/s at which continuous surface and wind loops reach their maximum pitch shift.
const PITCH_V := 30.0
## Number of positional snow-loop players allocated for rival riders in a 4-rider heat.
const OTHER_VOICES := 3
## Number of positional groan players allocated for the nearest survival zombies.
const GROAN_VOICES := 3
## Maximum distance in metres from the rider at which a zombie can trigger a groan.
const GROAN_M := 60.0
## Minimum interval in seconds between survival rifle shot audio triggers.
const RIFLE_GAP_S := 0.05
## Maximum number of recent playback entries retained in `heard` for inspection and testing.
const HEARD_MAX := 64

## Default playback levels in dB for one-shot sounds that do not derive loudness from physics power.
const LEVEL := {"wall": -12.0, "manual": -16.0, "steel_on": -10.0, "concrete_on": -10.0, "beep": -8.0,
		"go": -6.0, "gate": -24.0, "gate_miss": -14.0, "checkpoint": -14.0, "finish": -6.0, "best": -4.0,
		"door": -8.0, "shot": -12.0, "target": -14.0, "rifle": -16.0, "groan": 0.0}
## Target loudness in dB for the bus diesel idle loop while a map is loading.
const ENGINE_DB := -8.0
## Continuous loop names mapped to their AudioServer bus names.
const LOOPS := {"hiss": EFFECTS, "scrape": EFFECTS, "rush": EFFECTS, "steel": EFFECTS, "concrete": EFFECTS,
		"engine": EFFECTS, "wind": WIND}
## Baseline dictionary setting every rider-driven loop to SILENT_DB.
const QUIET := {"hiss": SILENT_DB, "scrape": SILENT_DB, "rush": SILENT_DB, "steel": SILENT_DB,
		"concrete": SILENT_DB, "wind": SILENT_DB}

## Ring buffer of recently played one-shots: `{name, db, frame, pos}` (`pos` is Vector3 or null).
var heard: Array = []
## Map from loop name (keys of LOOPS) to its Loop controller.
var loops := {}
## Positional Loop controllers for up to OTHER_VOICES rival riders.
var others: Array = []
## Positional AudioStreamPlayer3D pool for survival zombie groans.
var groans: Array = []

var _bank := {}
var _voices: Array = []     # non-positional AudioStreamPlayer pool for rider one-shots
var _voices_3d: Array = []  # positional AudioStreamPlayer3D pool for rival impacts
var _rng := RandomNumberGenerator.new()  # private RNG so global randomness stays untouched
var _maps: Node
var _on_bus := false
var _preview_wind_s := 0.0
var _ride: Node
var _rider: Node
var _state := -1
var _count_shown := -1
var _gate := 0
var _missed := 0
var _checkpoint := 0.0
var _was_grinding := false
var _grind_rail := false    # remembers rail vs ledge until the grind-end signal arrives
var _race_shots := 0
var _race_standing := -1
var _zombie_shots := 0
var _zombie_checks := 0
var _rifle_wait := 0.0
var _groan_wait := 0.0
var _groan_next := 0
var _other_seen := {}


## Smoothly slews an AudioStreamPlayer or AudioStreamPlayer3D toward target dB and pitch, starting
## and stopping playback automatically around SILENT_DB.
class Loop:
	## Underlying AudioStreamPlayer or AudioStreamPlayer3D node.
	var player: Node
	## Current smoothed volume level in dB.
	var db := SILENT_DB

	func _init(p: Node) -> void:
		player = p
		player.volume_db = db

	## Moves the loop level toward `target` dB over `delta` seconds and sets `pitch_scale`.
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
	process_physics_priority = 1000  # run after the rider and ride manager each physics tick
	_rng.seed = 0x51
	_maps = get_node_or_null("/root/Maps")


## Converts dissipated mechanical power in watts to a playback level clamped to `[SILENT_DB, 0.0]`.
static func power_db(watts: float) -> float:
	if watts <= 0.0:
		return SILENT_DB
	return clampf(10.0 * log(watts / P_FULL_W) / log(10.0), SILENT_DB, 0.0)


## Computes aerodynamic drag power `0.5 * rho * C_dA * v^3` in watts.
static func wind_watts(v: float, cda: float) -> float:
	return 0.5 * Rider.RHO * cda * v * v * v


## Computes sliding friction power `mu * m * g * n_y * v` in watts.
static func friction_watts(mu: float, v: float, ny := 1.0) -> float:
	return mu * Rider.MASS * Rider.G * maxf(ny, 0.0) * v


## Converts landing equivalent fall height `efh` (metres) to impact thump loudness in dB.
static func thump_db(efh: float) -> float:
	return clampf(10.0 * log(maxf(efh, 1e-6) / EFH_FULL_M) / log(10.0), SILENT_DB, 0.0)


## Converts crash equivalent fall height `efh` (metres) to crash loudness in dB, floored at CRASH_MIN_DB.
static func crash_db(efh: float) -> float:
	return maxf(thump_db(efh), CRASH_MIN_DB)


## Computes the lateral skid fraction `[0.0, 1.0]` of rider `r`'s velocity relative to its heading
## projected onto the snow plane (0.0 for a clean carve).
static func skid_of(r: Node) -> float:
	var spd: float = r.velocity.length()
	if spd < 0.05:
		return 0.0
	var n: Vector3 = r.ground_normal
	var fwd: Vector3 = (r.heading - n * r.heading.dot(n)).normalized()
	return absf(r.velocity.dot(fwd.cross(n))) / spd


## Computes the target dB level for every rider-driven loop (keys of QUIET) from rider `r`'s state.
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


## Plays one-shot sound `what` from the synthesized bank.
## Plays non-positionally when `at` is null, or in 3D space at `at` when given a Vector3. Uses the
## default dB from LEVEL unless `db` is explicitly supplied.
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


## Plays a brief audio sample when a volume setting is adjusted in the settings screen.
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


# Returns an idle player from `pool`, or steals the voice that has been playing longest.
func _free_voice(pool: Array) -> Node:
	for v in pool:
		if not v.playing:
			return v
	var longest: Node = pool[0]
	for v in pool:
		if v.get_playback_position() > longest.get_playback_position():
			longest = v
	return longest


# Synthesizes the sound bank and allocates all audio player pools lazily on first use.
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
	p.unit_size = 8.0       # full level within 8 m, then -6 dB per distance doubling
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


# Locates the active scene's Ride node once its rider exists and connects read-only signal listeners.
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


# Triggers countdown beeps, start go tone, gate ticks/misses, checkpoints, and finish fanfares.
# Preserves `_count_shown` across free-camera toggles so returning to the same number does not re-beep.
func _read_ride(st: int) -> void:
	var states: Dictionary = _ride.State
	if st == states.COUNT:
		var shown := ceili(_ride.count)
		if shown != _count_shown and shown > 0:
			play("beep")
		_count_shown = shown
	elif st != states.FREE:
		_count_shown = -1
		if st == states.RIDE and _state == states.COUNT:
			play("go")
	if st == states.DONE and _state == states.RIDE:
		play("best" if _ride.new_best else "finish")
	if _ride.course == null:
		return
	# Slalom runs track explicit gate indices, while standard runs place poles every GATE_M metres.
	var gate: int = _ride.next_gate if not _ride.course.gates.is_empty() else floori(_ride.s / GATE_M + 0.5)
	if st == states.RIDE and _ride.survival == null and _ride.active_event.get("format", "") != "freeride":
		if _ride.missed > _missed:
			play("gate_miss")
		elif gate > _gate:
			play("gate")
		if _ride.checkpoint > _checkpoint:
			play("checkpoint")
	# Small backward skids do not re-arm the gate tick, while respawns move further back and reset it.
	if gate > _gate or gate < _gate - 1:
		_gate = gate
	_missed = _ride.missed
	_checkpoint = _ride.checkpoint


# Plays the initial rail clank or ledge knock when locking onto a grind.
func _read_grind() -> void:
	if _rider.grinding and not _was_grinding:
		_grind_rail = _rider._grind_body is Node and _rider._grind_body.is_in_group("rail")
		play("steel_on" if _grind_rail else "concrete_on")
	_was_grinding = _rider.grinding


func _read_biathlon() -> void:
	var biathlon: Variant = _ride.biathlon
	if biathlon == null:
		_race_shots = 0
		_race_standing = -1
		return
	if biathlon.shots > _race_shots:
		play("shot")
	_race_shots = biathlon.shots
	var standing: int = biathlon.bank.standing()
	if _race_standing >= 0 and standing < _race_standing:
		play("target")
	_race_standing = standing


# Triggers rate-limited rifle fire, checkpoint chimes, and periodic 3D groans from nearby zombies.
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


# Returns positions of up to GROAN_VOICES zombies within GROAN_M metres of the rider, nearest first.
func _nearest_zombies(run: Variant) -> Array:
	var from: Vector3 = _rider.global_position
	var near: Array = []  # [dist_squared, Vector3]
	for i in run.n:
		var pos := Vector3(run.x[i], run.y[i], run.z[i])
		var d2 := pos.distance_squared_to(from)
		if d2 < GROAN_M * GROAN_M and (near.size() < GROAN_VOICES or d2 < near[-1][0]):
			near.append([d2, pos])
			near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			if near.size() > GROAN_VOICES:
				near.pop_back()
	return near.map(func(e: Array) -> Vector3: return e[1])


# Drives positional snow loops and impact signals for visible rival riders (hidden rivals stay silent).
func _read_others(delta: float) -> void:
	var list: Array = _ride.others
	for i in others.size():
		var loop: Loop = others[i]
		if i >= list.size() or not is_instance_valid(list[i].rider) or not list[i].rider.visible:
			loop.level(SILENT_DB, delta)
			continue
		var r: Node = list[i].rider
		var id := r.get_instance_id()
		if not _other_seen.has(id):
			_other_seen[id] = true
			r.landed.connect(_on_landed.bind(true))
			r.crashed.connect(_on_crashed.bind(true))
		var lv := levels(r)
		loop.player.global_position = r.global_position
		loop.level(maxf(lv.hiss, lv.scrape), delta)


# Plays the bus door sound on boarding/arrival and sustains the idle diesel loop while loading.
func _read_bus(delta: float) -> void:
	var on: bool = _maps != null and _maps._loading != ""
	if on != _on_bus:
		_on_bus = on
		play("door")
	loops.engine.level(ENGINE_DB if on else SILENT_DB, delta)


func _on_landed(l: Dictionary, positional := false) -> void:
	var at: Variant = l.pos if positional else null
	if l.result == "crash":
		play("crash", crash_db(l.efh), at)
	else:
		play("thump", thump_db(l.efh), at)


# Handles wall impacts only, since landing crashes already play through `landed`.
# Converts wall impact speed into equivalent fall height via `v^2 / (2g)`.
func _on_crashed(c: Dictionary, positional := false) -> void:
	if c.why == "wall":
		play("wall_crash", crash_db(c.into * c.into / (2.0 * Rider.G)), c.pos if positional else null)


func _on_wall_rode(_w: Dictionary) -> void:
	play("wall")


func _on_grinded(_g: Dictionary) -> void:
	play("steel_on" if _grind_rail else "concrete_on", LEVEL.steel_on - 6.0)


func _on_manualled(_m: Dictionary) -> void:
	play("manual")
