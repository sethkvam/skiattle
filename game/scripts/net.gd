extends Node
## Multiplayer (task M1): a heat of MIN_RIDERS to MAX_RIDERS riders on the Admiral Way cross, on a LAN or by IP address, with
## Godot's high-level multiplayer over ENet. The session is an ENetMultiplayerPeer under a SceneMultiplayer of this node's
## own (SceneTree.set_multiplayer()), so the RPCs' paths start here, whatever the map's scene is called. The lobby
## (scripts/lobby.gd) hosts or joins one; a heat is ridden as the format "net" (scripts/net_ride.gd).
##
## The host owns the heat: who rides it and in which lane, the count, the checkpoints and the finish order.
##   _hello (to the host): a player's name and rider profile (D1), each time it joins or changes them. The host keeps the
##     roster in the order they joined, itself first, and sends it to all (_roster).
##   _begin (from the host, to all): the heat's riders and lanes. Each starts the count (ride.gd's start_event()) as it
##     comes in, so each rider's clock starts at its own GO, the network's delay apart.
##   _state (a client to the host) and _track (the host to each client): the rider's state at its race time, X1's snapshot
##     (ghost.gd's 11 floats), SEND_HZ times a second, unreliable and in order, and a 12th float, how long after its frame's
##     time it left by the sender's clock (clock()); the host sends its own and passes each client's on to the others at once. Each player simulates its own rider and only draws the others. Godot's own relay
##     (SceneMultiplayer.server_relay) is off: through it a client sent each state once to the host and once more for each
##     other client, so its upload grew with the heat (README, Multiplayer).
##   _finished (to the host): a rider's finish time in physics frames from its own GO, and how far past the line it was.
##   _out (to the host): a rider left the heat (Esc), as a lost connection does.
##   _standings (from the host, 4 a second): each rider's arc length, finish and whether it is out, for the places.
##   _results (from the host, to all): the finish order once everyone is in or out: the same rows on every peer.
##
## The host reads each rider's arc length off its snapshots (its own off its rider), counts the checkpoints it passes, and
## takes a finish only once it has seen the rider pass the last checkpoint before the line, at a time before the finish it
## claims. A rider is out when it leaves the heat (Esc, the lobby's Leave, quitting, or a connection ENet gives up on after
## TIMEOUT_MAX_MS), stands still OUT_S, is still riding CLOSE_S after the first rider is in, or rides past the course's
## time limit (Course.time_limit()). The order: in at the line by frames, a tie by how far past the line each was at its
## finishing frame, then the rest by how far they got.
##
## Each player draws every other rider DELAY_S behind, straight between the snapshots either side, as a ghost is drawn
## (Ghost.Track.at()), at its own race clock plus the other's clock's offset from it (render_time()). The offset is read off
## the states as they come: each gives the other's clock as it left less ours as it is read, which is the offset less the
## time on the way, so the largest is the nearest (_take_state()). Both clocks are read off the OS clock against each one's
## beat (clock()), not off the physics frame's race time, which stands for the frame's beat however late the frame ran:
## that way a state's wait for the rest of its frame, and its frame's lateness, aren't taken for an offset. ENet sends each
## state as it is made (ENetConnection.flush()), not at the next frame's poll. What is left is the wait between a state's
## arrival and the frame that reads it (README, Multiplayer). Riders pass through each other, as ghosts do.
##
## Known limits: no internet play through NAT (a relay, or Steam's), no rider collisions, the Admiral Way cross only, and the
## host's machine must stay in the session for the heat to finish (README, Multiplayer).

const Course = preload("res://scripts/course.gd")
const Ghost = preload("res://scripts/ghost.gd")
const RaceRide = preload("res://scripts/race_ride.gd")
const Rivals = preload("res://scripts/rivals.gd")

const PORT := 24600            # UDP; a choice, the lobby's default
const MIN_RIDERS := 2
const MAX_RIDERS := 6          # FIS snowboard cross runs heats of 4 or 6 (the task)
const SEND_HZ := 20            # the task's rate: each rider's state, a second
const DELAY_S := 0.1           # the task's: the others drawn about 100 ms behind
const TIMEOUT_MIN_MS := 2000   # ENet's peer timeouts, its defaults 5 s and 30 s: a lost rider is out within 5 s
const TIMEOUT_MAX_MS := 5000
const OFFSET_DECAY := 0.002    # s a second the offset's estimate sinks, to follow a clock that falls behind
const TELEPORT_M := 4.0        # m between two snapshots that is a put-back, drawn as a jump (34 m/s, a rival's most, is 1.7 m)
const STANDINGS_S := 0.25      # s between the host's places
const STILL_MS := 0.6          # m/s under which a rider stands still, as race_ride.gd reads the others
const CLOSE_S := 60.0          # s after the first rider is in that the heat closes: a game value
const NAME_MAX := 16
const VERSION := 1             # of the messages: a peer of another is turned away
const EVENT := "admiral_cross" # the heat's course, events.json's
const UDP_IP_BYTES := 28       # the UDP and IPv4 headers on each packet, which ENet's counts leave out

signal changed  # the roster, the status, the heat or its results: the lobby draws them again

var ride                        # scripts/ride.gd
var api := SceneMultiplayer.new()
var peer: ENetMultiplayerPeer   # null outside a session
var my_name := "Rider"
var my_kind := "ski"
var roster: Array = []          # [{id, name, kind}], the host's, in the order they joined, the host first
var status := ""                # what the lobby says under its buttons
var heat_no := 0                # the heat under way or last ridden; a message from another is dropped
var heat: Array = []            # its riders, lanes left to right: [{id, name, kind, lane}]
var racing := false             # a heat is under way: begun, and no results yet
var results: Array = []         # its finish order, from the host: [{id, name, kind, frames, over_m, out, s}]
var standings: Array = []       # the host's last places: [{id, s, frames, out}]
var gone := {}                  # id -> true: out of the heat under way
var tracks := {}                # id -> Ghost.Track: each other rider's snapshots this heat
var race_t := 0.0               # s since this rider's GO, on past its finish: net_ride.gd writes it each physics frame
var going := false              # this rider's heat is past its GO (net_ride.gd)
var tick_hook: Callable         # a test's look at each physics frame of the heat, after the others are drawn
var traffic := {}               # this heat's, from this rider's GO: {s, sent_bytes, sent_packets, received_bytes, received_packets}

var _offset := {}               # id -> s: its race clock less ours (render_time())
var _offset_at := {}            # id -> our race time at the last sample
var _beat_us := INF             # Time.get_ticks_usec() at this rider's GO, as its physics frames put it (clock())
var _course = null              # the heat's line (the host's)
var _prog := {}                 # the host's: id -> {s, checkpoint, cp_t, still, frames, over_m, claim, out}
var _heat_t := 0.0              # the host's: s since it began the heat, the count with it
var _first_in := INF            # the host's: _heat_t when the first rider was in
var _standings_left := 0.0
var _last_checkpoint := 0.0     # the last checkpoint before the line


func _ready() -> void:
	api.server_relay = false  # the host passes the states on itself (_state): a client sends each once
	get_tree().set_multiplayer(api, get_path())
	api.peer_connected.connect(_on_peer_connected)
	api.peer_disconnected.connect(_on_peer_disconnected)
	api.connected_to_server.connect(_on_connected)
	api.connection_failed.connect(_on_failed)
	api.server_disconnected.connect(_on_server_gone)


## Quitting, or the map left: the others are told now (ENet's disconnect), not after their timeout.
func _exit_tree() -> void:
	leave()
	get_tree().set_multiplayer(null, get_path())


## Hosts a session on port. Returns OK, or why not (the lobby says so).
func host(port := PORT) -> Error:
	leave()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, MAX_RIDERS - 1)
	if err != OK:
		_say("Couldn't host on port %d: %s" % [port, error_string(err)])
		return err
	peer = p
	api.multiplayer_peer = peer
	roster = [{"id": 1, "name": my_name, "kind": my_kind}]
	var where := lan_addresses()
	_say("Hosting on port %d%s" % [port, " at %s" % ", ".join(PackedStringArray(where)) if not where.is_empty() else ""])
	return OK


## Joins the session at address and port; connected_to_server or connection_failed follows.
func join(address: String, port := PORT) -> Error:
	leave()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(address, port)
	if err != OK:
		_say("Couldn't join %s:%d: %s" % [address, port, error_string(err)])
		return err
	peer = p
	api.multiplayer_peer = peer
	_say("Joining %s:%d" % [address, port])
	return OK


## Out of the session, telling the others now; a heat under way goes on without this rider.
func leave(why := "") -> void:
	if peer:
		peer.close()
		peer = null
		api.multiplayer_peer = OfflineMultiplayerPeer.new()
	roster = []
	heat = []
	racing = false
	going = false
	gone = {}
	tracks = {}
	_say(why)


## Whether this machine is in a session: hosting, or joined.
func in_session() -> bool:
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return peer != null and api.is_server()


func my_id() -> int:
	return api.get_unique_id()


## This machine's IPv4 addresses on its networks, for the others to join by.
static func lan_addresses() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String) -> bool:
		return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."))


## The name and rider profile this player rides under: told to the host now if in a session.
func set_rider(rider_name: String, kind: String) -> void:
	my_name = _clean_name(rider_name)
	my_kind = kind
	if is_host():
		var me := _row(roster, 1)
		me.name = my_name
		me.kind = my_kind
		_share_roster()
	elif in_session():
		_hello.rpc_id(1, my_name, my_kind, VERSION)


## The event a heat rides: events.json's Admiral Way cross, as the format "net".
func net_event() -> Dictionary:
	for e in ride.events_data.get("events", []):
		if e.id == EVENT:
			var out: Dictionary = e.duplicate(true)
			out.format = "net"
			return out
	return {}


## Whether a heat can start now: the host, out of a heat, with MIN_RIDERS or more and the course on this map.
func can_start() -> bool:
	return is_host() and not racing and roster.size() >= MIN_RIDERS and not net_event().is_empty() \
			and ride.course_named(net_event().course) != null


## The host starts a heat for everyone in the roster, in lanes left to right in the order they joined.
func start_heat() -> bool:
	if not can_start():
		return false
	var e := net_event()
	var line = ride.net_ride.ridden_line(e, ride.course_named(e.course))
	var lanes: Array = Rivals.Lines.new(line, ride.get_parent(), ride.rider.get_world_3d().direct_space_state).lanes(roster.size())
	var rows := []
	for i in roster.size():
		rows.append({"id": roster[i].id, "name": roster[i].name, "kind": roster[i].kind, "lane": lanes[i]})
	_begin.rpc(heat_no + 1, rows)
	return true


## Enter over a heat's results: the host starts the next. Returns whether it did.
func again() -> bool:
	return start_heat()


## This rider's state, X1's snapshot at its race time, to everyone: a client's through the host.
func send_state(snap: PackedFloat32Array) -> void:
	if not racing or not in_session():
		return
	var state := snap.duplicate()
	state.append(clock() - snap[0])  # 4 bytes, where a float of its own goes as a double with a header, 12
	if is_host():
		_pass_on(1, state)
	else:
		_state.rpc_id(1, heat_no, state)
		peer.host.flush()


## The host sends rider id's state (its snapshot and when it left) to every client in the heat but that rider, now (ENet
## would send it at the next frame's poll).
func _pass_on(id: int, state: PackedFloat32Array) -> void:
	var peers := api.get_peers()
	for r in heat:
		if r.id != 1 and r.id != id and r.id in peers:
			_track.rpc_id(r.id, heat_no, id, state)
	peer.host.flush()


## This rider is in: frames from its GO, and m past the line at that frame.
func finish(frames: int, over_m: float) -> void:
	if not racing or not in_session():
		return
	if is_host():
		_take_finish(1, frames, over_m)
	else:
		_finished.rpc_id(1, heat_no, frames, over_m)


## This rider left heat no (Esc out of it): it is out.
func leave_heat(no: int) -> void:
	going = false
	if not racing or no != heat_no or _row(heat, my_id()).is_empty() or not in_session():
		return
	if is_host():
		_put_out(1)
	else:
		_out.rpc_id(1, heat_no)


## Whether this rider is out of the heat wherever it is: the host put it out, the heat is over, or the session is gone.
func out_of_heat() -> bool:
	return not results.is_empty() or gone.has(my_id()) or not in_session()


## The race time rider id is drawn at now: ours plus its clock's offset from ours, less DELAY_S.
func render_time(id: int) -> float:
	return race_t + _offset.get(id, 0.0) - DELAY_S


## Rider id's state at its race time t, for Ghost.draw(), {} before its first snapshot. Between two snapshots TELEPORT_M or
## more apart, a put-back, it holds the first until the second's time.
func drawn_state(id: int, t: float) -> Dictionary:
	var track = tracks.get(id)
	if track == null or track.size() == 0:
		return {}
	var i: int = track.index_at(t)
	if i < track.size() - 1 and track.position_of(i).distance_to(track.position_of(i + 1)) >= TELEPORT_M:
		return track.at(track.time_of(i))
	return track.at(t)


## The physics frames a snapshot goes out on: every this many.
static func send_every() -> int:
	return maxi(roundi(float(Engine.physics_ticks_per_second) / SEND_HZ), 1)


## This physics frame's race time against the OS clock (net_ride.gd calls it as it sets race_t). A frame runs at its beat
## or after it, never before, so the least of (OS time - race time) is the beat at race time 0. It rises OFFSET_DECAY a
## second, to follow a beat Godot moves on when it drops the time past 8 frames behind.
func tick() -> void:
	var b := float(Time.get_ticks_usec()) - race_t * 1e6
	_beat_us = minf(_beat_us + OFFSET_DECAY * 1e6 / Engine.physics_ticks_per_second, b) if going else b


## This rider's race clock now, read off the OS clock: between physics frames, and in a frame run late, the time it is.
func clock() -> float:
	return (float(Time.get_ticks_usec()) - _beat_us) / 1e6


func _physics_process(delta: float) -> void:
	if not racing or peer == null:
		return
	_count_traffic(delta)
	if is_host():
		_referee(delta)


## The host's frame of the heat: each rider's arc length and checkpoints, its claim to a finish, whether it is out, the
## places 4 times a second, and the results once all are in or out.
func _referee(delta: float) -> void:
	_heat_t += delta
	var t: float = _heat_t - ride.COUNT_S  # the host's race clock, from its own GO
	for row in heat:
		var p: Dictionary = _prog[row.id]
		if p.out or p.frames >= 0:
			continue
		var at := _where(row.id)
		if not at.is_empty():
			var on: Dictionary = _course.locate(at.pos, p.s)
			p.s = on.s
			var cp: float = floorf(on.s / ride.CHECKPOINT_M) * ride.CHECKPOINT_M
			if cp > p.checkpoint:
				p.checkpoint = cp
				p.cp_t = at.t
			p.still = p.still + delta if at.speed < STILL_MS else 0.0
		if not p.claim.is_empty():
			_settle(row.id)
		if p.frames < 0 and (p.still > RaceRide.OUT_S or t > _course.time_limit() or _heat_t - _first_in > CLOSE_S):
			_put_out(row.id)
	_standings_left -= delta
	if _standings_left <= 0.0:
		_standings_left = STANDINGS_S
		_standings.rpc(heat_no, _places())
	if heat.all(func(r) -> bool: return _prog[r.id].out or _prog[r.id].frames >= 0):
		_results.rpc(heat_no, _final())


## Where rider id is, as the host knows it: {pos, speed, t (its race time)}, or {} before its first snapshot. Its own off
## its rider while it rides the heat.
func _where(id: int) -> Dictionary:
	if id == my_id():
		if ride.mode != ride.net_ride or not going:
			return {}
		return {"pos": ride.rider.global_position, "speed": ride.rider.velocity.length(), "t": race_t}
	var track = tracks.get(id)
	if track == null or track.size() == 0:
		return {}
	var n: int = track.size()
	var speed := 0.0
	if n > 1:
		speed = track.position_of(n - 1).distance_to(track.position_of(n - 2)) / maxf(track.time_of(n - 1) - track.time_of(n - 2), 1e-3)
	return {"pos": track.position_of(n - 1), "speed": speed, "t": track.time_of(n - 1)}


## Rider id claims a finish: taken once the host has seen it pass the last checkpoint before the line (_settle()).
func _take_finish(id: int, frames: int, over_m: float) -> void:
	var p: Dictionary = _prog.get(id, {})
	if p.is_empty() or p.out or p.frames >= 0 or frames <= 0:
		return
	p.claim = [frames, over_m]
	_settle(id)


## A claim stands once the last checkpoint before the line was passed, at a time before the finish it claims.
func _settle(id: int) -> void:
	var p: Dictionary = _prog[id]
	var frames: int = p.claim[0]
	if p.checkpoint < _last_checkpoint or float(frames) / Engine.physics_ticks_per_second < p.cp_t:
		return
	p.frames = frames
	p.over_m = p.claim[1]
	p.claim = []
	_first_in = minf(_first_in, _heat_t)


func _put_out(id: int) -> void:
	var p: Dictionary = _prog.get(id, {})
	if p.is_empty() or p.out or p.frames >= 0:
		return
	p.out = true
	gone[id] = true


## The places: [{id, s, frames, out}] in order.
func _places() -> Array:
	var rows := []
	for row in heat:
		var p: Dictionary = _prog[row.id]
		rows.append({"id": row.id, "s": p.s, "frames": p.frames, "over_m": p.over_m, "out": p.out})
	rows.sort_custom(_before)
	return rows.map(func(r: Dictionary) -> Dictionary: return {"id": r.id, "s": r.s, "frames": r.frames, "out": r.out})


## The finish order, each row whole.
func _final() -> Array:
	var rows := []
	for row in heat:
		var p: Dictionary = _prog[row.id]
		rows.append({"id": row.id, "name": row.name, "kind": row.kind, "frames": p.frames, "over_m": p.over_m, "out": p.out, "s": p.s})
	rows.sort_custom(_before)
	return rows


## Whether row a places before row b: in by frames, a tie by how far past the line, then the rest by how far along.
static func _before(a: Dictionary, b: Dictionary) -> bool:
	var a_in: bool = a.frames >= 0
	var b_in: bool = b.frames >= 0
	if a_in != b_in:
		return a_in
	if a_in:
		return a.frames < b.frames or a.frames == b.frames and (a.over_m > b.over_m or a.over_m == b.over_m and a.id < b.id)
	if a.out != b.out:
		return not a.out
	return a.s > b.s or a.s == b.s and a.id < b.id


## This heat's bytes and packets each way, from ENet's counts, while this rider rides it.
func _count_traffic(delta: float) -> void:
	var counts := _pop_traffic()
	if not going:
		return
	traffic.s += delta
	for k in counts:
		traffic[k] += counts[k]


func _pop_traffic() -> Dictionary:
	var h: ENetConnection = peer.host if peer else null
	if h == null:
		return {}
	return {"sent_bytes": h.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA),
			"sent_packets": h.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS),
			"received_bytes": h.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA),
			"received_packets": h.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)}


func _say(text: String) -> void:
	status = text
	changed.emit()


static func _row(rows: Array, id: int) -> Dictionary:
	for r in rows:
		if r.id == id:
			return r
	return {}


static func _clean_name(text: String) -> String:
	var s := text.strip_edges().left(NAME_MAX)
	return s if s != "" else "Rider"


## A kind the game has a profile for, else the first's.
func _clean_kind(kind: String) -> String:
	for p in ride.profiles:
		if p.kind == kind:
			return kind
	return ride.profiles[0].kind


func _share_roster() -> void:
	_roster.rpc(roster, racing)
	changed.emit()


func _on_peer_connected(id: int) -> void:
	if is_host():
		_set_up_link(peer.get_peer(id))


## A link to another machine: it gives up after TIMEOUT_MAX_MS of silence, and ENet's throttle never drops a state. ENet
## drops a share of the unreliable packets it sends once round trips run longer than the least it has seen, which
## a busy frame does: in one run Ben's states to the host stopped for 0.8 s, 5 s after it joined, the throttle's interval,
## and both others drew Ben standing (README, Multiplayer). A state is 20 a second and each one stands in for the last.
static func _set_up_link(p: ENetPacketPeer) -> void:
	if p:
		p.set_timeout(32, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
		p.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	var row := _row(roster, id)
	if not row.is_empty():
		roster.erase(row)
		_say("%s left" % row.name)
	if racing:
		_put_out(id)
	_share_roster()


func _on_connected() -> void:
	_set_up_link(peer.get_peer(1))
	_say("Joined")
	_hello.rpc_id(1, my_name, my_kind, VERSION)


func _on_failed() -> void:
	leave("No answer from the host")


func _on_server_gone() -> void:
	leave("The host left")


@rpc("any_peer", "call_remote", "reliable")
func _hello(rider_name: String, kind: String, version: int) -> void:
	if not is_host():
		return
	var id := api.get_remote_sender_id()
	var row := _row(roster, id)
	if version != VERSION or row.is_empty() and roster.size() >= MAX_RIDERS:
		_refused.rpc_id(id, "Another version of the game" if version != VERSION else "The heat is full")
		peer.disconnect_peer(id)  # after the refusal, which ENet sends first
		return
	var new := row.is_empty()
	if new:
		row = {"id": id}
		roster.append(row)
	row.name = _clean_name(rider_name)
	row.kind = _clean_kind(kind)
	if new:
		_say("%s joined" % row.name)
	_share_roster()


@rpc("authority", "call_remote", "reliable")
func _refused(why: String) -> void:
	leave(why.left(80))


@rpc("authority", "call_remote", "reliable")
func _roster(rows: Array, under_way: bool) -> void:
	roster = []
	for r in rows:
		if r is Dictionary and r.get("id") is int:
			roster.append({"id": r.id, "name": _clean_name(str(r.get("name", ""))), "kind": _clean_kind(str(r.get("kind", "")))})
	if under_way and _row(heat, my_id()).is_empty():
		_say("A heat is under way: you ride the next")
	else:
		changed.emit()


@rpc("authority", "call_local", "reliable")
func _begin(no: int, rows: Array) -> void:
	heat = []
	for r in rows:
		if r is Dictionary and r.get("id") is int and (r.get("lane") is float or r.get("lane") is int):
			heat.append({"id": r.id, "name": _clean_name(str(r.get("name", ""))), "kind": _clean_kind(str(r.get("kind", ""))),
					"lane": clampf(float(r.lane), -Rivals.OFF_MAX_M, Rivals.OFF_MAX_M)})
	heat_no = no
	racing = true
	results = []
	standings = []
	gone = {}
	tracks = {}
	_offset = {}
	_offset_at = {}
	race_t = 0.0
	going = false
	_pop_traffic()  # the lobby's traffic left out
	traffic = {"s": 0.0, "sent_bytes": 0, "sent_packets": 0, "received_bytes": 0, "received_packets": 0}
	var e := net_event()
	_course = ride.net_ride.ridden_line(e, ride.course_named(e.course)) if not e.is_empty() else null
	for r in heat:
		if r.id != my_id():
			var t = Ghost.Track.new()
			t.kind = r.kind
			tracks[r.id] = t
	if is_host():
		_heat_t = 0.0
		_first_in = INF
		_standings_left = 0.0
		_last_checkpoint = floorf((_course.length - Course.FINISH_M) / ride.CHECKPOINT_M) * ride.CHECKPOINT_M
		_prog = {}
		for r in heat:
			_prog[r.id] = {"s": 0.0, "checkpoint": 0.0, "cp_t": 0.0, "still": 0.0, "frames": -1, "over_m": 0.0, "claim": [], "out": false}
	_say("Heat %d: %d riders" % [heat_no, heat.size()])
	if _course != null and not _row(heat, my_id()).is_empty():
		if ride.lobby:
			ride.lobby.visible = false  # the heat's count takes the screen; the picker stays hidden under it (start_run())
		ride.start_event(e)


## A client's state, to the host, which takes it and passes it on.
@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _state(no: int, state: PackedFloat32Array) -> void:
	var id := api.get_remote_sender_id()
	if is_host() and no == heat_no and _take_state(id, state):
		_pass_on(id, state)


## Another rider's state, from the host.
@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _track(no: int, id: int, state: PackedFloat32Array) -> void:
	if no == heat_no and id != my_id():
		_take_state(id, state)


## Rider id's state: its snapshot into its track, and the offset of its clock read off when it left. Returns whether it
## was taken: not a stranger's, malformed or older than the last.
func _take_state(id: int, state: PackedFloat32Array) -> bool:
	var track = tracks.get(id)
	if track == null or state.size() != Ghost.FIELDS + 1:
		return false
	for v in state:
		if not is_finite(v):
			return false
	var snap := state.slice(0, Ghost.FIELDS)
	var n: int = track.size()
	if n > 0 and snap[0] <= track.time_of(n - 1):
		return false
	track.add(snap)
	if going:  # the offset: its clock as the state left less ours now, as it is read
		var now := clock()
		var o: float = snap[0] + state[Ghost.FIELDS] - now
		if _offset.has(id):
			o = maxf(_offset[id] - OFFSET_DECAY * maxf(now - _offset_at[id], 0.0), o)
		_offset[id] = o
		_offset_at[id] = now
	return true


@rpc("any_peer", "call_remote", "reliable")
func _finished(no: int, frames: int, over_m: float) -> void:
	if is_host() and racing and no == heat_no and is_finite(over_m):
		_take_finish(api.get_remote_sender_id(), frames, over_m)


@rpc("any_peer", "call_remote", "reliable")
func _out(no: int) -> void:
	if is_host() and racing and no == heat_no:
		_put_out(api.get_remote_sender_id())


@rpc("authority", "call_local", "unreliable_ordered", 2)
func _standings(no: int, rows: Array) -> void:
	if no != heat_no or not racing:
		return
	standings = rows.filter(func(r) -> bool: return r is Dictionary and r.get("id") is int)
	for r in standings:
		if r.get("out", false):
			gone[r.id] = true


@rpc("authority", "call_local", "reliable")
func _results(no: int, rows: Array) -> void:
	if no != heat_no:
		return
	results = rows.filter(func(r) -> bool: return r is Dictionary and r.get("id") is int)
	standings = results
	racing = false
	for r in results:
		if r.get("out", false):
			gone[r.id] = true
	_say("Heat %d is over" % heat_no)
