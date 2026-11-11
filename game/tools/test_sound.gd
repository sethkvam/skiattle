# Headless check of the sound layer (scripts/sound.gd, the Sound autoload) under --audio-driver Dummy,
# whose mixer really runs, so the bus peaks below are what a speaker would have been sent:
#   - Seattle's first run: the count's beeps on the frames its number changes and the go, then 20 s on
#     the autopilot with the snow and wind playing, louder at speed;
#   - the rules at a held speed: a tuck under standing, a carve under a skid under the brake, silent in
#     the air, the rush on water, steel on a rail and concrete on a ledge;
#   - scripted signals: a landing at 1.0 m and a crash at 3.5 m EFH at the loudness the rule gives, a wall,
#     a wall ride, a grind's end, a manual; a gate and a checkpoint from the ride, the finish and a best;
#   - the biathlon's shot and a target down, the survival's rifle and the nearest zombies' groans where
#     they stand, another rider's snow where it is;
#   - every sound in the bank has something in it, doesn't clip, and a loop has no click at its seam;
#   - the three volumes applied, saved, read back from a scratch file and applied again, picked on the
#     settings screen, and muted giving silence on every bus.
# `-- --trace <file>` writes the ride's state every frame at full precision. With `--no-sound` it frees
# the Sound node first and stops after the ride: tools/validate.sh compares the two files, so a sound
# layer that wrote to the rider or the ride fails the gate.
#   godot --headless --audio-driver Dummy --fixed-fps 60 --path game --script res://tools/test_sound.gd
extends SceneTree

const SoundScript = preload("res://scripts/sound.gd")
const Rider = preload("res://scripts/rider.gd")
const Biathlon = preload("res://scripts/biathlon.gd")
const Survival = preload("res://scripts/survival.gd")
const Synth = preload("res://scripts/sound_synth.gd")
const Scratch = preload("res://tools/scratch.gd")

const RIDE_S := 20
const HOLD_V := 20.0        # m/s the rider is held at for the rules
const SETTLE_FRAMES := 40   # physics frames for a loop to reach its level (RISE_DB_S and FALL_DB_S)
const TOL_DB := 0.01
const MIXES := 2              # whole mixes a bus is read over, after whatever was set before (_peak)
const MIX_APART_US := 40000   # under half the 93 ms between the Dummy driver's mixes: a new one
const MIX_TIMEOUT_MS := 5000  # a mixer this late has stopped, and the reading fails

var _saves := ""  # the scratch folder

var _ok := true
var sound: Node
var ride: Node
var rider: Node


## A map for Survival.Run: it only has to stand there.
class FlatWorld:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func spot(_x: float, _h: float, _z: float) -> int:
		return 0

	func blocked(_a: Vector3, _b: Vector3) -> Variant:
		return null

	func clear(_a: Vector3, _b: Vector3) -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_saves = Scratch.saves()
	var args := Array(OS.get_cmdline_user_args())
	var at := args.find("--trace")
	var trace_path: String = args[at + 1] if at >= 0 else ""
	var no_sound := args.has("--no-sound")
	sound = get_root().get_node_or_null("Sound")
	if not _check("Sound autoload present", sound != null):
		quit(1)
		return
	if no_sound:
		sound.free()
		sound = null
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	ride = scene.get_node("Ride")
	rider = ride.rider
	ride._use_profile("ski")  # whatever rider.json says: the two traces ride the same plank
	var lines := await _ride_and_check()
	if trace_path != "":
		var f := FileAccess.open(trace_path, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		print("  trace of %d frames in %s" % [lines.size(), trace_path])
	if no_sound:
		print("sound off: %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
		quit(0)
		return
	_bank_checks()
	await _rule_checks()
	await _signal_checks()
	await _course_checks()
	await _count_after_free_cam()
	await _modes_checks()
	ride.state = ride.State.MENU  # after a held rider: nothing is riding
	await _volume_checks()
	print("sound: %s, %.1fs" % ["PASS" if _ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if _ok else 1)


## The count, then RIDE_S on the autopilot. Returns the state of every frame, for the trace.
func _ride_and_check() -> PackedStringArray:
	var lines := PackedStringArray()
	ride.start_run(ride.courses[0])
	var want_beeps := []
	var shown := -1
	while ride.state == ride.State.COUNT:
		await physics_frame
		# physics_frame comes before this frame's processing, so what it shows is last frame's.
		if ride.state == ride.State.COUNT and ceili(ride.count) != shown:
			shown = ceili(ride.count)
			want_beeps.append(Engine.get_physics_frames() - 1)
		lines.append(_trace_line())
	var go_frame := Engine.get_physics_frames() - 1
	ride.toggle_autopilot()
	var samples := []
	for i in RIDE_S * 60:
		await physics_frame
		lines.append(_trace_line())
		if sound:
			samples.append({"v": rider.velocity.length(), "snow": rider.on_snow and not rider.on_water,
					"hiss": sound.loops.hiss.player.volume_db, "wind": sound.loops.wind.player.volume_db,
					"hiss_on": sound.loops.hiss.player.playing, "wind_on": sound.loops.wind.player.playing})
	if not sound:
		return lines
	var beeps := _heard_frames("beep")
	_check("the count's beeps on its three frames: %s, wanted %s" % [beeps, want_beeps],
			want_beeps.size() == 3 and beeps == want_beeps)
	_check("the go on the frame it starts: %s, wanted %d" % [_heard_frames("go"), go_frame],
			_heard_frames("go") == [go_frame])
	var snow := samples.filter(func(s: Dictionary) -> bool: return s.snow and s.v > 1.0)
	snow.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.v < b.v)
	var third := snow.size() / 3
	var slow := snow.slice(0, third)
	var fast := snow.slice(snow.size() - third)
	var on_hiss := snow.filter(func(s: Dictionary) -> bool: return s.hiss_on).size()
	var on_wind := samples.filter(func(s: Dictionary) -> bool: return s.wind_on).size()
	_check("rode %.0f m, %d of %d frames on snow at over 1 m/s, the hiss playing on %d and the wind on %d of %d" % [
			ride.s, snow.size(), samples.size(), on_hiss, on_wind, samples.size()],
			ride.s > 100.0 and snow.size() > samples.size() / 2 and on_hiss > snow.size() * 0.98
			and on_wind > samples.size() * 0.95)
	var d_hiss := _mean(fast, "hiss") - _mean(slow, "hiss")
	var d_wind := _mean(fast, "wind") - _mean(slow, "wind")
	_check("louder at speed: %.1f to %.1f m/s, hiss %+.1f dB, wind %+.1f dB" % [_mean(slow, "v"), _mean(fast, "v"), d_hiss, d_wind],
			d_hiss > 1.0 and d_wind > 5.0)
	# The wall clock's mixer, not the physics: the frames above run as fast as the machine can.
	var fx_peak := await _peak(&"Effects")
	var wind_peak := await _peak(&"Wind")
	_check("out of the mixer: Effects peak %.1f dB, Wind peak %.1f dB" % [fx_peak, wind_peak],
			fx_peak > -60.0 and wind_peak > -60.0)
	return lines


func _trace_line() -> String:
	var p: Vector3 = rider.global_position
	var v: Vector3 = rider.velocity
	return "%.17f %.17f %.17f %.17f %.17f %.17f %.17f %.17f %d %d %d %.17f %.17f %d" % [p.x, p.y, p.z, v.x, v.y, v.z,
			rider.heading.x, rider.heading.z, int(rider.on_snow), rider.landings.size(), rider.crashes.size(),
			ride.s, ride.clock, ride.state]


func _mean(list: Array, key: String) -> float:
	var sum := 0.0
	for s in list:
		sum += s[key]
	return sum / maxf(list.size(), 1.0)


## The rider held still in the world at a set state, so each level is the rule's alone.
func _hold(fields: Dictionary) -> void:
	var base := {"velocity": Vector3(0.0, 0.0, -HOLD_V), "heading": Vector3.FORWARD, "ground_normal": Vector3.UP,
			"on_snow": true, "on_water": false, "sunk": false, "tuck": false, "brake": false, "fallen": false,
			"wall_riding": false, "grinding": false, "grind_v": 0.0}
	base.merge(fields, true)
	for key in base:
		rider.set(key, base[key])
	for i in SETTLE_FRAMES:
		await physics_frame


func _db(what: String) -> float:
	return sound.loops[what].player.volume_db


func _on(what: String) -> bool:
	return sound.loops[what].player.playing


## What the mixer can't say by being told to play it: a synth that rendered silence or clipped.
func _bank_checks() -> void:
	var t0 := Time.get_ticks_usec()
	var bank: Dictionary = Synth.make_all()
	print("  bank of %d sounds rendered in %.0f ms" % [bank.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	var bad := []
	var worst_seam := 0.0
	for what in bank:
		var wav: AudioStreamWAV = bank[what]
		var n: int = wav.data.size() / 2
		var peak := 0.0
		var power := 0.0
		var sum := 0.0
		for i in n:
			var v := wav.data.decode_s16(i * 2) / 32768.0
			peak = maxf(peak, absf(v))
			power += v * v
			sum += v
		var rms := sqrt(power / n)
		var looped := wav.loop_mode == AudioStreamWAV.LOOP_FORWARD
		if looped:
			var seam := absf(wav.data.decode_s16(0) - wav.data.decode_s16((n - 1) * 2)) / 32768.0
			worst_seam = maxf(worst_seam, seam)
		# Peak where the synth means it (nothing clipped), loud enough to hear, and centred: a DC offset
		# thumps on every start.
		if peak >= Synth.HIT_PEAK + 0.01 or rms < 0.01 or absf(sum / n) > 0.05:
			bad.append("%s peak %.2f rms %.3f dc %.3f" % [what, peak, rms, sum / n])
	_check("every sound has something in it, doesn't clip and is centred %s" % str(bad), bad.is_empty())
	_check("the loops' seams jump at most %.2f of full scale, within their noise" % worst_seam, worst_seam < 0.5)
	for what in SoundScript.LEVEL:
		if not bank.has(what):
			bad.append(what)
	for what in SoundScript.LOOPS:
		if not bank.has(what):
			bad.append(what)
	_check("everything the layer plays is in the bank %s" % str(bad), bad.is_empty())


func _rule_checks() -> void:
	ride.state = ride.State.RIDE
	rider.set_physics_process(false)
	rider.driver = null
	var p: Resource = rider.profile
	await _hold({})
	var up := _db("wind")
	var carve := _db("hiss")
	_check("wind at %.0f m/s standing: %.2f dB, the rule's %.2f (½ ρ C_dA v³)" % [HOLD_V, up, SoundScript.power_db(0.5 * Rider.RHO * p.cda_up * pow(HOLD_V, 3.0))],
			_near(up, SoundScript.power_db(0.5 * Rider.RHO * p.cda_up * pow(HOLD_V, 3.0))))
	_check("hiss at %.0f m/s: %.2f dB, the rule's %.2f (μ m g v)" % [HOLD_V, carve, SoundScript.power_db(p.mu_glide * Rider.MASS * Rider.G * HOLD_V)],
			_near(carve, SoundScript.power_db(p.mu_glide * Rider.MASS * Rider.G * HOLD_V)))
	var scrape_carve := _db("scrape")
	await _hold({"tuck": true})
	var tucked := _db("wind")
	_check("a tuck at the same speed is quieter: %.2f dB under standing, 10 log10(%.2f/%.2f) = %.2f" % [up - tucked, p.cda_tuck, p.cda_up,
			10.0 * log(p.cda_tuck / p.cda_up) / log(10.0)],
			tucked < up and _near(tucked - up, 10.0 * log(p.cda_tuck / p.cda_up) / log(10.0)))
	await _hold({"velocity": Vector3(0.0, 0.0, -HOLD_V / 2.0)})
	_check("half the speed: wind %+.2f dB (v³), hiss %+.2f dB (v)" % [_db("wind") - up, _db("hiss") - carve],
			_near(_db("wind") - up, -9.03, 0.02) and _near(_db("hiss") - carve, -3.01, 0.02))
	await _hold({"velocity": Vector3(HOLD_V, 0.0, 0.0)})  # all of it across the plank
	var skid := _db("scrape")
	await _hold({"brake": true})
	var brake := _db("scrape")
	_check("the scrape: carve %.1f dB < skid %.1f dB < brake %.1f dB" % [scrape_carve, skid, brake], scrape_carve < skid and skid < brake)
	_check("the brake scrapes louder than the hiss by %.1f dB, at μ %.2f to its %.3f" % [brake - carve, p.mu_brake, p.mu_glide], brake > carve + 6.0)
	await _hold({"on_snow": false})
	_check("in the air: no hiss or scrape (%s, %s), the wind still (%.1f dB)" % [_on("hiss"), _on("scrape"), _db("wind")],
			not _on("hiss") and not _on("scrape") and _on("wind"))
	await _hold({"on_water": true})
	_check("on water: the rush at %.1f dB, no hiss or scrape (planing drag's power %.1f dB)" % [_db("rush"),
			SoundScript.power_db(Rider.MASS * rider.planing_drag(HOLD_V) * HOLD_V)],
			_on("rush") and not _on("hiss") and not _on("scrape")
			and _near(_db("rush"), SoundScript.power_db(Rider.MASS * rider.planing_drag(HOLD_V) * HOLD_V)))
	await _hold({"sunk": true, "on_snow": false})
	_check("sunk: nothing playing", not (_on("hiss") or _on("scrape") or _on("rush") or _on("wind")))
	# The running sound on each kind of spot, and that it stops with the grind.
	for what in [["rail", "steel", "concrete", p.mu_steel, "steel_on"], ["ledge", "concrete", "steel", p.mu_concrete, "concrete_on"]]:
		var body := StaticBody3D.new()
		body.add_to_group(what[0])
		rider._grind_body = body
		await _hold({"on_snow": false, "grinding": true, "grind_v": HOLD_V})
		var want := SoundScript.power_db(what[3] * Rider.MASS * Rider.G * HOLD_V)
		var clanks: Array = _heard_frames(what[4])
		_check("on a %s: %s at %.2f dB, the rule's %.2f, not %s, with a clank going on" % [what[0], what[1], _db(what[1]), want, what[2]],
				_on(what[1]) and not _on(what[2]) and _near(_db(what[1]), want) and not clanks.is_empty())
		await _hold({"on_snow": false, "grinding": false})
		_check("off it: no %s" % what[1], not _on(what[1]))
		rider._grind_body = null
		body.free()


func _near(a: float, b: float, tol := TOL_DB) -> bool:
	return absf(a - b) <= tol


## A signal's dictionary as the rider gives it, for ride.gd's own handlers to read too.
func _landing(efh: float, result: String) -> Dictionary:
	return {"t": 0.0, "pos": rider.global_position, "air_s": 1.0, "efh": efh, "v_perp": 0.0, "speed": 10.0, "result": result,
			"why": "efh" if result == "crash" else "", "tilt_deg": 0.0, "yaw_deg": 0.0, "switch": false, "riding_switch": false,
			"spin_deg": 0.0, "flip_deg": 0.0, "deck_roll_deg": 0.0, "deck_yaw_deg": 0.0, "deck_off_deg": 0.0, "grabs": [], "tricks": []}


func _signal_checks() -> void:
	sound.heard.clear()
	rider.landed.emit(_landing(1.0, "clean"))
	var l: Dictionary = sound.heard[-1]
	_check("a landing at 1.0 m EFH: %s at %.2f dB, the rule's %.2f (10 log10(1/%.0f))" % [l.name, l.db, SoundScript.thump_db(1.0), SoundScript.EFH_FULL_M],
			l.name == "thump" and _near(l.db, 10.0 * log(1.0 / SoundScript.EFH_FULL_M) / log(10.0)))
	rider.landed.emit(_landing(3.5, "crash"))
	var c: Dictionary = sound.heard[-1]
	_check("a crash at 3.5 m EFH: %s at %.2f dB, the rule's %.2f, louder than the landing" % [c.name, c.db, SoundScript.crash_db(3.5)],
			c.name == "crash" and _near(c.db, 10.0 * log(3.5 / SoundScript.EFH_FULL_M) / log(10.0)) and c.db > l.db)
	rider.landed.emit(_landing(0.1, "crash"))
	_check("a crash from low down still reads: %.1f dB" % sound.heard[-1].db, _near(sound.heard[-1].db, SoundScript.CRASH_MIN_DB))
	var before: int = sound.heard.size()
	rider.crashed.emit({"t": 0.0, "pos": rider.global_position, "why": "efh", "efh": 3.5})
	_check("the crash after its landing has no second sound", sound.heard.size() == before)
	rider.crashed.emit({"t": 0.0, "pos": rider.global_position, "why": "wall", "into": Rider.WALL_CRASH_V, "collider": "test"})
	_check("into a wall at %.2f m/s: %s at %.2f dB, as a landing at EFH_CRASH" % [Rider.WALL_CRASH_V, sound.heard[-1].name, sound.heard[-1].db],
			sound.heard[-1].name == "wall_crash" and _near(sound.heard[-1].db, SoundScript.crash_db(Rider.EFH_CRASH), 0.02))
	rider.wall_rode.emit({"t": 0.0, "s": 1.0, "name": "Wallride", "side": 1, "speed": 10.0, "into": 2.0, "distance_m": 8.0, "height_m": 1.0, "collider": "test", "why": "floor"})
	_check("a wall ride's end: %s" % sound.heard[-1].name, sound.heard[-1].name == "wall")
	rider.grinded.emit({"t": 0.0, "pos": rider.global_position, "spot_id": 0, "kind": "ledge", "spot_name": "", "length_m": 5.0, "s": 1.0, "v_in": 8.0, "v_out": 7.0, "end": "end"})
	_check("a grind's end: %s" % sound.heard[-1].name, sound.heard[-1].name in ["steel_on", "concrete_on"])
	rider.manualled.emit({"t": 0.0, "pos": rider.global_position, "s": 1.0, "name": "Manual", "lost": false})
	_check("a manual's end: %s" % sound.heard[-1].name, sound.heard[-1].name == "manual")


## What the ride itself does, moved a step at a time: a gate, a checkpoint, a slalom's miss, the finish.
func _course_checks() -> void:
	await _hold({"velocity": Vector3.ZERO})
	sound.heard.clear()
	rider.global_position = ride.course.point_at((floorf(ride.s / 25.0) + 2.0) * 25.0)  # past the next gate's poles
	await physics_frame
	await physics_frame
	_check("past a gate's poles: %s" % str(_names()), _names().has("gate"))
	sound.heard.clear()
	var at: float = ride.s
	rider.global_position = ride.course.point_at(at - 25.0)
	await physics_frame
	await physics_frame
	rider.global_position = ride.course.point_at(at)
	await physics_frame
	await physics_frame
	_check("back over those poles and past them again: no second tick %s" % str(_names()), not _names().has("gate"))
	ride.checkpoint += 100.0  # what ride.gd does at the next hundred metres
	await physics_frame
	await physics_frame
	_check("a checkpoint: %s" % str(_names()), _names().has("checkpoint"))
	sound.heard.clear()
	ride.missed += 1
	await physics_frame
	await physics_frame
	_check("a slalom's gate missed: %s" % str(_names()), _names().has("gate_miss"))
	ride.missed -= 1
	await physics_frame
	# The finish, as _finish sets it, without its write to the player's best times.
	ride.new_best = false
	await _go_again()
	ride.state = ride.State.DONE
	await physics_frame
	await physics_frame
	_check("the finish, no best: %s" % str(_names()), _names() == ["finish"])
	await _go_again()
	ride.new_best = true
	ride.state = ride.State.DONE
	await physics_frame
	await physics_frame
	_check("a best time: %s" % str(_names()), _names() == ["best"])
	ride.new_best = false


## Tab in the count and back on the same number (task I6): the number beeps once, not again after the free camera.
func _count_after_free_cam() -> void:
	sound.heard.clear()
	ride.count = ride.COUNT_S - 0.5  # 3 on the screen, with half a second to the 2
	ride.state = ride.State.COUNT
	await physics_frame
	await physics_frame
	ride.toggle_free()
	await physics_frame
	await physics_frame
	var away: bool = ride.state == ride.State.FREE
	ride.toggle_free()
	await physics_frame
	await physics_frame
	_check("the count's 3, the free camera and back to the 3: one beep (%s)" % str(_heard_frames("beep")),
			away and ride.state == ride.State.COUNT and ceili(ride.count) == 3 and _heard_frames("beep").size() == 1)
	ride.state = ride.State.MENU


## The count and the go, as the rule for a best time reads them, without starting a run.
func _go_again() -> void:
	ride.count = ride.COUNT_S
	ride.state = ride.State.COUNT
	await physics_frame
	await physics_frame
	ride.state = ride.State.RIDE
	await physics_frame
	await physics_frame
	sound.heard.clear()


func _modes_checks() -> void:
	ride.state = ride.State.MENU
	var event: Dictionary = {}
	for e in ride.events_data.get("events", []):
		if e.get("format", "") == "biathlon":
			event = e
	sound.heard.clear()
	if _check("the events have a biathlon", not event.is_empty()):
		var race = Biathlon.Race.new(event, ride.terrain, 1)
		ride.biathlon = race
		await physics_frame
		await physics_frame
		race.start_bout()
		await physics_frame
		await physics_frame
		race.fire(race.bank.target_center(0))
		race.bank.down[1] = true
		await physics_frame
		await physics_frame
		_check("a shot and a target down: %s" % str(_names()), _names() == ["shot", "target"])
		ride.biathlon = null
		await physics_frame
	sound.heard.clear()
	var run = Survival.Run.new(FlatWorld.new(), 1)
	run.spawning = false
	var from: Vector3 = rider.global_position
	var zombies := [10.0, 20.0, 30.0, 45.0, 200.0]
	for d in zombies:
		run._add(0, from.x + d, from.y, from.z)
	ride.survival = run
	await physics_frame
	await physics_frame
	run.stats.shots += 3
	await physics_frame
	await physics_frame
	_check("the guns fired three shots in a frame: one rifle sound, %s" % str(_names().filter(func(n: String) -> bool: return n == "rifle")),
			_names().filter(func(n: String) -> bool: return n == "rifle").size() == 1)
	var groans: Array = []
	var t0 := Time.get_ticks_msec()
	while groans.size() < 6 and Time.get_ticks_msec() - t0 < 20000:
		await physics_frame
		groans = sound.heard.filter(func(h: Dictionary) -> bool: return h.name == "groan")
	var far := 0.0
	var places := {}
	for h in groans:
		far = maxf(far, (h.pos as Vector3).distance_to(from))
		places[h.pos] = true
	var players: int = sound.groans.size()
	_check("%d groans from %d of the nearest three zombies, the furthest %.0f m off, on %d positional players" % [groans.size(), places.size(), far, players],
			groans.size() >= 6 and places.size() == 3 and far <= 30.01 and players == 3)
	_check("a groan is heard at its distance: 6 dB down each time it doubles past %.0f m" % sound.groans[0].unit_size,
			sound.groans[0].attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE)
	ride.survival = null
	await physics_frame
	# Another rider's snow, where it is, and its landing there.
	var other: Node = Rider.new()
	rider.get_parent().add_child(other)
	other.global_position = from + Vector3(30.0, 0.0, 0.0)
	other.set_physics_process(false)
	other.velocity = Vector3(0.0, 0.0, -HOLD_V)
	other.on_snow = true
	ride.others.append({"id": "test", "name": "test", "rider": other})
	for i in SETTLE_FRAMES:
		await physics_frame
	var loop = sound.others[0]
	_check("another rider's snow plays at its place (%.1f dB, %.0f m off)" % [loop.db, loop.player.global_position.distance_to(from)],
			loop.player.playing and loop.player.global_position.is_equal_approx(other.global_position)
			and _near(loop.db, SoundScript.power_db(other.profile.mu_glide * Rider.MASS * Rider.G * HOLD_V)))
	sound.heard.clear()
	other.landed.emit({"pos": other.global_position, "efh": 1.0, "result": "clean"})
	_check("and its landing there", sound.heard[-1].name == "thump" and sound.heard[-1].pos == other.global_position)
	other.visible = false
	for i in SETTLE_FRAMES:
		await physics_frame
	_check("a rider the game hides is silent (a cross's qualification)", not loop.player.playing)
	ride.others.clear()
	other.queue_free()
	for i in SETTLE_FRAMES:
		await physics_frame
	_check("and it stops with the heat", not loop.player.playing)


## Each volume applied, saved, read back from a scratch file and applied again; muted, every bus silent.
func _volume_checks() -> void:
	var settings: Node = get_root().get_node("Settings")
	settings.path = _saves.path_join("settings.json")
	settings.load_file()
	settings.apply()
	_check("no file: the volumes at their defaults", settings.values.volume_master == 1.0 and settings.values.volume_effects == 1.0
			and settings.values.volume_wind == 0.8)
	var want := {"volume_master": 0.7, "volume_effects": 0.4, "volume_wind": 0.2}
	for key in want:
		settings.set_value(key, want[key])
	var saved = JSON.parse_string(FileAccess.get_file_as_string(settings.path))
	_check("the volumes applied and in the file", saved is Dictionary and saved.values.volume_wind == 0.2 and _buses_match(settings, want))
	settings.values = {}
	settings.load_file()
	settings.apply()
	_check("read back (%s) and applied again" % settings.load_status, settings.load_status == "ok" and settings.values.volume_master == 0.7
			and settings.values.volume_effects == 0.4 and settings.values.volume_wind == 0.2 and _buses_match(settings, want))
	settings.use_preset("low")
	_check("a preset leaves them as they are", settings.values.volume_master == 0.7 and settings.values.volume_wind == 0.2 and _buses_match(settings, want))
	_check("half the slider is 12 dB down", _near(settings.volume_db(0.5), -12.04, 0.01))
	# Off the settings screen: a pick applies, saves, and gives a taste of the level.
	var screen: Control = ride.hud.find_child("SettingsScreen", true, false)
	var pick: OptionButton = screen.find_child("Pick_volume_effects", true, false)
	sound.heard.clear()
	pick.select(9)
	pick.item_selected.emit(9)
	var from_screen = JSON.parse_string(FileAccess.get_file_as_string(settings.path))
	_check("the screen's rows have all %d choices; picking 90 %% applies it, saves it and beeps" % settings.VOLUMES.size(),
			pick.item_count == settings.VOLUMES.size() and pick.get_item_text(0) == "Muted" and from_screen.values.volume_effects == 0.9
			and _near(AudioServer.get_bus_volume_db(1), settings.volume_db(0.9), 0.001) and _names() == ["beep"])
	screen.open()
	await process_frame
	await process_frame
	_check("the screen, open, fits the window: %.0f px of the 960 under its top" % screen.size.y, screen.size.y <= 960.0)
	screen.close()
	# Sound on both buses, through the mixer, then each way of muting it.
	settings.use_preset("high")
	for key in want:
		settings.set_value(key, 1.0)
	ride.state = ride.State.RIDE
	await _hold({})
	var effects_on := await _peak(&"Effects")
	var wind_on := await _peak(&"Wind")
	var master_on := await _peak(&"Master")
	_check("playing: Effects %.1f dB, Wind %.1f dB, Master %.1f dB" % [effects_on, wind_on, master_on],
			effects_on > -60.0 and wind_on > -60.0 and master_on > -60.0)
	settings.set_value("volume_wind", 0.0)
	var wind_off := await _peak(&"Wind")
	var effects_kept := await _peak(&"Effects")
	_check("wind muted: Wind %.0f dB, Effects still %.1f dB" % [wind_off, effects_kept], wind_off < -150.0 and effects_kept > -60.0)
	settings.set_value("volume_wind", 1.0)
	settings.set_value("volume_effects", 0.0)
	var fx_off := await _peak(&"Effects")
	var wind_kept := await _peak(&"Wind")
	_check("effects muted: Effects %.0f dB, Wind still %.1f dB" % [fx_off, wind_kept], fx_off < -150.0 and wind_kept > -60.0)
	settings.set_value("volume_effects", 1.0)
	settings.set_value("volume_master", 0.0)
	var peaks := {}
	for bus in [&"Master", &"Effects", &"Wind"]:
		peaks[bus] = await _peak(bus)
	_check("master muted: silence on every bus %s, each marked muted" % str(peaks), peaks.values().all(func(p: float) -> bool: return p < -150.0)
			and AudioServer.is_bus_mute(0) and AudioServer.is_bus_mute(1) and AudioServer.is_bus_mute(2))
	DirAccess.remove_absolute(settings.path)


func _buses_match(settings: Node, want: Dictionary) -> bool:
	for key in want:
		var i := AudioServer.get_bus_index(settings.VOLUME_BUS[key])
		if i < 0 or not _near(AudioServer.get_bus_volume_db(i), settings.volume_db(want[key]), 0.001):
			return false
	return true


## The frames (of the last 64 sounds) this sound played on.
func _heard_frames(what: String) -> Array:
	return sound.heard.filter(func(h: Dictionary) -> bool: return h.name == what).map(func(h: Dictionary) -> int: return h.frame)


func _names() -> Array:
	return sound.heard.map(func(h: Dictionary) -> String: return h.name)


## The highest a bus's left channel reads over MIXES whole mixes that started after this call, so no
## reading predates a change made before it. Godot 4.7's Dummy driver mixes 4096 frames and then sleeps
## 4096 / 44100 s, so a mix starts about every 98 ms (93 ms asleep, the rest oversleep and the mix): a fixed
## wait of 100 ms left 2 ms to spare, and a late mix read a muted bus at its old level (task G9). A mixer
## that hasn't run in MIX_TIMEOUT_MS fails the check: the reading is NAN, which passes no comparison.
func _peak(bus: StringName) -> float:
	var i := AudioServer.get_bus_index(bus)
	var best := -999.0
	var after := Time.get_ticks_usec()
	var t0 := Time.get_ticks_msec()
	var mixes := 0
	while mixes < MIXES:
		await process_frame
		if Time.get_ticks_msec() - t0 > MIX_TIMEOUT_MS:
			_check("%s: %d mixes within %d ms (%d came)" % [bus, MIXES, MIX_TIMEOUT_MS, mixes], false)
			return NAN
		var start := _mix_started()
		if start <= after:
			continue
		# Over 40 ms after the last mix counted: a new mix, unless this thread stalled 40 ms inside
		# _mix_started, which would only end the reading a mix early, never take a stale one.
		after = start + MIX_APART_US
		mixes += 1
		best = maxf(best, AudioServer.get_bus_peak_volume_left_db(i, 0))
	return best


## No later than the start of the last mix to finish, on Time.get_ticks_usec()'s clock. The driver
## stamps a mix's start and mixes holding its lock, and get_time_since_last_mix takes that lock, so the
## mix it times has finished. It times from a clock read after ours, so this errs early, never late.
func _mix_started() -> int:
	var now := Time.get_ticks_usec()
	return now - ceili(AudioServer.get_time_since_last_mix() * 1e6) - 1


func _check(what: String, cond: bool) -> bool:
	print("  %s: %s" % [what, "ok" if cond else "FAIL"])
	_ok = _ok and cond
	return cond
