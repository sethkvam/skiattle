extends "res://scripts/ride_mode.gd"
## Ride mode for bracketed ski/board cross and single-stage rival races.
##
## Cross events start with a timed qualification run against an unseen field to
## seed a 16-rider bracket, followed by four-rider elimination heats. Race
## events pit the player directly against three rivals for finish order. Rivals
## follow cached racing lines ([code]rivals.gd[/code]) over a collision ground
## strip built along the course so distant bots stay grounded away from the
## camera. [code]ride.gd[/code] holds the active [code]ride.others[/code] array
## for holds and countdown release while this mode populates, tracks, and scores
## them.

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Hud = preload("res://scripts/hud.gd")
const Bests = preload("res://scripts/bests.gd")

## Half-width in meters of the collision ground strip built along the course
## (extends past [code]ride.OFF_RESET_M[/code] so off-line riders remain supported).
const GROUND_HALF_W := 64.0
## Seconds a rival may stay nearly stationary before being eliminated from the
## stage.
const OUT_S := 10.0

## Active [code]Events.Bracket[/code] for a cross event, or null during a race.
var bracket
## Current heat dictionary from [member bracket], or empty outside heats.
var heat: Dictionary = {}
var _riding := ""              # stage currently active on the course (ride.stage advances first)
var _ground: StaticBody3D
var _pool: Array = []          # reusable rival Rider nodes allocated on demand
var _lines := {}               # course signature -> cached Rivals.Lines for this session


## Initializes the cross bracket or single race stage, builds the collision
## ground strip along the ridden segment, and returns that line.
func start(e: Dictionary, c):
	var line = ridden_line(e, c)
	if e.format == "cross":
		bracket = Events.Bracket.new(Events.field(ride.events_data.get("cross_field", {}), ride.events_data.get("rivals", [])),
				hash(e.id) ^ (ride.bracket_seed if ride.bracket_seed >= 0 else Time.get_ticks_usec()))
		ride.stage = "qualification"
	else:
		ride.stage = "race"
	if ride.terrain:
		_ground = Events.ground_strip(ride.terrain, line, GROUND_HALF_W)
		ride.get_parent().add_child(_ground)
	return line


## Populates [code]ride.others[/code] for the current stage: hidden field
## riders during qualification, or visible opponents in starting lanes for
## heats and races.
func start_stage() -> void:
	_riding = ride.stage
	match ride.stage:
		"qualification":
			# Qualification runs one at a time visually while rivals run unseen alongside for field times.
			for id in bracket.riders:
				if id != Events.PLAYER:
					_add_other(bracket.riders[id], 0.0, false)
		"heat":
			heat = bracket.heat_of(Events.PLAYER)
			_add_lanes(heat.riders.map(func(id): return bracket.riders[id]))
		"race":
			var field := [{"id": Events.PLAYER}]
			var roster := Rivals.roster(ride.events_data)
			for id in ride.events_data.get("race_rivals", []):
				field.append(roster[id])
			_add_lanes(field)


# Places the player and rivals side by side across the starting lanes.
func _add_lanes(field: Array) -> void:
	var lanes: Array = rival_lines().lanes(field.size())
	for i in field.size():
		if field[i].id == Events.PLAYER:
			place_on_line(ride.rider, 0.0, lanes[i])
		else:
			_add_other(field[i], lanes[i], true)


## Returns the cached [code]Rivals.Lines[/code] for [code]ride.course[/code],
## keyed by course name, endpoints, and length so sliced courses reuse their
## lines while updating raycast exclusions for the active ground strip.
func rival_lines():
	var c = ride.course
	var a: Vector3 = c.points[0]
	var b: Vector3 = c.points[-1]
	var key := "%s %.1f %.1f %.1f %.1f %.1f" % [c.name, a.x, a.z, b.x, b.z, c.length]
	if not _lines.has(key):
		_lines[key] = Rivals.Lines.new(c, ride.get_parent(), ride.rider.get_world_3d().direct_space_state, through_ground())
	var lines = _lines[key]
	lines.look_through(through_ground())
	return lines


## Returns the RID exclusion list containing the temporary ground strip, if
## present, so snow queries sample the underlying terrain directly.
func through_ground() -> Array[RID]:
	var out: Array[RID] = []
	if _ground:
		out.append(_ground.get_rid())
	return out


# Spawns or reuses a pooled rival rider at lateral offset off meters from the
# start line. Visible rivals can collide with the player and show name tags.
func _add_other(rival: Dictionary, off: float, seen: bool) -> void:
	var others: Array = ride.others
	if others.size() == _pool.size():
		var n: CharacterBody3D = Rider.new()
		n.name = "Rider%d" % (_pool.size() + 2)
		n.profile = ride.profiles[0]  # rivals always ski because their speed limits are tuned on skis
		ride.get_parent().add_child(n)
		n.set_physics_process(false)
		_pool.append(n)
	var r: CharacterBody3D = _pool[others.size()]
	var grudge: int = ride.career.grudge(rival.id)
	r.visible = seen
	place_on_line(r, 0.0, off)
	var lines = rival_lines()
	var limits: Dictionary = Rivals.limits(rival, grudge)
	var bot = Rivals.Bot.new(lines.line(rival.line, rival.side))
	bot.a_lat = limits.a_lat
	bot.v_cap = limits.v_cap
	bot.through = through_ground()
	if seen:
		bot.grudge = grudge
		bot.target = ride.rider
	lines.prepare(bot, r, rival.line, rival.side)
	others.append({"id": rival.id, "name": rival.name, "cap": limits.v_cap, "seen": seen, "rider": r, "bot": bot, "s": 0.0,
			"t": 0.0, "still": 0.0, "done": false, "finish": INF, "touched": -INF, "grudge": grudge})


## Advances all active rivals along the course, resolves body checks against
## visible rivals, removes finished or stalled bots, and respawns stray bots at
## their last checkpoint.
func follow_others(delta: float) -> void:
	var course = ride.course
	for o in ride.others:
		if o.done:
			continue
		var r: CharacterBody3D = o.rider
		o.t += delta
		if o.seen and ride.state == ride.State.RIDE:
			_touch(o)
		var at: Dictionary = course.locate(r.global_position, o.s)
		o.s = at.s
		o.still = o.still + delta if r.velocity.length() < 0.6 else 0.0
		if course.finished(o.s):
			o.finish = o.t
			_take_off(o)
		elif o.still > OUT_S or o.t > course.time_limit():
			_take_off(o)
		elif at.dist > ride.OFF_RESET_M or r.global_position.y < ride.low_y - Course.OFF_MAP_M:
			var back: float = floorf(o.s / ride.CHECKPOINT_M) * ride.CHECKPOINT_M
			place_on_line(r, back, 0.0)
			o.bot.s = o.bot.course.locate(r.global_position).s
			o.s = back


# Disables and hides a rival once it finishes or is eliminated so it does not
# run into obstacles past the finish line.
func _take_off(o: Dictionary) -> void:
	o.done = true
	o.rider.driver = null
	o.rider.set_physics_process(false)
	o.rider.visible = false


# Resolves player-rival contact: the faster incoming rider knocks the other
# down, and knocking down a rival increments its grudge for future stages.
func _touch(o: Dictionary) -> void:
	var rider: CharacterBody3D = ride.rider
	if ride.clock - o.touched < Rivals.KNOCK_AGAIN_S:
		return
	var who: String = Rivals.touch(rider, o.rider, o.bot.grudge)  # uses starting grudge, new knock applies next stage
	if who == "":
		return
	o.touched = ride.clock
	if who == "other":
		var push: Vector3 = Rivals.knock_push(rider, o.rider)
		rider.velocity -= push
		o.rider.knock_down(Events.PLAYER, push)
		ride.career.grudges[o.id] = ride.career.grudge(o.id) + 1
		ride.career.save()
		ride.hud.say("You knocked %s down" % o.name)
	else:
		var push: Vector3 = Rivals.knock_push(o.rider, rider)
		o.rider.velocity -= push
		rider.knock_down(o.id, push)
		ride.hud.say("%s knocked you down" % o.name)


func _all_others_in() -> bool:
	return ride.others.all(func(o): return o.done)


## Returns true in a cross heat once every rival has already finished, ending
## the player's heat in last place.
func out() -> bool:
	return _riding == "heat" and _all_others_in()


# Returns rider IDs ordered by finish time first, then furthest arc length.
func _heat_order() -> Array:
	var rows := [{"id": Events.PLAYER, "finish": ride.player_finish, "s": ride.s}]
	for o in ride.others:
		rows.append({"id": o.id, "finish": o.finish, "s": o.s})
	rows.sort_custom(func(a, b): return a.finish < b.finish or a.finish == b.finish and a.s > b.s)
	return rows.map(func(r): return r.id)


func _other(id: String) -> Dictionary:
	for o in ride.others:
		if o.id == id:
			return o
	return {}


## Updates the standard event HUD [param h] and displays live standings during
## heats and races.
func hud(h) -> void:
	super.hud(h)
	if not _riding in ["heat", "race"] or ride.active_event.is_empty():
		return
	var lines := []
	var order := _heat_order()
	for i in order.size():
		var id: String = order[i]
		var t: float = ride.player_finish if id == Events.PLAYER else _other(id).finish
		lines.append("%d  %s%s" % [i + 1, "You" if id == Events.PLAYER else _other(id).name, "  %s" % Hud.time(t) if t < INF else ""])
	h.positions.text = "\n".join(PackedStringArray(lines))


## Returns the HUD label for the current qualification, heat, or rival race.
func stage_name() -> String:
	match ride.stage:
		"qualification":
			return "qualification"
		"heat":
			return heat.get("name", "heat").to_lower()
		"race":
			return "%d rivals" % ride.others.size()
	return ""


## Enables boost meter charging during cross events and disables it for plain
## rival races.
func score_mode() -> String:
	return "race" if ride.active_event.format == "cross" else ""


## Waits at the finish line until all rivals have finished or been eliminated.
func waits() -> bool:
	if _all_others_in():
		return false
	ride.hud.middle.text = "%s\n%s" % [Hud.time(ride.player_finish) if ride.player_finish < INF else "Out", "the others are still riding"]
	return true


## Evaluates the completed qualification, heat, or race stage and returns true
## when the event is finished.
func result() -> bool:
	match ride.stage:
		"qualification":
			return _qualified()
		"heat":
			return _heat_ridden()
		"race":
			return _race_ridden()
	return false


## Restarts the current stage (rather than the whole bracket) on pause-menu
## Restart.
func restart() -> void:
	ride.start_stage()


# Seeds the cross bracket from qualification times and prepares the first heat.
func _qualified() -> bool:
	var player_finish: float = ride.player_finish
	var times := {Events.PLAYER: player_finish}
	for o in ride.others:
		times[o.id] = o.finish
	bracket.seed_from(times)
	_keep_qualification(player_finish)
	ride.career.save()
	ride.stage = "heat"
	heat = bracket.heat_of(Events.PLAYER)
	var who := []
	for id in heat.riders:
		who.append(bracket.riders[id].name)
	ride.hud.middle.text = "Qualified %s of %d in %s%s\n%s: %s" % [Events.ordinal(bracket.seeds.find(Events.PLAYER) + 1),
			bracket.seeds.size(), Hud.time(player_finish), Bests.mark(ride.scoring.assists()),
			heat.name, ", ".join(PackedStringArray(who))]
	return false


# Records qualification time t in the career file under its assist category.
func _keep_qualification(t: float) -> void:
	ride.career.keep(ride.active_event.id, "qualification_s", t, false, ride.scoring.assists())


# Records heat order in the bracket, resolves remaining heats in the round, and
# either advances to the player's next heat or awards the final placement.
func _heat_ridden() -> bool:
	var order := _heat_order()
	bracket.record(heat, order)
	for h in bracket.current().heats:
		if h.order.is_empty():
			bracket.resolve(h)
	var place := order.find(Events.PLAYER) + 1
	var line := "%s: %s" % [heat.name, Events.ordinal(place)]
	bracket.advance()
	while not bracket.over() and bracket.heat_of(Events.PLAYER).is_empty():
		for h in bracket.current().heats:
			bracket.resolve(h)
		bracket.advance()
	if not bracket.over():
		heat = bracket.heat_of(Events.PLAYER)
		ride.hud.middle.text = "%s, through to the %s" % [line, heat.name.to_lower()]
		return false
	var final_place: int = bracket.place_of(Events.PLAYER)
	var medal := Events.medal_for_place(final_place)
	ride.career.keep(ride.active_event.id, "place", final_place, false, ride.event_used())
	if medal != "":
		ride.career.award(ride.active_event.id, medal, ride.event_used())
	ride.hud.middle.text = "%s\n%s place%s" % [line, Events.ordinal(final_place),
			": %s medal" % medal if medal != "" else ""]
	return true


# Records single-stage rival race finish order, best time, and medal.
func _race_ridden() -> bool:
	var player_finish: float = ride.player_finish
	var order := _heat_order()
	var place := order.find(Events.PLAYER) + 1
	var medal := Events.medal_for_place(place)
	ride.career.keep(ride.active_event.id, "place", place, false, ride.event_used())
	ride.career.keep(ride.active_event.id, "time_s", player_finish, false, ride.event_used())
	if medal != "":
		ride.career.award(ride.active_event.id, medal, ride.event_used())
	var lines := []
	for i in order.size():
		var id: String = order[i]
		var t: float = player_finish if id == Events.PLAYER else _other(id).finish
		lines.append("%s  %s  %s" % [Events.ordinal(i + 1), "You" if id == Events.PLAYER else _other(id).name, Hud.time(t)])
	ride.hud.middle.text = "%s\n%s place%s" % ["\n".join(PackedStringArray(lines)), Events.ordinal(place),
			": %s medal" % medal if medal != "" else ""]
	return true


## Frees the collision ground strip and clears bracket and heat state.
func end() -> void:
	if _ground:
		_ground.queue_free()
		_ground = null
	_riding = ""
	bracket = null
	heat = {}
