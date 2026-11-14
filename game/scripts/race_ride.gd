extends "res://scripts/ride_mode.gd"
## A cross and a race (task P4, out of scripts/ride.gd), with the others on the course. A cross seeds a bracket from a timed
## qualification run, which FIS rides one at a time while the field rides it unseen alongside, and races heats of four
## against rivals (scripts/rivals.gd), with the heat's places on the HUD; a race rides a run against three rivals to a finish
## order, SSX's way. The rivals ride racing lines read once a line (rival_lines()), over a ground strip laid along it for
## riders away from the camera, and a touch knocks down whichever went into the other slower. ride.gd keeps the list of
## riders on the course (ride.others), which its holds switch and its count starts; this file fills it, follows it and reads
## the results from it.

const Course = preload("res://scripts/course.gd")
const Rider = preload("res://scripts/rider.gd")
const Rivals = preload("res://scripts/rivals.gd")
const Hud = preload("res://scripts/hud.gd")
const Bests = preload("res://scripts/bests.gd")

const GROUND_HALF_W := 64.0 # m either side of a cross's line that has ground for every rider (past OFF_RESET_M)
const OUT_S := 10.0         # s another rider may stand still before it is out of the heat (test_runs.gd's ABANDON_S)

var bracket                    # Events.Bracket of the cross being ridden
var heat: Dictionary = {}      # the bracket's heat being ridden
var _riding := ""              # the stage the riders on the course are riding (ride.stage moves on first)
var _ground: StaticBody3D
var _pool: Array = []          # Rider nodes for the others, made once
var _lines := {}               # a line's name and range (_lines_key()) -> its Rivals.Lines, one set a line for the session


## A cross's bracket and its qualification first, or a race; either over a ground strip along its line.
func start(e: Dictionary, c):
	var line = ridden_line(e, c)
	if e.format == "cross":
		bracket = Events.Bracket.new(Events.field(ride.events_data.get("cross_field", {}), ride.events_data.get("rivals", [])),
				hash(e.id) ^ (ride.bracket_seed if ride.bracket_seed >= 0 else Time.get_ticks_usec()))
		ride.stage = "qualification"
	else:
		ride.stage = "race"
	_lay_ground(line)
	return line


## The field placed for the stage: unseen on a qualification, in lanes at a heat's or a race's start.
func start_stage() -> void:
	_riding = ride.stage
	match ride.stage:
		"qualification":
			# FIS rides it one at a time. The rivals ride it unseen alongside: the field's times.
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


## Puts rider r at arc length at, off m right of the line, on what is under it, facing along the line.
func _place(r: CharacterBody3D, at: float, off: float) -> void:
	var course = ride.course
	var d: Vector3 = course.direction_at(at + 3.0)
	var q: Vector3 = course.point_at(at) + d.cross(Vector3.UP) * off
	var y: float = q.y - (Course.LINE_OVER_M - Course.START_OVER_M)  # START_OVER_M over the snow, as Course.start_at()
	var ray := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 10.0, 1)
	var hit: Dictionary = ride.rider.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		y = hit.position.y + Course.START_OVER_M
	r.place(Vector3(q.x, y, q.z), d)


## The field side by side at the start, in lanes left to right: the rider where it's among them.
func _add_lanes(field: Array) -> void:
	var lanes: Array = rival_lines().lanes(field.size())
	for i in field.size():
		if field[i].id == Events.PLAYER:
			_place(ride.rider, 0.0, lanes[i])
		else:
			_add_other(field[i], lanes[i], true)


## The racing lines of the course being ridden, read once a line: by its name and range, not the course, as a sliced line
## (Events.slice()) is a new course on every start. Their readings look through the ground strip laid for this start,
## not the one laid when they were first read, which end() has freed since. P's autopilot on a rival's terms reads them
## too (ride.gd's new_autopilot()).
func rival_lines():
	var key := _lines_key(ride.course)
	if not _lines.has(key):
		_lines[key] = Rivals.Lines.new(ride.course, ride.get_parent(), ride.rider.get_world_3d().direct_space_state, through_ground())
	var lines = _lines[key]
	lines.look_through(through_ground())
	return lines


## A line's name and where it runs: its ends, and its length. A slice of a run is the same line every time it is cut.
static func _lines_key(c) -> String:
	var a: Vector3 = c.points[0]
	var b: Vector3 = c.points[-1]
	return "%s %.1f %.1f %.1f %.1f %.1f" % [c.name, a.x, a.z, b.x, b.z, c.length]


## The event's ground strip, for what reads the snow: the terrain gives its heights, and truer.
func through_ground() -> Array[RID]:
	var out: Array[RID] = []
	if _ground:
		out.append(_ground.get_rid())
	return out


## Ground for riders away from the camera, along the line the event rides.
func _lay_ground(line) -> void:
	if ride.terrain:
		_ground = Events.ground_strip(ride.terrain, line, GROUND_HALF_W)
		ride.get_parent().add_child(_ground)


## A rival on the course, off m right of the line at the start. seen: it rides with the rider, and can touch it.
func _add_other(rival: Dictionary, off: float, seen: bool) -> void:
	var others: Array = ride.others
	if others.size() == _pool.size():
		var n: CharacterBody3D = Rider.new()
		n.name = "Rider%d" % (_pool.size() + 2)
		n.profile = ride.profiles[0]  # the others ride skis whatever the rider picked: their limits were measured on skis (README, Ghosts and rivals)
		ride.get_parent().add_child(n)
		var tag := Label3D.new()
		tag.name = "Tag"
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0.0, 2.3, 0.0)
		tag.font_size = 64
		tag.pixel_size = 0.008
		tag.outline_size = 12
		n.add_child(tag)
		n.set_physics_process(false)
		_pool.append(n)
	var r: CharacterBody3D = _pool[others.size()]
	var grudge: int = ride.career.grudge(rival.id)
	var tag: Label3D = r.get_node("Tag")
	tag.text = rival.name
	tag.modulate = Color(1.0, 0.45, 0.35) if grudge > 0 else Color.WHITE
	r.visible = seen
	_place(r, 0.0, off)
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
			"t": 0.0, "still": 0.0, "done": false, "finish": INF, "touched": -INF})


## The others' progress: in at the finish, out of the heat after OUT_S standing still or past
## the course's time limit (Course.time_limit()), and back on the line, as the rider is, after straying off it.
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
			_place(r, back, 0.0)
			o.bot.s = o.bot.course.locate(r.global_position).s
			o.s = back


## Rival o is in, or out: off the course, as courses end in front of buildings it would meet at racing speed.
func _take_off(o: Dictionary) -> void:
	o.done = true
	o.rider.driver = null
	o.rider.set_physics_process(false)
	o.rider.visible = false


## The rider and rival o, if they touch: whichever goes into the other faster knocks it down, and a rival you
## knock down holds it against you from the next stage on (Rivals.touch()).
func _touch(o: Dictionary) -> void:
	var rider: CharacterBody3D = ride.rider
	if ride.clock - o.touched < Rivals.KNOCK_AGAIN_S:
		return
	var who: String = Rivals.touch(rider, o.rider, o.bot.grudge)  # what it started with: a knock counts from the next stage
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
	for o in ride.others:
		if not o.done:
			return false
	return true


## A heat the others have all finished: the rider is last, wherever it is.
func out() -> bool:
	return _riding == "heat" and _all_others_in()


## The heat's riders in order: in at the finish by time, then the rest by how far along they are.
func _heat_order() -> Array:
	var rows := [{"id": Events.PLAYER, "finish": ride.player_finish, "s": ride.s}]
	for o in ride.others:
		rows.append({"id": o.id, "finish": o.finish, "s": o.s})
	rows.sort_custom(func(a, b): return a.finish < b.finish or a.finish == b.finish and a.s > b.s)
	return rows.map(func(r): return r.id)


## The heat's places under the speed, in a heat or a race; nothing otherwise.
func _update_positions(h) -> void:
	if not _riding in ["heat", "race"] or ride.active_event.is_empty():
		h.positions.text = ""
		return
	var lines := []
	var order := _heat_order()
	for i in order.size():
		var id: String = order[i]
		var t: float = ride.player_finish if id == Events.PLAYER else _other(id).finish
		lines.append("%d  %s%s" % [i + 1, "You" if id == Events.PLAYER else _other(id).name, "  %s" % Hud.time(t) if t < INF else ""])
	h.positions.text = "\n".join(PackedStringArray(lines))


func _other(id: String) -> Dictionary:
	for o in ride.others:
		if o.id == id:
			return o
	return {}


## The line's HUD, with the heat's places.
func hud(h) -> void:
	h.run_line("%s: %s" % [ride.active_event.name, stage_name()])
	h.progress_line()
	h.ghost_gap()
	_update_positions(h)
	h.update_trick()


func stage_name() -> String:
	match ride.stage:
		"qualification":
			return "qualification"
		"heat":
			return heat.get("name", "heat").to_lower()
		"race":
			return "%d rivals" % ride.others.size()
	return ""


## A cross races: its qualification and heats spend the meter, as SSX Tricky's Race does.
func score_mode() -> String:
	return "race" if ride.active_event.format == "cross" else ""


## The rider is in; the others still riding hold the result.
func waits() -> bool:
	if _all_others_in():
		return false
	ride.hud.middle.text = "%s\n%s" % [Hud.time(ride.player_finish) if ride.player_finish < INF else "Out", "the others are still riding"]
	return true


func result() -> bool:
	match ride.stage:
		"qualification":
			return _qualified()
		"heat":
			return _heat_ridden()
		"race":
			return _race_ridden()
	return false


## The pause's Restart: the stage again.
func restart() -> void:
	ride.start_stage()


## The field seeded by the qualification: each rider's own time. The heats come next: the event goes on.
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


## Keeps a qualification time if it is the best of its category, by what this stage used.
func _keep_qualification(t: float) -> void:
	ride.career.keep(ride.active_event.id, "qualification_s", t, false, ride.scoring.assists())


## The heat into the bracket, the other heats of the round decided, and the next round drawn. A
## rider who is out sees the rest of the bracket decided without them. Returns whether the bracket is over.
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


## A race's finish order, SSX's way: the places as they crossed the line, the rest by how far they got. Medals
## go by place, and the best place and time are kept. A race is one stage: it is over.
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


## The ground strip freed, and the bracket and the heat let go (end_event() cleared them on every end; only this file's
## events set them).
func end() -> void:
	if _ground:
		_ground.queue_free()
		_ground = null
	_riding = ""
	bracket = null
	heat = {}
