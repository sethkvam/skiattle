extends "res://scripts/ride_mode.gd"
## Ride mode for multiplayer cross heats (format [code]"net"[/code]).
##
## Two to six players race side by side across a network session managed by
## [code]net.gd[/code]. The local rider runs full physics in its assigned lane,
## while remote players are rendered as non-colliding figures interpolated from
## network snapshots via [code]Ghost.draw()[/code].
##
## Each client times its own run from its start signal and reports its finish
## in physics frames to the host, which broadcasts the authoritative finish
## order. Multiplayer heats do not record career bests, medals, or ghosts, and
## cannot pause simulation time.

const Ghost = preload("res://scripts/ghost.gd")
const Hud = preload("res://scripts/hud.gd")

var _figures := {}     # peer id -> non-colliding figure node for each remote player
var _names := {}       # peer id -> display name
var _frame := 0        # physics frames elapsed since local GO
var _heat_no := 0      # heat number owned by this mode instance
var _reported := false # whether the local finish has been sent to the host


## Returns the course segment for the multiplayer event [param e] on [param c].
func start(e: Dictionary, c):
	return ridden_line(e, c)


## Places the local rider and spawns visual figures for all remote players in
## their host-assigned starting lanes.
func start_stage() -> void:
	var net = ride.net
	_heat_no = net.heat_no
	_frame = 0
	_reported = false
	net.race_t = 0.0
	net.going = false
	_drop_figures()
	for row in net.heat:
		if row.id == net.my_id():
			place_on_line(ride.rider, 0.0, row.lane)
			continue
		var f: CharacterBody3D = Ghost.make_figure(ride.get_parent(), row.kind, false)
		f.name = "Player%d" % (_figures.size() + 2)
		place_on_line(f, 0.0, row.lane)
		Ghost.draw(f, {"pos": f.global_position, "velocity": Vector3.ZERO, "yaw": atan2(f.heading.x, f.heading.z),
				"normal": Vector3.UP, "steer": 0.0, "air_s": 0.0, "air_pitch": 0.0, "flags": Ghost.FLAG_ON_SNOW}, 1.0)
		_figures[row.id] = f
		_names[row.id] = row.name


## Advances the network session clock, transmits local state snapshots at the
## configured send interval, updates remote player figures, and reports the
## local finish once crossed.
func follow_others(delta: float) -> void:
	var net = ride.net
	net.race_t = ride.clock if ride.state == ride.State.RIDE else net.race_t + delta
	net.tick()
	net.going = true
	if _frame % net.send_every() == 0:
		net.send_state(Ghost.snapshot(ride.rider, net.race_t))
	_frame += 1
	for id in _figures:
		var f: CharacterBody3D = _figures[id]
		f.visible = not net.gone.has(id)
		var st: Dictionary = net.drawn_state(id, net.render_time(id))
		if f.visible and not st.is_empty():
			Ghost.draw(f, st, delta)
	if ride.player_finish < INF and not _reported:
		_report()
	if net.tick_hook.is_valid():
		net.tick_hook.call()


# Sends the local finish time in physics frames and overshoot distance to the host.
func _report() -> void:
	_reported = true
	var frames := roundi(ride.player_finish * Engine.physics_ticks_per_second)
	ride.net.finish(frames, ride.s - (ride.course.length - _Course.FINISH_M))


## Returns true if the host closed the heat or the network session ended.
func out() -> bool:
	return ride.net.out_of_heat()


## Waits at the finish line until the host delivers final results or the session
## disconnects.
func waits() -> bool:
	if ride.player_finish < INF and not _reported:
		_report()
	if not ride.net.results.is_empty() or not ride.net.in_session():
		return false
	ride.hud.middle.text = "%s\n%s" % [Hud.time(ride.player_finish) if ride.player_finish < INF else "Out", "the others are still riding"]
	return true


## Displays the host's authoritative finish order and times on the HUD.
func result() -> bool:
	var net = ride.net
	if net.results.is_empty():
		ride.hud.middle.text = "No result: %s" % (net.status if net.status != "" else "the session ended")
		return true
	var lines := []
	var place := 0
	for i in net.results.size():
		var r: Dictionary = net.results[i]
		var who: String = "You" if r.id == net.my_id() else r.name
		if r.id == net.my_id():
			place = i + 1
		lines.append("%s  %s  %s" % [Events.ordinal(i + 1), who, Hud.time(float(r.frames) / Engine.physics_ticks_per_second) if r.frames >= 0 else "Out"])
	if place > 0:
		lines.append("%s place" % Events.ordinal(place))
	if not net.is_host():
		lines.append("The host starts the next heat")
	ride.hud.middle.text = "\n".join(PackedStringArray(lines))
	return true


## Requests the host to start another heat when Enter is pressed over results.
func again() -> void:
	if not ride.net.again():
		ride.hud.say("The host starts the next heat" if ride.net.in_session() else "The session has ended", 2.0)


## Returns false because pausing or entering the free camera would desynchronize
## this player from the live heat.
func holds_time() -> bool:
	return false


## Updates the riding HUD [param h] with rider count, progress, live host
## standings, and the trick line.
func hud(h) -> void:
	var net = ride.net
	h.run_line("%s: %d riders" % [ride.active_event.name, net.heat.size()])
	h.progress_line()
	var lines := []
	for i in net.standings.size():
		var r: Dictionary = net.standings[i]
		var who: String = "You" if r.id == net.my_id() else _names.get(r.id, "?")
		var at: String = Hud.time(float(r.frames) / Engine.physics_ticks_per_second) if r.frames >= 0 else ("out" if r.out else "")
		lines.append("%d  %s%s" % [i + 1, who, "  %s" % at if at != "" else ""])
	h.positions.text = "\n".join(PackedStringArray(lines))
	h.update_trick()


## Returns the stage label for multiplayer heats.
func stage_name() -> String:
	return "multiplayer"


## Returns an empty string to disable ghosts during multiplayer heats.
func ghost_key() -> String:
	return ""


## Enables race-style boost meter charging from tricks.
func score_mode() -> String:
	return "race"


## Returns visible remote player figures and names for HUD name tags.
func drawn() -> Array:
	var out := []
	for id in _figures:
		if _figures[id].visible:
			out.append({"rider": _figures[id], "name": _names[id]})
	return out


## Frees remote figures, notifies the network session that this player left the
## heat, and reopens the lobby once back on the menu if still connected.
func end() -> void:
	super.end()
	_drop_figures()
	var net = ride.net
	net.leave_heat(_heat_no)
	if net.in_session():
		_back_to_lobby.call_deferred()


func _back_to_lobby() -> void:
	if ride.state == ride.State.MENU and ride.net.in_session():
		ride.lobby.open()


func _drop_figures() -> void:
	for id in _figures:
		_figures[id].queue_free()
	_figures = {}
	_names = {}
