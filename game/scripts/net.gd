extends Node
## Multiplayer session manager for LAN and direct-IP heats on the Admiral Way cross.
##
## Uses Godot's high-level multiplayer API (`SceneMultiplayer`) over `ENetMultiplayerPeer`, mounted
## at this node's path via `SceneTree.set_multiplayer()` so RPC paths remain independent of the
## active map scene name. `scripts/lobby.gd` drives hosting and joining, and `scripts/net_ride.gd`
## runs each heat under the `"net"` event format.
##
## Host authority and RPC protocol:
##   - `_hello` (client to host): sends the player's name, rider profile kind, and protocol version.
##     The host maintains the join-ordered roster (host first) and broadcasts `_roster`.
##   - `_begin` (host to all): sends heat number, riders, and lane offsets. Each peer starts its
##     countdown on receipt so every rider's race clock starts from its own GO signal.
##   - `_state` (client to host) and `_track` (host to clients): sends each rider's 11-float ghost
##     snapshot (`ghost.gd`), its time the `moment()` its frame stands for, plus a 12th float recording
##     how long after that it left, at `SEND_HZ`, unreliable and ordered. `SceneMultiplayer.server_relay`
##     is disabled so clients upload each packet once to the host, which immediately forwards and
##     flushes it to other peers.
##   - `_finished` (client to host): reports finish time in physics frames from GO, distance past the
##     finish line, and how far the rider's race clock runs behind its `clock()`.
##   - `_out` (client to host): reports early exit from a heat, handled like a disconnect.
##   - `_standings` (host to all, 4 Hz): broadcasts arc length, finish frames, and out status.
##   - `_results` (host to all): broadcasts the final finish order once every rider is in or out.
##
## Refereeing and remote rendering:
## The host tracks each rider's arc length and checkpoints from snapshots (or directly from its own
## rider), accepting a finish claim only after observing the last checkpoint before the line at an
## earlier time. Riders are marked out if they leave, disconnect past `TIMEOUT_MAX_MS`, stall for
## `RaceRide.OUT_S`, remain on course `CLOSE_S` after the first finisher, or exceed the course time
## limit. Ordering ranks finishers by frame count, then overshoot distance, then active riders by
## distance reached.
##
## Remote riders are interpolated `DELAY_S` behind their estimated clocks (`render_time()`) via
## `Ghost.Track.at()`, and ride straight on for up to `COAST_S` when their snapshots run out. Every
## time that crosses the network is on the sender's `clock()`, the OS monotonic clock since its GO,
## which neither a late frame nor time Godot drops (`tick()`) can shift. Riders pass through each
## other like ghosts.
## Known limits: no NAT traversal, no rider-to-rider collisions, Admiral Way cross only, and the
## host must stay connected for a heat to finish.

const Course = preload("res://scripts/course.gd")
const Ghost = preload("res://scripts/ghost.gd")
const RaceRide = preload("res://scripts/race_ride.gd")
const Rivals = preload("res://scripts/rivals.gd")

## Default UDP port used when hosting or joining a multiplayer session.
const PORT := 24600
## Minimum number of riders required in the lobby to start a heat.
const MIN_RIDERS := 2
## Maximum number of riders in a heat, matching FIS snowboard cross heat sizes of 4 or 6.
const MAX_RIDERS := 6
## Target snapshot transmission rate per rider in Hz.
const SEND_HZ := 20
## Interpolation buffer delay (s) behind remote riders' estimated clocks (100 ms).
const DELAY_S := 0.1
## Longest time (s) a remote rider is drawn riding straight on past its newest snapshot. Mostly linear motion
## extrapolates well for "50-250ms or so" (Glenn Fiedler, "Snapshot Interpolation", gafferongames.com).
const COAST_S := 0.25
## ENet peer timeout lower bound in milliseconds before checking for disconnect.
const TIMEOUT_MIN_MS := 2000
## ENet peer timeout upper bound in milliseconds after which a silent peer is dropped.
const TIMEOUT_MAX_MS := 5000
## Clock-offset drift decay rate (s/s) allowing the estimate to follow a slowing peer clock.
const OFFSET_DECAY := 0.002
## Distance threshold (m) between consecutive snapshots treated as a reset teleport rather than interpolated.
const TELEPORT_M := 4.0
## Interval (s) between host standings broadcasts during an active heat.
const STANDINGS_S := 0.25
## Speed threshold (m/s) below which a rider counts as standing still for timeout refereeing.
const STILL_MS := 0.6
## Time limit (s) after the first rider finishes before remaining riders are marked out.
const CLOSE_S := 60.0
## Maximum character length accepted for player display names.
const NAME_MAX := 16
## Wire protocol version checked on `_hello`. Peers with a different version are refused.
const VERSION := 2
## Event ID in `events.json` used for multiplayer heats.
const EVENT := "admiral_cross"
## Combined IPv4 and UDP header overhead (bytes) per packet excluded from ENet byte counters.
const UDP_IP_BYTES := 28

## Emitted whenever the lobby roster, status message, active heat, or final results change.
signal changed

## Active ride controller (`scripts/ride.gd`).
var ride
## Dedicated `SceneMultiplayer` instance scoped to this node's path.
var api := SceneMultiplayer.new()
## Active `ENetMultiplayerPeer` while hosting or connected, or null when offline.
var peer: ENetMultiplayerPeer
## Local player's sanitized display name.
var my_name := "Rider"
## Local player's selected rider profile kind (such as `"ski"` or `"board"`).
var my_kind := "ski"
## Host-ordered lobby roster as `[{id, name, kind}]`, with the host first.
var roster: Array = []
## Human-readable session status text shown in the lobby UI.
var status := ""
## Monotonic counter of the active or most recently completed heat.
var heat_no := 0
## Riders assigned to the current heat as `[{id, name, kind, lane}]`, ordered left to right.
var heat: Array = []
## True while a heat has started and final results have not yet arrived.
var racing := false
## Final finish order broadcast by the host as `[{id, name, kind, frames, over_m, out, s}]`.
var results: Array = []
## Most recent live standings broadcast by the host as `[{id, s, frames, out}]`.
var standings: Array = []
## Map of peer ID to `true` for riders marked out of the current heat.
var gone := {}
## Map of remote peer ID to `Ghost.Track` holding received snapshots for the current heat.
var tracks := {}
## Local rider's elapsed race time (s) since GO, updated each physics frame by `net_ride.gd`.
var race_t := 0.0
## True once the local rider's countdown has finished and the heat is underway.
var going := false
## Optional diagnostic callback invoked by `net_ride.gd` after remote riders are positioned each tick.
var tick_hook: Callable
## Per-heat ENet bandwidth counters since GO: `{s, sent_bytes, sent_packets, received_bytes, received_packets}`.
var traffic := {}

var _offset := {}
var _offset_at := {}
var _go_us := 0.0
var _behind := 0.0
var _frame := -1
var _frame_us := 0.0
var _frame_ticks := 0
var _course = null
var _prog := {}
var _heat_t := 0.0
var _first_in := INF
var _standings_left := 0.0
var _last_checkpoint := 0.0


func _ready() -> void:
	# Disable Godot's built-in relay so clients send state once to the host for immediate forwarding.
	api.server_relay = false
	get_tree().set_multiplayer(api, get_path())
	api.peer_connected.connect(_on_peer_connected)
	api.peer_disconnected.connect(_on_peer_disconnected)
	api.connected_to_server.connect(_on_connected)
	api.connection_failed.connect(_on_failed)
	api.server_disconnected.connect(_on_server_gone)
	get_tree().physics_frame.connect(_on_physics_frame)


func _exit_tree() -> void:
	leave()
	get_tree().set_multiplayer(null, get_path())


## Hosts a multiplayer session on UDP `port` and initializes the roster with the local player.
## Returns `OK` on success or the underlying ENet error code.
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


## Begins connecting to a host at `address` and `port`.
## Connection completion or failure is reported asynchronously via ENet signals and `status`.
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


## Closes any active network peer, clears session and heat state, and sets `status` to `why`.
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


## Returns true if this peer is hosting or connected to an active session.
func in_session() -> bool:
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Returns true if this machine is currently hosting a session.
func is_host() -> bool:
	return peer != null and api.is_server()


## Returns this peer's multiplayer unique ID (1 for the host).
func my_id() -> int:
	return api.get_unique_id()


## Returns non-loopback, non-link-local IPv4 addresses on this machine for LAN joining.
static func lan_addresses() -> Array:
	return Array(IP.get_local_addresses()).filter(func(a: String) -> bool:
		return a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."))


## Updates the local player's display name and rider profile kind, syncing with the session if connected.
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


## Returns a duplicate of the `EVENT` definition from `events.json` with format set to `"net"`, or `{}` if absent.
func net_event() -> Dictionary:
	for e in ride.events_data.get("events", []):
		if e.id == EVENT:
			var out: Dictionary = e.duplicate(true)
			out.format = "net"
			return out
	return {}


## Returns true if this peer is the host, idle between heats, has at least `MIN_RIDERS`, and the course is loaded.
func can_start() -> bool:
	if not is_host() or racing or roster.size() < MIN_RIDERS:
		return false
	var e := net_event()
	return not e.is_empty() and ride.course_named(e.course) != null


## Starts a new heat for all players in `roster`, assigning lanes left to right in join order.
## Returns true if the heat started, or false if `can_start()` is false.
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


## Starts the next heat from the results screen when called by the host. Returns true if started.
func again() -> bool:
	return start_heat()


## Sends this rider's 11-float ghost snapshot `snap` to other peers (via the host when a client).
func send_state(snap: PackedFloat32Array) -> void:
	if not racing or not in_session():
		return
	var state := snap.duplicate()
	state[0] = moment()
	# Append send delay inside the packed float array (4 bytes instead of a separate 12-byte double arg).
	state.append(clock() - state[0])
	if is_host():
		_pass_on(1, state)
	else:
		_state.rpc_id(1, heat_no, state)
		peer.host.flush()


## Forwards rider `id`'s state packet to every other connected client in the heat and flushes ENet immediately.
func _pass_on(id: int, state: PackedFloat32Array) -> void:
	var peers := api.get_peers()
	for r in heat:
		if r.id != 1 and r.id != id and r.id in peers:
			_track.rpc_id(r.id, heat_no, id, state)
	peer.host.flush()


## Reports that the local rider crossed the finish line after `frames` physics ticks and `over_m` past the line.
func finish(frames: int, over_m: float) -> void:
	if not racing or not in_session():
		return
	if is_host():
		_take_finish(1, frames, over_m, _behind)
	else:
		_finished.rpc_id(1, heat_no, frames, over_m, _behind)


## Reports that the local rider exited heat `no` early, marking them out.
func leave_heat(no: int) -> void:
	going = false
	if not racing or no != heat_no or _row(heat, my_id()).is_empty() or not in_session():
		return
	if is_host():
		_put_out(1)
	else:
		_out.rpc_id(1, heat_no)


## Returns true if the local rider is out of the active heat, the heat has ended, or the session disconnected.
func out_of_heat() -> bool:
	return not results.is_empty() or gone.has(my_id()) or not in_session()


## Returns the time on rider `id`'s estimated `clock()` at which it should be rendered (`DELAY_S` behind live).
func render_time(id: int) -> float:
	return moment() + _offset.get(id, 0.0) - DELAY_S


## Samples remote rider `id`'s interpolated state at time `t` on its `clock()` for `Ghost.draw()`, or `{}` before first data.
## Holds the earlier snapshot across jumps of `TELEPORT_M` or more so put-backs snap cleanly instead of sliding.
## Past the newest snapshot the rider goes straight on at its last speed for up to `COAST_S`, then is held there.
func drawn_state(id: int, t: float) -> Dictionary:
	var track = tracks.get(id)
	if track == null or track.size() == 0:
		return {}
	var i: int = track.index_at(t)
	var last: int = track.size() - 1
	if i < last and _jumps(track, i):
		return track.at(track.time_of(i))
	var state: Dictionary = track.at(t)
	var past: float = t - track.time_of(last)
	if past > 0.0 and last > 0 and not _jumps(track, last - 1):
		# Two snapshots are at least 1 / SEND_HZ of riding apart, however close a late clock reading puts their times.
		var apart := maxf(track.time_of(last) - track.time_of(last - 1), 1.0 / SEND_HZ)
		var v: Vector3 = (track.position_of(last) - track.position_of(last - 1)) / apart
		state.pos += v * minf(past, COAST_S)
		if past < COAST_S:
			state.velocity = v
	return state


## Returns true if `track`'s rider was put back between snapshots `i` and `i + 1`.
static func _jumps(track, i: int) -> bool:
	return track.position_of(i).distance_to(track.position_of(i + 1)) >= TELEPORT_M


## Returns the physics-frame stride between consecutive outgoing state snapshots at `SEND_HZ`.
static func send_every() -> int:
	return maxi(roundi(float(Engine.physics_ticks_per_second) / SEND_HZ), 1)


## Reads how far the race clock `race_t` runs behind `clock()`, once each physics tick.
## A frame's last tick stands for the moment the engine's physics fraction of a step before the frame began, however late
## it runs. The ticks before it read a step more each, so the least reading holds. It may rise by `OFFSET_DECAY`, enough
## to follow Godot's delta smoothing, which shifts its time by up to a frame. Time Godot drops puts the race clock
## further behind for good. It drops time only in a frame that has run `Engine.max_physics_steps_per_frame` ticks, so
## the reading starts over at the last of those.
func tick() -> void:
	if not going:
		_go_us = _frame_us - race_t * 1e6
	var step := 1.0 / Engine.physics_ticks_per_second
	var behind := (_frame_us - _go_us) / 1e6 - Engine.get_physics_interpolation_fraction() * step - race_t
	if going and _frame_ticks < Engine.max_physics_steps_per_frame:
		behind = minf(_behind + OFFSET_DECAY * step, behind)
	_behind = behind


## Returns the time (s) since the local rider's GO on the OS clock, which runs on through stalls and dropped time.
func clock() -> float:
	return (float(Time.get_ticks_usec()) - _go_us) / 1e6


## Returns the time on `clock()` that the current physics tick stands for, however late it runs.
func moment() -> float:
	return race_t + _behind


## Runs before each physics tick: notes when its frame began and how many ticks that has run, for `tick()`, and reads the
## network. Godot itself polls after a frame's physics ticks, so the ticks that catch up after a stall would draw the
## others from what had come in before it.
func _on_physics_frame() -> void:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_frame_us = float(Time.get_ticks_usec())
		_frame_ticks = 0
	_frame_ticks += 1
	if racing and peer:
		api.poll()


func _physics_process(delta: float) -> void:
	if not racing or peer == null:
		return
	_count_traffic(delta)
	if is_host():
		_referee(delta)


## Advances host-side heat refereeing: checkpoint validation, stall and timeout checks, standings, and final results.
func _referee(delta: float) -> void:
	_heat_t += delta
	var t: float = _heat_t - ride.COUNT_S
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


## Returns the host's latest known `{pos, speed, t}` for rider `id`, or `{}` if not yet available.
func _where(id: int) -> Dictionary:
	if id == my_id():
		if ride.mode != ride.net_ride or not going:
			return {}
		return {"pos": ride.rider.global_position, "speed": ride.rider.velocity.length(), "t": moment()}
	var track = tracks.get(id)
	if track == null or track.size() == 0:
		return {}
	var n: int = track.size()
	var speed := 0.0
	if n > 1:
		speed = track.position_of(n - 1).distance_to(track.position_of(n - 2)) / maxf(track.time_of(n - 1) - track.time_of(n - 2), 1e-3)
	return {"pos": track.position_of(n - 1), "speed": speed, "t": track.time_of(n - 1)}


## Records a pending finish claim for rider `id` and attempts to settle it against observed checkpoints.
func _take_finish(id: int, frames: int, over_m: float, behind: float) -> void:
	var p: Dictionary = _prog.get(id, {})
	if p.is_empty() or p.out or p.frames >= 0 or frames <= 0:
		return
	p.claim = [frames, over_m, float(frames) / Engine.physics_ticks_per_second + behind]
	_settle(id)


## Accepts a pending finish claim once the rider has passed the last checkpoint before the claimed time.
func _settle(id: int) -> void:
	var p: Dictionary = _prog[id]
	var frames: int = p.claim[0]
	if p.checkpoint < _last_checkpoint or p.claim[2] < p.cp_t:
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


## Builds sorted compact standings rows `[{id, s, frames, out}]` for periodic broadcast.
func _places() -> Array:
	var rows := []
	for row in heat:
		var p: Dictionary = _prog[row.id]
		rows.append({"id": row.id, "s": p.s, "frames": p.frames, "over_m": p.over_m, "out": p.out})
	rows.sort_custom(_before)
	return rows.map(func(r: Dictionary) -> Dictionary: return {"id": r.id, "s": r.s, "frames": r.frames, "out": r.out})


## Builds sorted complete finish-order rows for the final results broadcast.
func _final() -> Array:
	var rows := []
	for row in heat:
		var p: Dictionary = _prog[row.id]
		rows.append({"id": row.id, "name": row.name, "kind": row.kind, "frames": p.frames, "over_m": p.over_m, "out": p.out, "s": p.s})
	rows.sort_custom(_before)
	return rows


## Comparator returning true if row `a` ranks ahead of row `b` (finishers by frames and overshoot, then active by distance).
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


## Accumulates ENet sent and received byte and packet statistics while the rider is active in a heat.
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


## Returns `kind` if it matches a loaded rider profile, otherwise the first available profile kind.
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


## Configures peer timeouts to `TIMEOUT_MAX_MS` and disables ENet's unreliable packet throttle.
## Because each 20 Hz state replaces the previous one, keeping the throttle flat prevents brief frame
## hiccups from triggering multi-hundred-millisecond packet drop windows.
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
		peer.disconnect_peer(id)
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
	_pop_traffic()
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
			ride.lobby.visible = false
		ride.start_event(e)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _state(no: int, state: PackedFloat32Array) -> void:
	var id := api.get_remote_sender_id()
	if is_host() and no == heat_no and _take_state(id, state):
		_pass_on(id, state)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _track(no: int, id: int, state: PackedFloat32Array) -> void:
	if no == heat_no and id != my_id():
		_take_state(id, state)


## Validates and appends rider `id`'s state packet to its track, updating the peer clock offset estimate.
## Returns false if the sender is unknown, the payload is malformed, or the timestamp is not newer.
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
	if going:
		var now := clock()
		var o: float = snap[0] + state[Ghost.FIELDS] - now
		if _offset.has(id):
			o = maxf(_offset[id] - OFFSET_DECAY * maxf(now - _offset_at[id], 0.0), o)
		_offset[id] = o
		_offset_at[id] = now
	return true


@rpc("any_peer", "call_remote", "reliable")
func _finished(no: int, frames: int, over_m: float, behind: float) -> void:
	if is_host() and racing and no == heat_no and is_finite(over_m) and is_finite(behind):
		_take_finish(api.get_remote_sender_id(), frames, over_m, behind)


@rpc("any_peer", "call_remote", "reliable")
func _out(no: int) -> void:
	if is_host() and racing and no == heat_no:
		_put_out(api.get_remote_sender_id())


func _take_rows(rows: Array) -> Array:
	var out := rows.filter(func(r) -> bool: return r is Dictionary and r.get("id") is int)
	for r in out:
		if r.get("out", false):
			gone[r.id] = true
	return out


@rpc("authority", "call_local", "unreliable_ordered", 2)
func _standings(no: int, rows: Array) -> void:
	if no != heat_no or not racing:
		return
	standings = _take_rows(rows)


@rpc("authority", "call_local", "reliable")
func _results(no: int, rows: Array) -> void:
	if no != heat_no:
		return
	results = _take_rows(rows)
	standings = results
	racing = false
	_say("Heat %d is over" % heat_no)
