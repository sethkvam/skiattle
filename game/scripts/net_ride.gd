extends "res://scripts/ride_mode.gd"
## A multiplayer heat (task M1): the format "net", the Admiral Way cross ridden by two to six players on as many machines,
## the session in scripts/net.gd. This machine's rider rides in its lane as in any event, by the keys or P's autopilot;
## each other player's is a figure drawn from its snapshots (Ghost.draw()), with no collider and no physics, so riders
## pass through each other as ghosts do. Each physics frame, from this rider's GO on, sends its state every
## Net.send_every() frames and draws the others where net.gd says they were DELAY_S ago.
##
## The rider's own clock is its time, from its own GO, as on any run; the host takes the finish it reports in physics
## frames and sends back everyone's order. The rider waits at the line for it, and a heat the host has closed, or a session
## gone, ends the rider's run wherever it is (out()). Nothing goes in the career file: no best, no medal, no ghost.
##
## Its time can't be held: Esc only asks whether to leave the heat, which puts the rider out of it and back in the lobby,
## and the free camera stays shut (holds_time()). Enter over the results is the host's: the next heat for everyone.

const Ghost = preload("res://scripts/ghost.gd")
const Hud = preload("res://scripts/hud.gd")

var _figures := {}     # id -> the figure each other rider is drawn with, this heat
var _names := {}       # id -> its name
var _frame := 0        # physics frames since this rider's GO
var _heat_no := 0      # the heat this mode rides (net.gd's heat_no moves on first when the next begins)
var _reported := false # this rider's finish went to the host


func start(e: Dictionary, c):
	return ridden_line(e, c)


## The rider in its lane, and each other rider standing in its own, as the host laid them out.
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


## Each physics frame from the GO, riding and in at the line: the race clock (the run's clock while riding, on past the
## finish), this rider's state out, and the others drawn.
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


## The finish to the host: in physics frames from the GO, and how far past the line the rider was at that frame.
func _report() -> void:
	_reported = true
	var frames := roundi(ride.player_finish * Engine.physics_ticks_per_second)
	ride.net.finish(frames, ride.s - (ride.course.length - _Course.FINISH_M))


## The heat closed or the session gone: in, wherever the rider is.
func out() -> bool:
	return ride.net.out_of_heat()


## In at the line: the finish order waits on the host's results.
func waits() -> bool:
	if ride.player_finish < INF and not _reported:
		_report()
	if not ride.net.results.is_empty() or not ride.net.in_session():
		return false
	ride.hud.middle.text = "%s\n%s" % [Hud.time(ride.player_finish) if ride.player_finish < INF else "Out", "the others are still riding"]
	return true


## The host's finish order, the same on every machine; or why there is none.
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


## Enter over the results: the host's next heat, for everyone.
func again() -> void:
	if not ride.net.again():
		ride.hud.say("The host starts the next heat" if ride.net.in_session() else "The session has ended", 2.0)


## The pause would hold this rider while the others ride on, and stop its clock.
func holds_time() -> bool:
	return false


## The places under the speed, from the host's standings.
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


func stage_name() -> String:
	return "multiplayer"


## No ghost: the others are the race.
func ghost_key() -> String:
	return ""


## A cross races: the meter fills and spends as in one.
func score_mode() -> String:
	return "race"


## The other players' figures, for their name tags.
func drawn() -> Array:
	var out := []
	for id in _figures:
		if _figures[id].visible:
			out.append({"rider": _figures[id], "name": _names[id]})
	return out


## The heat left or over: the figures go, a rider who leaves it before its end is out of it, and in a session the lobby
## comes back once the menu is up (unless the next heat has begun meanwhile).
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
