# Headless check of multiplayer (task M1: scripts/net.gd, scripts/net_ride.gd, scripts/lobby.gd): a host and two clients
# race the Admiral Way cross under the autopilot as three Godot processes on 127.0.0.1, each with Seattle loaded.
#   1. The lobby on each, pressed as a player would: Ana hosts on skis, Ben (on the snowboard) and Cy (on skis) join by
#      address; the roster reads all three on their profiles and only the host can start.
#   2. Heat 1, all three to the line, each process stopped now and then as a busy machine stops one (STALLS): each draws
#      every other rider within DRAW_LIMIT_M of where that rider was 100 ms earlier, on the wall clock the three processes
#      share, each physics frame taken at its beat (_beats()); all three hold the same finish order and times to the frame,
#      and each rider's own time is the frames the host took; and the bandwidth per rider, from ENet's counts.
#   3. Heat 2, started by the host's Enter over heat 1's results: Cy quits the game QUIT_AT_S into it, and Ana and Ben ride
#      on to the line, with Cy out, and agree on the order.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_net.gd
# This process only starts the three, without --fixed-fps, so their clocks run at the wall clock's rate as players' do,
# and judges what they write. Their output comes out here, each line led by the player's name. Each saves its files in a
# scratch folder of its own (tools/scratch.gd), and gives up after LIMIT_S whatever this process does.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")
const Net = preload("res://scripts/net.gd")

const PLAYERS := [{"role": "host", "name": "Ana", "rider": "ski"}, {"role": "join", "name": "Ben", "rider": "snowboard"},
		{"role": "join", "name": "Cy", "rider": "ski", "quit": true}]
const QUIT_AT_S := 30.0      # s into heat 2 that Cy quits the game
const DRAW_LIMIT_M := 0.5    # the task's: within this of where the rider was DELAY_S earlier
const LIMIT_S := 840.0       # s each process may take, under validate.sh's 900
const AROUND_JUMP_S := 0.1   # s either side of a put-back left out of the drawing check: the jump lands between snapshots
# The stops in heat 1: who, at what race time (s), for how long (ms), each just before a state is due to be sent.
#   120 ms, about the 118 ms the gate's Ben ran late on 2026-12-21 (task G19), leaves the others 70 ms past the last state
#   they have. The riders do 14-16 m/s there on a fairly straight stretch: a figure held on that state came out 1.0 m off or
#   more, and one that rides straight on 0.12 m at most.
#   300 ms is more than the 8 frames (133 ms) Godot makes up, so Ben's race clock is behind for the rest of the heat. It
#   comes just after the GO, under 1 m/s, so that what it measures is the heat after it and not the stop.
const STALLS := [["Ben", 0.5, 300], ["Ana", 61.0, 120], ["Ben", 63.0, 120], ["Cy", 65.0, 120]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--role" in args:
		quit(await _player(_opts(args)))
	else:
		quit(_coordinate())


static func _opts(args: PackedStringArray) -> Dictionary:
	var o := {"quit": false}
	var i := 0
	while i < args.size():
		match args[i]:
			"--role", "--name", "--rider", "--out", "--after":
				o[args[i].trim_prefix("--")] = args[i + 1]
				i += 1
			"--port":
				o.port = int(args[i + 1])
				i += 1
			"--quit":
				o.quit = true
		i += 1
	return o


# --- the three players -------------------------------------------------------------------------------------------

var _t0 := 0
var _who := ""


func _say(text: String) -> void:
	print("[%s %5.1fs] %s" % [_who, (Time.get_ticks_msec() - _t0) / 1000.0, text])


func _late() -> bool:
	return Time.get_ticks_msec() - _t0 > LIMIT_S * 1000.0


func _player(o: Dictionary) -> int:
	_t0 = Time.get_ticks_msec()
	_who = o.name
	Engine.max_fps = 120             # headless runs frames as fast as it can; a player's display paces them
	Engine.physics_jitter_fix = 0.0  # each physics frame on the wall clock's beat, for the drawing check's truth
	OS.delta_smoothing = false       # the same: headless calls its vsync on, so smoothing counts a short frame as a whole one
	Scratch.saves()
	var out := {"name": o.name, "role": o.role, "heats": [], "lobby": {}, "error": ""}
	var scene: Node = load("res://seattle.tscn").instantiate()
	get_root().add_child(scene)
	for i in 5:
		await physics_frame
	var ride: Node = scene.get_node("Ride")
	var net: Node = ride.net
	_say("Seattle loaded")
	out.error = await _lobby(ride, net, o, out)
	var heat := 0
	while out.error == "" and heat < 2:
		var h := await _race(ride, net, o, heat)
		out.heats.append(h)
		out.error = h.get("error", "")
		if h.get("quit", false):
			_say("quits the game %.1f s into heat %d" % [h.quit_t, h.heat])
			_write(o.out, out)
			return 0  # the quit: Net's _exit_tree() tells the others as the tree goes
		if out.error == "" and o.role == "host":
			for i in 120:  # 2 s over the results, then Enter: the next heat, or the end
				await physics_frame
			if heat == 0:
				ride.next_run()
		heat += 1
	if out.error != "":
		_say("FAIL: %s" % out.error)
	_write(o.out, out)
	return 0 if out.error == "" else 1


static func _row_of(net: Node, id: int) -> Dictionary:
	for r in net.roster:
		if int(r.id) == id:
			return r
	return {}


func _write(path: String, out: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "", false, true))
	f.close()


## The lobby as a player works it: its button in the picker, a name, a profile, the port; Host, or Join by address until
## the host answers; then the host starts once all three are in.
func _lobby(ride: Node, net: Node, o: Dictionary, out: Dictionary) -> String:
	var lobby: Control = ride.lobby
	var b: Button = ride.picker.find_child("MultiplayerButton", true, false)
	if b == null:
		return "no Multiplayer button in the picker"
	b.pressed.emit()
	if not lobby.visible or ride.picker.visible:
		return "the lobby didn't open in the picker's place"
	lobby.name_edit.text = o.name
	lobby.name_edit.text_changed.emit(o.name)
	var k: int = lobby._kinds.find(o.rider)
	lobby.rider_pick.select(k)
	lobby.rider_pick.item_selected.emit(k)
	lobby.port_edit.text = str(o.port)
	if o.role == "host":
		lobby.host_button.pressed.emit()
		if not net.is_host():
			return "Host didn't host: %s" % net.status
		_say("hosting on port %d" % o.port)  # not net.status, which names this machine's addresses
	else:
		lobby.address_edit.text = "127.0.0.1"
		while o.has("after") and not FileAccess.file_exists(o.after):
			await physics_frame
			if _late():
				return "the one before never joined"
		while not net.in_session():
			if net.peer == null:
				lobby.join_button.pressed.emit()
			await physics_frame
			if _late():
				return "never joined: %s" % net.status
		_say("joined as %d" % net.my_id())
		while _row_of(net, net.my_id()).is_empty():  # in the host's roster: the next may join
			await physics_frame
			if _late():
				return "never in the roster"
		FileAccess.open(o.out + ".joined", FileAccess.WRITE).close()
	while net.roster.size() < PLAYERS.size():
		await physics_frame
		if _late():
			return "only %d in the roster" % net.roster.size()
	await physics_frame
	out.lobby = {"roster": net.roster.map(func(r): return "%s %s" % [r.name, r.kind]), "start_shown": lobby.start_button.visible,
			"start_enabled": not lobby.start_button.disabled, "roster_text": lobby.roster_label.text,
			"rider": ride.profile.kind}
	_say("roster: %s" % ", ".join(PackedStringArray(out.lobby.roster)))
	if o.role == "host":
		lobby.start_button.pressed.emit()
	return ""


## One heat: from its count to its results (or Cy's quit), with each physics frame's own position and the other riders'
## figures as drawn, by race time, the wall clock at each, and what _beats() needs: the process frame it ran in, the wall
## clock as that began, and Godot's physics fraction in it.
func _race(ride: Node, net: Node, o: Dictionary, k: int) -> Dictionary:
	var h := {"heat": k + 1, "own": [], "drawn": {}, "autopilot_frames": 0, "frames": 0, "frame": -1, "began": 0.0, "stops": 0}
	var stalls := STALLS.filter(func(st: Array) -> bool: return k == 0 and st[0] == o.name)
	while not (net.heat_no == k + 1 and ride.mode == ride.net_ride and ride.state == ride.State.COUNT):
		await physics_frame
		if _late():
			h.error = "heat %d never began" % (k + 1)
			return h
	h.me = net.my_id()
	h.riders = net.heat.duplicate(true)
	h.lobby_hidden = not ride.lobby.visible
	_say("heat %d: the count, in lane %.1f m" % [k + 1, net.heat.filter(func(r): return r.id == net.my_id())[0].lane])
	ride.autopilot_on = true  # the GO puts P's autopilot on (ride.gd's COUNT)
	for row in net.heat:
		if row.id != h.me:
			h.drawn[str(row.id)] = []
	h.throttle = []
	net.tick_hook = func() -> void:
		var p: Vector3 = ride.rider.global_position
		var w := Time.get_unix_time_from_system()
		h.own.append([net.race_t, w, p.x, p.y, p.z, h.frame, h.began, Engine.get_physics_interpolation_fraction()])
		for id in ride.net_ride._figures:
			var f: Node3D = ride.net_ride._figures[id]
			if f.visible:
				var q := f.global_position
				# where it was drawn, the states taken from that rider so far, and how far behind our clock it was drawn
				h.drawn[str(id)].append([net.race_t, w, q.x, q.y, q.z, net.tracks[id].size(), net.render_time(id) - net.race_t])
		if h.frames % 6 == 0 and net.peer:  # ENet's throttle on each link, of 32: under it, it drops unreliable packets
			var row := [net.race_t]
			for id in ([1] if not net.is_host() else net.api.get_peers()):
				var pp: ENetPacketPeer = net.peer.get_peer(id)
				row.append(pp.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE) if pp else -1)
			h.throttle.append(row)
		h.frames += 1
		if ride.autopilot != null or ride.state == ride.State.DONE:
			h.autopilot_frames += 1
		if ride.player_finish < INF:
			h.finish_frames = roundi(ride.player_finish * Engine.physics_ticks_per_second)
	var t_go := Time.get_ticks_msec()
	while ride.result_state != ride.Result.OVER and net.heat_no == k + 1:
		await physics_frame
		if h.frame != Engine.get_process_frames():
			h.frame = Engine.get_process_frames()
			h.began = Time.get_unix_time_from_system()
		if h.stops < stalls.size() and net.race_t >= stalls[h.stops][1] and h.frames % Net.send_every() == 0:
			OS.delay_msec(stalls[h.stops][2])
			h.stops += 1
		if o.quit and k == 1 and net.race_t >= QUIT_AT_S:
			h.quit = true
			h.quit_t = net.race_t
			h.quit_wall = Time.get_unix_time_from_system()
			net.tick_hook = Callable()
			return h
		if _late():
			h.error = "heat %d never ended (%s)" % [k + 1, ride.hud.middle.text.replace("\n", " | ")]
			net.tick_hook = Callable()
			return h
	net.tick_hook = Callable()
	h.results = net.results.duplicate(true)
	h.traffic = net.traffic.duplicate()
	h.middle = ride.hud.middle.text
	h.ridden_s = (Time.get_ticks_msec() - t_go) / 1000.0
	_say("heat %d over in %.1f s: %s" % [k + 1, h.ridden_s, h.middle.replace("\n", " | ")])
	return h


# --- the judge ---------------------------------------------------------------------------------------------------

func _coordinate() -> int:
	var t0 := Time.get_ticks_msec()
	var tmp := OS.get_environment("TMPDIR")
	var dir := (tmp if tmp != "" else OS.get_temp_dir()).path_join("skiattle_net_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	var port := 27000 + OS.get_process_id() % 2000  # two gates at once don't share one
	var pids := []
	for p in PLAYERS:
		var a := ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"),
				"--script", "res://tools/test_net.gd", "--", "--role", p.role, "--name", p.name, "--rider", p.rider,
				"--port", str(port), "--out", dir.path_join(p.name + ".json")]
		if p.get("quit", false):
			a.append("--quit")
		var i := PLAYERS.find(p)
		if i > 1:  # joins once the one before it is in, so the roster, and with it the lanes, come in PLAYERS' order
			a.append_array(["--after", dir.path_join(PLAYERS[i - 1].name + ".json.joined")])
		pids.append(OS.create_process(OS.get_executable_path(), a))
	print("multiplayer: %s as processes %s on 127.0.0.1:%d" % [", ".join(PackedStringArray(PLAYERS.map(func(p): return p.name))), pids, port])
	while pids.any(func(pid: int) -> bool: return OS.is_process_running(pid)) and Time.get_ticks_msec() - t0 < (LIMIT_S + 30.0) * 1000.0:
		OS.delay_msec(250)
	for pid in pids:
		if OS.is_process_running(pid):
			OS.kill(pid)
			print("FAIL: process %d still running after %.0f s" % [pid, LIMIT_S + 30.0])
	print("  the three ran %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var players := []
	for p in PLAYERS:
		var d = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(p.name + ".json")))
		players.append(d if d is Dictionary else {"name": p.name, "error": "wrote nothing", "heats": []})
	var ok := _judge(players)
	print("net: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	return 0 if ok else 1


func _check(what: String, ok: bool) -> bool:
	print("  %s %s" % ["PASS" if ok else "FAIL", what])
	return ok


func _judge(players: Array) -> bool:
	var ok := true
	for p in players:
		ok = _check("%s: no error (%s)" % [p.name, p.error], p.error == "") and ok
	if not ok:
		return false
	var host: Dictionary = players[0]
	var want := PLAYERS.map(func(p): return "%s %s" % [p.name, p.rider])
	# The host first, then the others in the order they joined: Cy waits for Ben (--after), so the lanes are the same each run.
	ok = _check("the lobby: the host's roster reads %s, the same on all three, and Start the heat is the host's alone" % [host.lobby.roster],
			host.lobby.roster == want and host.lobby.start_shown and host.lobby.start_enabled
			and players.slice(1).all(func(p): return p.lobby.roster == want and not p.lobby.start_shown)) and ok
	ok = _check("each rides the profile it picked in the lobby: %s" % [players.map(func(p): return p.lobby.rider)],
			range(players.size()).all(func(i): return players[i].lobby.rider == PLAYERS[i].rider)) and ok
	print("heat 1: all three to the line")
	var one: Array = players.map(func(p): return p.heats[0])
	ok = _check("all three rode it under the autopilot from the GO to the line, the lobby hidden: %s" % [one.map(func(h): return "%d of %d frames" % [h.autopilot_frames, h.frames])],
			one.all(func(h): return h.lobby_hidden and h.frames > 0 and h.autopilot_frames == h.frames and h.get("finish_frames", -1) > 0)) and ok
	ok = _check("each was stopped as a busy machine stops one: %s" % ", ".join(PackedStringArray(STALLS.map(func(st): return "%s for %d ms at %.1f s" % [st[0], st[2], st[1]]))),
			one.reduce(func(n, h): return n + int(h.stops), 0) == STALLS.size()) and ok
	ok = _drawing(players, 0) and ok
	ok = _agree(players, one, [0, 1, 2]) and ok
	_bandwidth(players, one)
	print("heat 2: Cy quits %.0f s in" % QUIT_AT_S)
	var two: Array = players.map(func(p): return p.heats[1] if p.heats.size() > 1 else {})
	var cy: Dictionary = two[2]
	if not _check("Cy quit the game %.1f s into heat 2" % cy.get("quit_t", -1.0), cy.get("quit", false)):
		return false
	for i in 2:
		var h: Dictionary = two[i]
		var seen: Array = h.drawn.get(str(int(cy.me)), [])
		var after: float = seen[-1][1] - cy.quit_wall if not seen.is_empty() else INF
		ok = _check("%s rode on to the line after Cy left (%d frames, in at %s) and stopped drawing Cy %.2f s after it quit"
				% [players[i].name, h.frames, _time(h.get("finish_frames", -1)), after],
				h.get("finish_frames", -1) > 0 and after < 2.0) and ok
	ok = _agree(players, two, [0, 1], int(cy.me)) and ok
	ok = _drawing(players, 1) and ok
	return ok


## A rider's position at x along keys (each physics frame's), straight between the frames either side.
static func _at(own: Array, keys: PackedFloat64Array, x: float) -> Vector3:
	var i := clampi(keys.bsearch(x, true) - 1, 0, own.size() - 2)
	var a: Array = own[i]
	var b: Array = own[i + 1]
	var f := clampf((x - keys[i]) / maxf(keys[i + 1] - keys[i], 1e-9), 0.0, 1.0)
	return Vector3(a[2], a[3], a[4]).lerp(Vector3(b[2], b[3], b[4]), f)


## Each physics frame's beat: the wall time it was due at, which it runs at or after. By Godot's own count the last one of a
## process frame was due the physics fraction of a step before the process frame began. That stays a fixed time ahead of the
## race clock until Godot drops frames, which it does only in a process frame that ran max_physics_steps_per_frame of them;
## from the last of those it is further ahead for good. So the least read between two such process frames is the beat of all
## between them: the system can stop a process between Godot's reading of the clock and ours, which reads late and never
## early. A frame run late (another process on the machine, a slow frame) is judged at its beat: the rider and the figures it
## draws then stand for that moment alike, and the wall time it ran at would count its own lateness as an error of the
## drawing.
static func _beats(own: Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var ahead := INF  # of the race clock, s
	var i := 0
	while i < own.size():
		var n := 1  # the physics frames of this process frame
		while i + n < own.size() and own[i + n][5] == own[i][5]:
			n += 1
		i += n
		var last: Array = own[i - 1]
		if n == Engine.max_physics_steps_per_frame and i > n:
			while out.size() < i - 1:
				out.append(own[out.size()][0] + ahead)
			ahead = INF
		ahead = minf(ahead, last[6] - last[7] / Engine.physics_ticks_per_second - last[0])
	while out.size() < own.size():
		out.append(own[out.size()][0] + ahead)
	return out


## How far behind its beat a process ran a frame at worst, s.
static func _lag(own: Array, beats: PackedFloat64Array) -> float:
	var worst := 0.0
	for i in own.size():
		worst = maxf(worst, own[i][1] - beats[i])
	return worst


## How much time Godot dropped in a process over the heat, s: how far its beat moved on.
static func _dropped(own: Array, beats: PackedFloat64Array) -> float:
	return (beats[-1] - own[-1][0]) - (beats[0] - own[0][0])


## How many of a rider's states never reached the drawer: those sent by the wall time of a drawn frame less those taken by
## then, at the least over the drawer's last second, so that one still on its way doesn't count.
static func _lost(rows: Array, own: Array) -> int:
	var sent := PackedFloat64Array()
	for i in range(0, own.size(), Net.send_every()):
		sent.append(own[i][1])
	var least: int = rows.slice(-60).reduce(func(m: int, r: Array) -> int: return mini(m, sent.bsearch(r[1], false) - int(r[5])), sent.size())
	return maxi(least, 0)


## Each drawer's figures of each other rider against where that rider was DELAY_S before, on the wall clock the processes
## share: each drawn frame at its beat b, against the rider at the moment its own frames' beats put at b - DELAY_S.
## Time that Godot drops in the rider's process can't be known to the drawer until the next state comes. Past the newest
## state it had, a figure is right anywhere from where the rider was to where it would have been had no time been dropped
## since that state; the last line counts the frames where the two differ, and says how far those were from where it was.
func _drawing(players: Array, k: int) -> bool:
	var ok := true
	var all_errs := PackedFloat32Array()
	var unknown := PackedFloat32Array()
	var beats := {}
	var times := {}
	for p in players:
		if p.heats.size() > k:
			beats[p.name] = _beats(p.heats[k].own)
			times[p.name] = PackedFloat64Array(p.heats[k].own.map(func(r: Array) -> float: return r[0]))
	for r in players:
		var rh: Dictionary = r.heats[k]
		for s in players:
			if s == r or s.heats.size() <= k:
				continue
			var sh: Dictionary = s.heats[k]
			var sb: PackedFloat64Array = beats[s.name]
			var jumps := []
			for i in range(1, sh.own.size()):
				var a: Array = sh.own[i - 1]
				var b: Array = sh.own[i]
				if Vector3(a[2], a[3], a[4]).distance_to(Vector3(b[2], b[3], b[4])) >= Net.TELEPORT_M:
					jumps.append(sb[i])
			var errs := PackedFloat32Array()
			var skipped := 0
			for d in rh.drawn.get(str(int(sh.me)), []):
				var i: int = times[r.name].bsearch(d[0])  # the drawer's own frame: the same race time, written in the same tick
				var then: float = beats[r.name][i] - Net.DELAY_S
				if then < sb[0] or then > sb[-1]:
					continue
				if jumps.any(func(j: float) -> bool: return absf(j - then) < AROUND_JUMP_S):
					skipped += 1
					continue
				var drawn := Vector3(d[2], d[3], d[4])
				var was := _at(sh.own, sb, then)
				var would := was
				var newest := clampi((int(d[5]) - 1) * Net.send_every(), 0, sb.size() - 1)  # the frame that state was made in
				if then > sb[newest]:
					would = _at(sh.own, times[s.name], then - (sb[newest] - times[s.name][newest]))
				if was.distance_to(would) > 0.05:
					unknown.append(drawn.distance_to(was))
				errs.append(drawn.distance_to(Geometry3D.get_closest_point_to_segment(drawn, was, would)))
			errs.sort()
			all_errs.append_array(errs)
			var n := errs.size()
			ok = _check("%s draws %s within %.1f m of where it was %.0f ms before: %d frames, median %.3f m, 99th %.3f m, worst %.3f m%s"
					% [r.name, s.name, DRAW_LIMIT_M, Net.DELAY_S * 1000.0, n, errs[n / 2] if n else NAN, errs[mini(n - 1, n * 99 / 100)] if n else NAN,
					errs[-1] if n else NAN, ", %d frames by %d put-backs left out" % [skipped, jumps.size()] if skipped else ""],
					n > 100 and errs[-1] < DRAW_LIMIT_M) and ok
	all_errs.sort()
	if all_errs.is_empty():
		return _check("heat %d: some frames drawn to measure" % (k + 1), false)
	var rode := players.filter(func(p): return beats.has(p.name))
	var lags := rode.map(func(p): return "%s %.0f ms" % [p.name, _lag(p.heats[k].own, beats[p.name]) * 1000.0])
	var drops := rode.map(func(p): return "%s %.0f ms" % [p.name, _dropped(p.heats[k].own, beats[p.name]) * 1000.0])
	var got := PackedStringArray()
	for r in rode:
		for s in rode:
			var rows: Array = r.heats[k].drawn.get(str(int(s.heats[k].me)), [])
			if not rows.is_empty():
				got.append("%s %d of %s's, %d lost (at most %.0f ms without a new one)" % [r.name, int(rows[-1][5]), s.name,
						_lost(rows, s.heats[k].own), _held_ms(rows)])
	var thr := players.filter(func(p): return p.heats.size() > k and not p.heats[k].get("throttle", []).is_empty()).map(func(p):
			return "%s %d" % [p.name, p.heats[k].throttle.reduce(func(m, row): return mini(m, row.slice(1).min() if row.size() > 1 else 32), 32)])
	print("    heat %d: states taken: %s; ENet's throttle at least (of 32): %s" % [k + 1, ", ".join(got), ", ".join(PackedStringArray(thr))])
	print("    heat %d, all pairs: %d frames, median %.3f m, 99th %.3f m, worst %.3f m; a frame run behind its beat at worst: %s; time Godot dropped: %s, not known yet at %d frames, at most %.3f m from where the rider was"
			% [k + 1, all_errs.size(), all_errs[all_errs.size() / 2], all_errs[all_errs.size() * 99 / 100], all_errs[-1],
				", ".join(PackedStringArray(lags)), ", ".join(PackedStringArray(drops)), unknown.size(),
				Array(unknown).max() if unknown.size() else 0.0])
	return ok


## The longest a figure went without a new state, ms: the race time between the frames either side of a stretch with the
## same count of states taken.
static func _held_ms(rows: Array) -> float:
	var worst := 0.0
	var since: float = rows[0][0]
	for i in range(1, rows.size()):
		if rows[i][5] != rows[i - 1][5]:
			worst = maxf(worst, rows[i][0] - since)
			since = rows[i][0]
	return worst * 1000.0


## The finish order the riders in idx hold: the same ids, places, frames and outs on each, every rider's own time the frames
## the host took, and the one who quit (out_id) out and last.
func _agree(players: Array, heats: Array, idx: Array, out_id := -1) -> bool:
	var tables := idx.map(func(i): return heats[i].get("results", []).map(func(r): return [int(r.id), int(r.frames), bool(r.out)]))
	var same: bool = tables.all(func(t): return t == tables[0]) and not tables[0].is_empty()
	var rows: Array = heats[idx[0]].get("results", [])
	var names := {}
	for p in players:
		for h in p.heats:
			if h.has("me"):
				names[int(h.me)] = p.name
	var shown := rows.map(func(r): return "%s %s" % [names.get(int(r.id), "?"), "out" if r.out else _time(int(r.frames))])
	var own := true
	for i in idx:
		var h: Dictionary = heats[i]
		var mine: Array = rows.filter(func(r): return int(r.id) == int(h.me))
		own = own and mine.size() == 1 and int(mine[0].frames) == int(h.get("finish_frames", -1))
	var ok := _check("all %d hold the same finish order and frames: %s" % [idx.size(), ", ".join(PackedStringArray(shown))], same)
	ok = _check("each rider's own time is the frames the host took", own) and ok
	if out_id >= 0:
		ok = _check("the one who quit is out, and last", not rows.is_empty() and int(rows[-1].id) == out_id and rows[-1].out
				and rows.slice(0, -1).all(func(r): return int(r.frames) > 0)) and ok
	return ok


static func _time(frames: int) -> String:
	return "%.3f s (%d frames)" % [frames / 60.0, frames] if frames > 0 else "-"


## Each process's bytes and packets a second each way while it rode heat 1, from ENet's counts (its headers in, UDP's and
## IP's added): a client's sent is one rider's state with the acks, its received the others'.
func _bandwidth(players: Array, heats: Array) -> void:
	for i in players.size():
		var t: Dictionary = heats[i].traffic
		var s: float = maxf(t.s, 1e-3)
		print("    bandwidth, %s (%s): sends %.0f B/s in %.1f packets/s (%.0f B/s with UDP/IP), receives %.0f B/s in %.1f packets/s (%.0f B/s with UDP/IP), over %.1f s"
				% [players[i].name, "host" if i == 0 else "client", t.sent_bytes / s, t.sent_packets / s,
				(t.sent_bytes + Net.UDP_IP_BYTES * t.sent_packets) / s, t.received_bytes / s, t.received_packets / s,
				(t.received_bytes + Net.UDP_IP_BYTES * t.received_packets) / s, s])
