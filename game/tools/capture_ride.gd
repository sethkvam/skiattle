# Renders what capture.gd and capture_resorts.gd can't, since each needs a ride set up:
#   rail      a grind down the longest rail S2 names (OSM 51480299 and 48786854), from beside it, and the bar alone
#   slalom    the Legendary Banked Slalom's banks and gates (K3) with no rider, then ridden on the board
#             by the autopilot, from the chase camera with the HUD
#   survival  West Seattle's zombie survival (Z1) under the autopilot, from the chase camera with the HUD,
#             and the frame times over the run with how many zombies were alive
#   pause     the pause panel, the controls page and the question an event asks (P1)
#   race      a clean run on the autopilot and an assisted one, so a run has both bests (S4), the HUD with a spot just
#             found (Q1), the ghost of the first (X1), a race against the three rivals, its result, and then the run
#             picker with all of that on it, in Free mode and then in Career, its closed riders and buses (Q2)
#   map       a gate's banner and the free-ride's map, here and at Baker, and the map to pick on (R2); at Stevens Pass
#             (U8) the ride's compass, the map's find box typing "Hog", Hogsback Express found, the whole map, and the
#             compass pointing the way to the lift
#   heli      a flight from the pick to the drop and the landing (R3)
#   web       swings from test_web.gd's sites, from the chase camera and from beside (W1)
#   library   the doors from the street, the inside from a camera, then the found run ridden, with the elevator (E1)
#   suzzallo  the portals from Red Square, the Reading Room, the stair and the chute from a camera, then the found run
#             ridden (E2)
#   underground  First Avenue's sidewalk with its openings shut and open, the street over the passage from the air, the
#             old sidewalk and its storefronts from a camera, then the found run ridden (E4)
#   needle    the Space Needle's up car at the foot of the core with its door shut and open, the top house from across
#             Seattle Center with its deck's band cut, the deck and its view from a camera, then the found run ridden,
#             up and down the elevators (E5)
#   skins     the change-over and the walk uphill, on skis and on a splitboard (D2)
#   walk      on foot on a street, up the Blaine Street Stairs and up Smith Tower's facade, the plank on the back (C1)
# Its pictures need a real display, as tools/capture.gd's:
#   <godot> --path game --script res://tools/capture_ride.gd [-- <views>]
# Headless it draws nothing, but rides each view and places each camera as it would, so its checks and the eyes the
# views from beside pick (_beside(), task W2) can be read without one, for example:
#   <godot> --headless --fixed-fps 60 --path game --script res://tools/capture_ride.gd -- race web skins walk
# A view from beside stops the game while it finds its eye and is drawn, so the frame it checks is the one it saves at any
# frame rate, and it is framed as below, with the whole figure and the web it hangs from in view.
# The suzzallo and underground views are framed (task G16, _framed()): each tries its eyes in turn and is shot from the
# first whose frame shows what it names with nothing in the way, and a view of the ride waits a few metres for one. The
# run prints each view's check, and the frame's map for one that isn't clear, which is not saved; ride_report.json's
# "views" says what each named, from where, and why any try before it wasn't clear.
# Writes res://captures/ride_*.png and res://captures/ride_report.json. SKIATTLE_PRESET picks the preset
# for one run, as for any tool. It drives the game's own code and changes nothing in it; the best times,
# the rider and the career it writes go to a scratch folder (tools/scratch.gd), never the player's. Exits 1 if a
# ride doesn't reach what it was to show.
extends SceneTree

const Rider = preload("res://scripts/rider.gd")
const Bests = preload("res://scripts/bests.gd")
const Heli = preload("res://scripts/heli.gd")
const Secrets = preload("res://scripts/secrets.gd")
const Walker = preload("res://scripts/walker.gd")
const Scratch = preload("res://tools/scratch.gd")

const OUT := "res://captures/"
const SETTLE_FRAMES := 60  # Terrain3D LODs, shadows and visibility ranges settle
const RAIL_OSM := 51480299  # tasks/S2: 52 m, with OSM 48786854
const DROP_V := 8.0        # as test_grinds.gd
const OVER_M := 0.02
const SLALOM := "legendary_banked_slalom"
const SLALOM_SHOT_GATES := [2, 8, 14, 20]
const SURVIVAL := "west_seattle_survival"
const SURVIVAL_SHOTS_S := [15.0, 45.0, 90.0, 150.0]
const SURVIVAL_LIMIT_S := 200.0
const RIDE_LIMIT_S := 150.0
const VIEWS := ["rail", "slalom", "survival", "pause", "race", "heli", "web", "library", "suzzallo", "underground", "needle", "skins",
		"walk", "map"]
const RUN := "First Hill to Smith Tower"
const RACE := "race_first_hill"
const RACE_SHOTS_S := [2.0, 5.0, 10.0, 20.0, 40.0]
const RACE_DELAY_S := 1.0   # s the rider waits at the start, so that the ghost and the rivals are ahead of it to see
const HELI_SHOTS := [0.1, 0.25, 0.4, 0.6, 0.8, 0.95]  # of the flight's time
## test_web.gd's first two sites: run, metres along it, m/s, degrees off the line.
const WEB_SITES := [["First Hill to Smith Tower", 10.0, 24.0, 0.0], ["Pike Street to the piers", 250.0, 24.0, -30.0]]
const WEB_SHOTS_S := [0.2, 0.6, 1.2, 2.0, 3.0, 4.0]
## s into each site's swing that it is also seen from beside, or skipped if no web holds the rider then. From 1.8 s on the
## second's rider is level with its anchor or over it, the web pointing away from these eyes, and at 3.3 s it hits a wall.
const WEB_BESIDE_S := [[1.2, 3.0], [1.2, 1.6]]
const WEB_LET_GO_S := 4.5
const LIBRARY_RIDE_SHOTS := [30.0, 120.0, 300.0, 500.0, 700.0, 860.0]  # m along the found run, under the game's own ride
const SUZZALLO_RIDE_SHOTS := [10.0, 60.0, 100.0, 150.0, 200.0, 240.0, 255.0]  # m along Suzzallo's run, the same
const UNDERGROUND_RIDE_SHOTS := [20.0, 38.0, 60.0, 90.0, 120.0, 145.0, 155.0]  # m along the Underground's run, the same
## m along the Needle's run, the same: on the snow, in the up car, out on the deck, round it, in the down car, out below.
## The run stands still along itself while a car carries the rider, so 7 and 136 m come in the cars.
const NEEDLE_RIDE_SHOTS := [3.0, 7.0, 15.0, 45.0, 85.0, 125.0, 136.0, 148.0]
const NEEDLE_RIDE_LIMIT_S := 200.0  # its run takes 110 s, 82 s of them in the cars
## m higher than asked that a view from beside tries, each on both sides and swung round by each of SWING_DEG, when its
## frame isn't clear (task W2): the first frames from beside a swing had a trunk filling them.
const BESIDE_RISE_M := [0.0, 1.5, 3.0, 6.0]
## m of the web from the hand that a view from beside a swing shows: its frame reaches 2.9 m over the chest, 9 m away.
const WEB_SEEN_M := 2.0
## m round a view's eye with nothing in it: its near plane (0.05 m away) reaches 0.06 m from it at 60° across a 16:9
## frame, so this leaves room.
const EYE_CLEAR_M := 0.15
const STREET_A := Vector3(-64.0, 0.0, 5738.0)  # South Michigan Street, test_free_ride.gd's flat street
const STREET_B := Vector3(742.0, 0.0, 5415.0)
const BLAINE := "East Blaine Street"

## The frame check (task G16, _framed()): rays across a view's frame at the display's 16:9, 32 x 18 so that a banner's
## post (0.24 m across) 2 m off spans a column even across the chase camera's widest frame (84° high, 116° across).
const FRAME_COLS := 32
const FRAME_ROWS := 18
const FRAME_ASPECT := 16.0 / 9.0
## m short of what a view names that a ray to it may meet something: a door's pane stands in its wall.
const SEEN_SLACK_M := 0.5
## The most of a frame's middle half (its width and height), and of all of it, that what is in the way may fill. The
## frames found wanting on 2026-12-06 had a roof over 75 % of the middle (the Underground from the air) and a banner's
## post down 18 % of it (Suzzallo's run at 240 m), which a metre on still filled 13 % of the frame from its side.
const WAY_MIDDLE := 0.1
const WAY_FRAME := 0.1
## Of the way to what a view names, how near a thing is in its way: half for a view down a hall or a street, whose walls
## are part of it, and all of it for a view from beside a rider, with nothing to show before it.
const WAY_NEAR := 0.5
const WAY_NEAR_BESIDE := 1.0
const CHEST_M := 0.9       # m over the rider's soles that a view of it names, as _beside()'s
const TREE_REACH_M := 60.0  # m from a tree's origin its crown may reach: the tallest conifers stand 54 m, 28 m across
const BARE := "a bare tree"  # what _drawn_near() calls a deciduous one
const CROWN_BANDS := 20
const CROWN_STEPS := 24
## The other eyes a view of a door or a street tries (_round()): swung round it, then higher.
const SWING_DEG := [0.0, 20.0, -20.0, 40.0, -40.0]
const RISE_M := [0.0, 3.0, 8.0]
## m along the line that a view along it moves its eye when the first isn't clear (_along()).
const LINE_SHIFT_M := [0.0, -2.0, 2.0, -4.0, 4.0]
## m past its mark that a view of the ride waits for a clear frame, short of the next view's mark.
const RIDE_VIEW_WAIT_M := 15.0
## m from the street over the Underground that its view from the air stands, and the angles down it tries (_over_street()).
const AIR_M := 80.0
const AIR_UP_DEG := [60.0, 75.0, 85.0]

var _ok := true
var _report := {}
var _city_ride: Node = null  # the map the views after survival share
var _crowns := {}  # tree Mesh -> its _crown()


class Balancer:
	func drive(r, _delta: float) -> void:
		r.steer = r.balance_steer() if r.grinding else 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Scratch.saves()
	var todo := OS.get_cmdline_user_args()
	if todo.is_empty():
		todo = PackedStringArray(VIEWS)
	for view in todo:
		if not view in VIEWS:
			push_error("capture_ride: no view '%s'; the views are %s" % [view, ", ".join(PackedStringArray(VIEWS))])
			quit(1)
			return
	DirAccess.make_dir_recursive_absolute(OUT)
	FileAccess.open(OUT + ".gdignore", FileAccess.WRITE).close()  # screenshots are not game assets
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "rail" in todo:
		await _rail()
	if "slalom" in todo:
		await _slalom()
	if "survival" in todo:
		await _survival()
	if "pause" in todo:
		await _pause()
	if "race" in todo:
		await _race()
	if "heli" in todo:
		await _heli()
	if "web" in todo:
		await _web()
	if "library" in todo:
		await _library()
	if "suzzallo" in todo:
		await _suzzallo()
	if "underground" in todo:
		await _underground()
	if "needle" in todo:
		await _needle()
	if "skins" in todo:
		await _skins()
	if "walk" in todo:
		await _walk()
	if "map" in todo:  # last: it ends at Stevens Pass
		await _map()
	var views: Dictionary = _report.get("views", {})
	var unclear := views.keys().filter(func(k): return not views[k].clear)
	if not views.is_empty():
		print("capture_ride: %d views framed, %d clear%s" % [views.size(), views.size() - unclear.size(),
				"" if unclear.is_empty() else "; not clear, so not saved: %s" % ", ".join(PackedStringArray(unclear))])
	var f := FileAccess.open(OUT + "ride_report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_report, " "))
	f.close()
	print("capture_ride: %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)


func _rail() -> void:
	var scene: Node3D = load("res://seattle.tscn").instantiate()
	var ride := scene.get_node_or_null("Ride")
	if ride:
		scene.remove_child(ride)
		ride.free()
	get_root().add_child(scene)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var cam: Camera3D = _camera(scene, terrain)
	var node: Node = null
	for n: Node in get_nodes_in_group("rail"):
		if n.has_meta("placed") and float(RAIL_OSM) in Array(n.get_meta("osm_ids", [])).map(func(v): return float(v)):
			node = n
	if not _check("the rail of OSM %d is in the scene" % RAIL_OSM, node != null):
		scene.queue_free()
		return
	var rail_id: int = node.get_meta("spot_id")
	var line := _longest(node)
	if line[0].y < line[line.size() - 1].y:
		line.reverse()
	var mid := line[line.size() / 2]
	var along := (line[line.size() - 1] - line[0]).normalized()
	var side := Vector3(-along.z, 0.0, along.x).normalized()
	await _terrain_ready(terrain, line[0])

	_look(cam, _over(terrain, mid + side * 12.0, mid.y, 3.0), mid, 70.0)
	await _settle()
	await _shoot("ride_rail_side.png")
	_look(cam, _over(terrain, line[0] - along * 6.0, line[0].y, 1.6), mid, 60.0)
	await _settle()
	await _shoot("ride_rail_along.png")

	# A grind, as test_grinds.gd drops it: on the bar, along it, balancing.
	var rider := Rider.new()
	rider.position = Vector3(0.0, 2000.0, 0.0)
	scene.add_child(rider)
	var d := (line[1] - line[0]).normalized()
	var flat := Vector3(d.x, 0.0, d.z).normalized()
	var start := line[0] + d * minf(0.5, line[0].distance_to(line[1]) / 2.0)
	rider.place(start + Vector3.UP * 20.0, flat)
	rider.velocity = Vector3.ZERO
	for i in 30:  # Terrain3D builds its collision round the camera over a few frames
		rider.global_position = start + Vector3.UP * 20.0
		rider.velocity = Vector3.ZERO
		_look(cam, start + side * 5.0 + Vector3.UP * 1.5, start, 60.0)
		await physics_frame
	rider.driver = Balancer.new()
	rider.place(start + Vector3.UP * OVER_M, flat)
	rider.velocity = flat * DROP_V * sqrt(1.0 - d.y * d.y) + Vector3.UP * d.y * DROP_V
	var total := _length(line)
	var shots := [0.1, 0.5, 0.9]
	var shot := 0
	var locked := false
	var t := 0.0
	while t < total / 3.0 + 30.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		var at: Vector3 = rider.global_position + Vector3.UP * 0.9
		_look(cam, _over(terrain, at + side * 5.0, at.y, 1.0), at, 60.0)
		locked = locked or rider.grinding
		if shot < shots.size() and locked and at.distance_to(start) >= shots[shot] * total:
			await _shoot("ride_rail_grind_%d.png" % roundi(shots[shot] * 100.0))
			shot += 1
		if not rider.grinds.is_empty():
			break
	var g: Dictionary = rider.grinds[0] if not rider.grinds.is_empty() else {}
	_report["rail"] = {"id": rail_id, "osm_ids": Array(node.get_meta("osm_ids")), "length_m": total, "shots": shot, "grind": g}
	_check("rail %d locks, and all %d views of the grind are taken (%s)" % [rail_id, shots.size(), g], locked and shot == shots.size())
	scene.queue_free()
	await process_frame


func _slalom() -> void:
	var loaded := await _ride_scene("res://resorts/baker/baker.tscn", SLALOM)
	if loaded.is_empty():
		return
	var scene: Node3D = loaded.scene
	var ride: Node = loaded.ride
	var e: Dictionary = loaded.event
	ride.start_event(e, "")
	ride.count = 1e6  # hold the count: nothing moves while the course is looked at
	var c = ride.course_named(e.course)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	await _terrain_ready(terrain, c.points[0])
	var cam := _camera(scene, terrain)
	ride.hud.visible = false

	var mid_s: float = c.length / 2.0
	var mid: Vector3 = c.point_at(mid_s)
	var out: Vector3 = c.direction_at(mid_s).cross(Vector3.UP).normalized()
	_look(cam, mid + out * c.length * 0.45 + Vector3.UP * c.length * 0.45, mid, 60.0)
	await _settle()
	await _shoot("ride_slalom_overview.png")
	for i in [5, 11, 17]:
		var s: float = c.gates[i]
		var at: Vector3 = c.point_at(s)
		var dir: Vector3 = c.direction_at(s)
		_look(cam, _over(terrain, at + dir.cross(Vector3.UP).normalized() * 18.0, at.y, 6.0), at, 60.0)
		await _settle()
		await _shoot("ride_slalom_gate_%02d_side.png" % (i + 1))
		var back: Vector3 = c.point_at(maxf(s - 25.0, 0.0))
		_look(cam, _over(terrain, back, back.y, 3.0), c.point_at(minf(s + 15.0, c.length)), 70.0)
		await _settle()
		await _shoot("ride_slalom_gate_%02d_along.png" % (i + 1))

	ride.hud.visible = true
	ride.chase.make_current()
	terrain.set_camera(ride.chase)
	ride.count = 0.05
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	var shot := 0
	var t := 0.0
	while ride.state != ride.State.DONE and t < RIDE_LIMIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if shot < SLALOM_SHOT_GATES.size() and ride.next_gate >= SLALOM_SHOT_GATES[shot]:
			await _shoot("ride_slalom_ride_gate_%02d.png" % SLALOM_SHOT_GATES[shot])
			shot += 1
	await _shoot("ride_slalom_ride_end.png")
	_report["slalom"] = {"gates": c.gates.size(), "length_m": c.length, "time_s": ride.player_finish if ride.state == ride.State.DONE else null,
			"missed": ride.missed, "rider": ride.profile.kind, "ride_shots": shot}
	_check("the slalom is ridden with %d views on the way (%s)" % [SLALOM_SHOT_GATES.size(), _report["slalom"]],
			ride.state == ride.State.DONE and shot == SLALOM_SHOT_GATES.size())
	ride.show_menu()
	scene.queue_free()
	await process_frame


func _survival() -> void:
	var loaded := await _ride_scene("res://seattle.tscn", SURVIVAL)
	if loaded.is_empty():
		return
	var scene: Node3D = loaded.scene
	var ride: Node = loaded.ride
	ride.survival_instant = true  # a level-up's choice would wait for a key
	ride.start_event(loaded.event)
	while ride.state == ride.State.COUNT:
		await physics_frame
	ride.toggle_autopilot()
	var frames := PackedFloat64Array()
	var most := 0
	var shot := 0
	var clock := 0.0
	var last := Time.get_ticks_usec()
	var alive := {}  # alive at the shot, to read beside it
	while clock < SURVIVAL_LIMIT_S and ride.survival != null and ride.survival.health > 0.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		clock += ms / 1000.0
		if clock > 2.0:  # the first frames compile pipelines
			frames.append(ms)
		most = maxi(most, ride.survival.n)
		if shot < SURVIVAL_SHOTS_S.size() and clock >= SURVIVAL_SHOTS_S[shot]:
			alive["%.0f" % SURVIVAL_SHOTS_S[shot]] = ride.survival.n
			await _shoot("ride_survival_%03ds.png" % roundi(SURVIVAL_SHOTS_S[shot]))
			last = Time.get_ticks_usec()  # the save isn't the game's frame
			shot += 1
	await _shoot("ride_survival_end.png")
	frames.sort()
	var pct := func(p: float) -> float: return frames[int(p * (frames.size() - 1))] if not frames.is_empty() else 0.0
	_report["survival"] = {"seconds": clock, "alive_at_most": most, "alive_at_shot": alive, "frames": frames.size(),
			"frame_ms_p50": pct.call(0.5), "frame_ms_p95": pct.call(0.95), "frame_ms_p99": pct.call(0.99), "shots": shot}
	print("survival: %s" % _report["survival"])
	_check("the survival rides on with %d alive at most" % most, shot > 0)
	ride.show_menu()
	scene.queue_free()
	await process_frame


## The pause over a timed run, the controls page, and the question an event asks before it is forfeited.
func _pause() -> void:
	var ride: Node = await _city()
	ride.start_run(ride.course_named(RUN))
	await _until_riding(ride)
	ride.toggle_autopilot()
	await _seconds(3.0)
	ride.pause.open()
	await _frames(10)
	await _shoot("ride_pause.png")
	ride.pause.panel._pressed_controls()
	await _frames(10)
	await _shoot("ride_controls.png")
	var page: Control = ride.hud.find_child("ControlsPage", true, false)
	_check("the controls page opened", page != null and page.visible)
	if page:
		var scroll: ScrollContainer = page.find_children("*", "ScrollContainer", true, false)[0]
		_report["controls"] = {"page_px": page.size, "list_px": scroll.size, "rows_px": scroll.get_child(0).size, "screen_px": get_root().get_visible_rect().size}
		print("controls: %s" % _report["controls"])
		scroll.scroll_vertical = int(scroll.get_child(0).size.y)  # the rows past the fold, and the trick keys under them
		await _frames(10)
		await _shoot("ride_controls_end.png")
		page.close()
	await _frames(5)
	ride.pause.panel.close()
	await _frames(5)
	ride.show_menu()
	await _frames(5)
	await _shoot("ride_picker_fresh.png")
	var list: ScrollContainer = ride.picker.menu_list.get_parent().get_parent()
	list.scroll_vertical = int(ride.picker.menu_list.position.y)
	await _frames(10)
	await _shoot("ride_picker_fresh_runs.png")
	list.scroll_vertical = 0
	var open_settings: Button = ride.picker.find_child("SettingsButton", true, false)
	var screens: Array = ride.hud.get_children().filter(func(n): return n.get("_preset") != null)
	if open_settings and not screens.is_empty():
		open_settings.pressed.emit()
		await _frames(10)
		await _shoot("ride_settings.png")
		_report["settings"] = {"px": screens[0].size, "screen_px": get_root().get_visible_rect().size}
		screens[0]._back.pressed.emit()
		await _frames(5)
	ride.start_event(_event(ride, RACE))
	await _until_riding(ride)
	ride.pause.open()
	await _frames(5)
	ride.pause.panel._pressed_back()
	await _frames(10)
	await _shoot("ride_pause_ask.png")
	ride.pause.panel.close()
	await _frames(5)
	ride.show_menu()
	await _frames(5)


## A clean run and its ghost, an assisted run, the ghost seen, a race, its result, and the picker with all of that on it.
func _race() -> void:
	var ride: Node = await _city()
	var c = ride.course_named(RUN)
	ride.start_run(c)
	await _frames(30)
	await _shoot("ride_timed_count.png")
	await _until_riding(ride)
	ride.toggle_autopilot()
	var t := 0.0
	var shot_hud := false
	while ride.state == ride.State.RIDE and t < RIDE_LIMIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if t > 20.0 and not shot_hud:
			shot_hud = true
			await _shoot("ride_hud_timed.png")
	await _frames(30)
	await _shoot("ride_timed_result.png")
	var key: String = ride.timed_ride.best_key(c)
	var clean: Variant = Bests.read(ride.best, key, Bests.CLEAN)
	_check("the clean run keeps a best (%s)" % clean, clean != null)
	ride.show_menu()
	await _frames(5)

	# The same with the meter full and the key held: an assisted best beside the clean one.
	ride.start_run(c)
	await _until_riding(ride)
	ride.scoring.boost.level = 1.0
	Input.action_press("ride_boost")
	ride.toggle_autopilot()
	await _seconds(2.0)
	await _shoot("ride_hud_boost.png")
	t = 2.0
	while ride.state == ride.State.RIDE and t < RIDE_LIMIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	Input.action_release("ride_boost")
	await _frames(30)
	await _shoot("ride_timed_result_assisted.png")
	var assisted: Variant = Bests.read(ride.best, key, Bests.ASSISTED)
	_check("the assisted run keeps a best of its own (%s)" % assisted, assisted != null)
	ride.show_menu()
	await _frames(5)

	# The ghost of the clean run, from behind and from beside, the rider waiting for it to get ahead.
	ride.start_run(c)
	await _until_riding(ride)
	await _seconds(RACE_DELAY_S)
	ride.toggle_autopilot()
	await _seconds(2.0)
	await _shoot("ride_ghost_chase.png")
	var ghost: Variant = ride.ghosts.figure
	_check("the run's ghost is out", ghost != null)
	if ghost:
		_report["ghost"] = {"apart_m": ride.rider.global_position.distance_to(ghost.global_position)}
		await _beside(ride, ghost, "ride_ghost_beside.png", 3.5, 0.4)
	await _seconds(6.0)
	await _shoot("ride_ghost_chase_8s.png")
	# A find, by the book's own call: no run's line here passes a spot within its 3 m. Its line on the HUD, and the picker's counts.
	var finds: Array = ride.spot_book.near(ride.courses[1])
	if _check("a spot near the next run to find", not finds.is_empty()):
		ride.spot_book._find(finds[0], "pass")
		await _frames(5)
		await _shoot("ride_hud_spot_found.png")
	ride.show_menu()
	await _frames(5)

	# A race. Whether the run's ghost comes out in it is a finding either way.
	ride.start_event(_event(ride, RACE))
	await _frames(30)
	await _shoot("ride_race_count.png")
	await _until_riding(ride)
	await _seconds(RACE_DELAY_S)
	ride.toggle_autopilot()
	var ghost_out: bool = ride.ghosts.figure != null
	t = 0.0
	var shot := 0
	var frames := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	while ride.result_state != ride.Result.OVER and t < RIDE_LIMIT_S:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		# Headless runs faster than the clock, so there the views go by the game's own time (--fixed-fps).
		t += get_root().get_process_delta_time() if DisplayServer.get_name() == "headless" else ms / 1000.0
		if t > 2.0:
			frames.append(ms)
		if shot < RACE_SHOTS_S.size() and t >= RACE_SHOTS_S[shot]:
			await _shoot("ride_race_%02ds.png" % roundi(RACE_SHOTS_S[shot]))
			last = Time.get_ticks_usec()
			shot += 1
	await _frames(30)
	await _shoot("ride_race_result.png")
	frames.sort()
	var finishes := {}
	for o in ride.others:
		finishes[o.name] = o.finish
	_report["race"] = {"ghost_out": ghost_out, "rider_s": ride.player_finish, "rivals_s": finishes, "shots": shot,
			"frame_ms_p50": frames[int(0.5 * (frames.size() - 1))] if not frames.is_empty() else 0.0,
			"frame_ms_p99": frames[int(0.99 * (frames.size() - 1))] if not frames.is_empty() else 0.0}
	print("race: %s" % _report["race"])
	_check("the race is ridden with its views", shot == RACE_SHOTS_S.size() and ride.result_state == ride.Result.OVER)
	ride.show_menu()
	await _frames(10)
	await _shoot("ride_picker_events.png")
	var scroll: ScrollContainer = ride.picker.menu_list.get_parent().get_parent()
	scroll.scroll_vertical = int(ride.picker.menu_list.position.y)
	await _frames(10)
	await _shoot("ride_picker_runs.png")
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)  # the last rows: the buses, their routes wrapped (U2)
	await _frames(10)
	await _shoot("ride_picker_buses.png")
	var row: Button = ride.picker.menu_list.get_child(0).get_child(0)
	_report["picker"] = {"row": row.text, "row_px": row.size, "spots": ride.spot_book.count(), "list_px": scroll.size,
			"text_px": row.get_theme_font("font").get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size"))}
	print("picker: %s" % _report["picker"])
	_check("the first run's row carries both bests (%s)" % row.text, row.text.contains("clean best") and row.text.contains("assisted best"))
	scroll.scroll_vertical = 0
	ride.set_career_mode(true)  # the same picker in Career (Q2): the switch, the riders still closed, the buses greyed with their goals
	await _frames(10)
	await _shoot("ride_picker_career.png")
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await _frames(10)
	await _shoot("ride_picker_career_buses.png")
	scroll.scroll_vertical = 0
	ride.set_career_mode(false)


## A gate's banner, the map over the ride here and at Baker, and the map to pick on; then Stevens Pass's (task U8).
func _map() -> void:
	var ride: Node = await _city()
	var places = ride.free_ride_mode.free_places()
	var gates: Array = places.marks.filter(func(m): return m.kind == "gate")
	_report["map"] = {"marks": places.marks.size(), "gates": gates.size()}
	if not gates.is_empty():
		var g: Dictionary = gates[0]
		ride.free_ride_mode.start_free_ride(g.pos - g.dir * 25.0, g.dir)
		await _until_riding(ride)
		await _seconds(1.0)
		await _shoot("ride_gate_banner.png")
		ride.show_menu()
		await _frames(5)
	ride.free_ride_mode.start_free_ride()
	await _until_riding(ride)
	await _seconds(1.0)
	await _shoot("ride_free_ride.png")
	await _shoot_map(ride, "ride_map.png")
	ride.heli_open = true
	ride.free_ride_mode.phone_heli()
	await _frames(10)
	await _shoot("ride_map_pick.png")
	ride.free_ride_mode.map_overlay().cancel_pick()
	await _frames(5)
	ride.show_menu()
	await _frames(5)
	_city_ride = null
	change_scene_to_file("res://resorts/baker/baker.tscn")
	await _frames(30)
	var baker: Node = current_scene.get_node("Ride")
	while baker.courses.is_empty():
		await process_frame
	baker.free_ride_mode.start_free_ride()
	await _until_riding(baker)
	await _seconds(1.0)
	await _shoot_map(baker, "ride_map_baker.png")
	baker.show_menu()
	await _frames(5)
	# Stevens Pass (task U8): its map, the find box typing "Hog", Hogsback Express found, the whole map, and the HUD's
	# compass pointing the way to the lift.
	change_scene_to_file("res://resorts/stevens/stevens.tscn")
	await _frames(30)
	var stevens: Node = current_scene.get_node("Ride")
	while stevens.courses.is_empty():
		await process_frame
	stevens.free_ride_mode.start_free_ride()
	await _until_riding(stevens)
	await _seconds(1.0)
	await _shoot("ride_compass_stevens.png")
	var o = stevens.free_ride_mode.map_overlay()
	o.show_map(true)
	o.open_find()
	o._find_box.text = "Hog"
	o._on_find_text("Hog")
	await _frames(20)
	await _shoot("ride_map_stevens_find.png")
	o.choose(o.finds[0] if not o.finds.is_empty() else {})
	_report["map"]["stevens_find"] = o.target.get("name", "")
	_check("\"Hog\" on Stevens Pass's map finds %s" % o.target.get("name", "nothing"), o.target.get("name", "") == "Hogsback Express")
	await _frames(20)
	await _shoot("ride_map_stevens.png")
	o.show_whole(true)
	await _frames(20)
	await _shoot("ride_map_stevens_whole.png")
	o.show_whole(false)
	o.show_map(false)
	await _seconds(1.0)
	await _shoot("ride_compass_stevens_hogsback.png")
	stevens.show_menu()
	await _frames(5)


func _shoot_map(ride: Node, file: String) -> void:
	ride.free_ride_mode.map_overlay().show_map(true)
	await _frames(20)
	await _shoot(file)
	ride.free_ride_mode.map_overlay().show_map(false)
	await _frames(5)


## A flight from one run's start to the farthest, from the pick to the landing.
func _heli() -> void:
	var ride: Node = await _city()
	var runs: Array = ride.free_ride_mode.free_places().marks.filter(func(m): return m.kind == "run")
	ride.heli_open = true
	ride.free_ride_mode.start_free_ride(runs[0].pos, runs[0].dir)
	await _until_riding(ride)
	await _seconds(1.0)
	ride.rider.driver = null
	var at: Vector3 = ride.rider.global_position
	var far: Dictionary = runs[0]
	for m: Dictionary in runs:
		if Vector2(m.pos.x, m.pos.z).distance_to(Vector2(at.x, at.z)) > Vector2(far.pos.x, far.pos.z).distance_to(Vector2(at.x, at.z)):
			far = m
	ride.free_ride_mode.phone_heli()
	await process_frame
	var o = ride.free_ride_mode.map_overlay()
	o.pick_at(o.to_px(far.pos))
	while ride.heli != null and not ride.heli.flying():
		await physics_frame
	if not _check("a heli answers for %s" % far.name, ride.heli != null):
		ride.show_menu()
		return
	var f = ride.heli
	var due: float = Heli.PICKUP_S + f._cruise_s + Heli.HOVER_S
	var before: int = ride.free_ride_mode.heli_drops.size()
	var t := 0.0
	var shot := 0
	while ride.free_ride_mode.heli_drops.size() == before and ride.heli != null:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if shot < HELI_SHOTS.size() and t >= HELI_SHOTS[shot] * due:
			await _shoot("ride_heli_%02d_%s.png" % [roundi(HELI_SHOTS[shot] * 100.0), Heli.phase_name(f.phase)])
			shot += 1
	await _frames(5)
	await _shoot("ride_heli_drop.png")
	await _seconds(2.5)
	await _shoot("ride_heli_landed.png")
	var drops: Array = ride.free_ride_mode.heli_drops
	_report["heli"] = {"to": far.name, "due_s": due, "flew_s": t, "shots": shot, "drop": str(drops[-1]) if not drops.is_empty() else ""}
	_check("the whole flight is taken, %d views in %.1f s" % [shot, t], shot == HELI_SHOTS.size() and drops.size() > before)
	ride.show_menu()
	await _frames(5)


## Web swings from test_web.gd's sites, on the keys.
func _web() -> void:
	var ride: Node = await _city()
	var results := []
	for i in WEB_SITES.size():
		var site: Array = WEB_SITES[i]
		var c = ride.course_named(site[0])
		ride.start_run(c)
		await _until_riding(ride)
		var r: CharacterBody3D = ride.rider
		ride.respawn(site[1])
		var along: Vector3 = c.direction_at(site[1])
		r.heading = Vector3(along.x, 0.0, along.z).normalized().rotated(Vector3.UP, deg_to_rad(site[3]))
		await _seconds(1.5)  # the terrain's collision round the camera, and the rider on the snow
		r.velocity = r.heading * site[2]
		Input.action_press("ride_web")
		var t := 0.0
		var shot := 0
		var held := 0.0
		var what := ""
		var most := 0.0
		var beside: Array = WEB_BESIDE_S[i].duplicate()
		while t < WEB_LET_GO_S and not r.fallen:
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			if r.rope != null:
				held += 1.0 / Engine.physics_ticks_per_second
				what = String(r.rope.what)
				most = maxf(most, r.global_position.y - ride.terrain.data.get_height(r.global_position))
			if shot < WEB_SHOTS_S.size() and t >= WEB_SHOTS_S[shot]:
				await _shoot("ride_web_%d_%.1fs.png" % [i, WEB_SHOTS_S[shot]])
				shot += 1
			if not beside.is_empty() and t >= beside[0]:
				var file := "ride_web_%d_%.1fs_beside.png" % [i, beside.pop_front()]
				if r.rope != null:
					await _beside(ride, r, file, 9.0, 1.0, 60.0)
				else:
					_skip_view(file, "no web holds the rider then")
		for s: float in beside:
			_skip_view("ride_web_%d_%.1fs_beside.png" % [i, s], "the swing was over at %.1f s" % t)
		Input.action_release("ride_web")
		await _seconds(1.0)
		await _shoot("ride_web_%d_let_go.png" % i)
		await _seconds(1.5)
		await _shoot("ride_web_%d_after.png" % i)
		results.append({"site": site, "held_s": held, "on": what, "highest_m": most, "fell": r.fallen, "shots": shot,
				"crash": r.crashes[-1].why if not r.crashes.is_empty() else ""})
		print("web %d: %s" % [i, results[-1]])
		_check("site %d: the web holds (%.1f s, on %s)" % [i, held, what], held > 0.0)
		ride.show_menu()
		await _frames(5)
	_report["web"] = results


## The library's doors from the street, its inside from a camera, then the run a find opens, ridden.
func _library() -> void:
	var ride: Node = await _city()
	var scene: Node = current_scene
	var secrets: Node3D = scene.get_node_or_null(Secrets.NODE)
	if not _check("the library's inside is on the map", secrets != null):
		return
	var b: Dictionary = secrets.buildings[0]
	var c = secrets.course_of(b)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	ride.hud.visible = false
	var cam := _camera(scene, terrain)
	var door: Vector3 = Secrets._v(b.doors[0].at)
	var start: Vector3 = c.point_at(0.0)
	var out: Vector3 = Vector3(start.x - door.x, 0.0, start.z - door.z).normalized()
	_look(cam, _over(terrain, door + out * 25.0, door.y, 1.0), door + Vector3.UP * 1.5, 70.0)
	await _settle()
	await _shoot("ride_library_door_shut.png")
	_look(cam, door + out * 6.0 + Vector3.UP * 1.0, door + Vector3.UP * 1.0, 70.0)
	await _settle()
	await _shoot("ride_library_door_open.png")
	var stops := {"lobby": 25.0, "elevator": float(b.s.lift) - 15.0, "head": float(b.s.spiral_head) + 8.0, "spiral_200": 200.0, "spiral_400": 400.0,
			"spiral_600": 600.0, "foot": float(b.s.spiral_foot), "out": float(b.s.door_out) - 8.0}
	for name: String in stops:
		var s: float = stops[name]
		var eye: Vector3 = c.point_at(s) + Vector3.UP * 0.7
		_look(cam, eye, c.point_at(minf(s + 12.0, c.length)) + Vector3.UP * 0.7, 80.0)
		await _settle()
		await _shoot("ride_library_%s.png" % name)
	# Found, and the run it opens: its toast, its line in the menu, and the game's own ride with the elevator.
	cam.queue_free()
	ride.hud.visible = true
	secrets._find(b.id)
	await _frames(20)
	await _shoot("ride_library_found.png")
	var run = ride.course_named(b.run)
	if not _check("the find opens the run", run != null):
		return
	ride.start_run(run)
	await _until_riding(ride)
	ride.toggle_autopilot()
	var shot := 0
	var t := 0.0
	var lifted := false
	while ride.state == ride.State.RIDE and t < RIDE_LIMIT_S * 2.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if secrets.lifting() and not lifted:
			lifted = true
			await _seconds(2.0)
			await _shoot("ride_library_ride_elevator.png")
		if shot < LIBRARY_RIDE_SHOTS.size() and ride.s >= LIBRARY_RIDE_SHOTS[shot]:
			await _shoot("ride_library_ride_%03dm.png" % roundi(LIBRARY_RIDE_SHOTS[shot]))
			shot += 1
	await _frames(30)
	await _shoot("ride_library_ride_end.png")
	_report["library"] = {"run": b.run, "time_s": t, "lifted": lifted, "shots": shot, "respawns": ride.respawns, "impacts": ride.rider.impacts.size()}
	_check("the found run is ridden: %s" % _report["library"], lifted and shot == LIBRARY_RIDE_SHOTS.size())
	ride.show_menu()
	await _frames(5)


## Suzzallo's portals from Red Square, its inside from a camera along the line, then the run a find opens, ridden (E2).
## Each view of the map is framed (_view(), _rider_view(): task G16).
func _suzzallo() -> void:
	var ride: Node = await _city()
	var scene: Node = current_scene
	var secrets: Node3D = scene.get_node_or_null(Secrets.NODE)
	var found: Array = [] if secrets == null else secrets.buildings.filter(func(x): return x.id == "suzzallo")
	if not _check("Suzzallo's inside is on the map", not found.is_empty()):
		return
	var b: Dictionary = found[0]
	var c = secrets.course_of(b)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var named := ["suzzallo/", "red_square/"]  # its inside and the chute outside, and the square it stands on
	ride.hud.visible = false
	var cam := _camera(scene, terrain)
	var door: Vector3 = Secrets._v(b.doors[0].at)
	var start: Vector3 = c.point_at(0.0)
	var out: Vector3 = Vector3(start.x - door.x, 0.0, start.z - door.z).normalized()
	await _view(cam, "ride_suzzallo_portals_shut.png", "the portals from Red Square, shut", named,
			_round(terrain, door + out * 30.0, door + Vector3.UP * 1.5, door.y, 1.5, 70.0))
	await _view(cam, "ride_suzzallo_portal_open.png", "the south portal, open", named,
			_round(terrain, door + out * 6.0, door + Vector3.UP * 1.0, door.y, 1.0, 70.0))
	var s: Dictionary = b.s
	var stops := {"entrance": [6.0, "the entrance hall to the elevator"],
			"room_south": [float(s.room_south) - 10.0, "the Reading Room from its south end"],
			"room_west": [(float(s.room_south) + float(s.room_north)) / 2.0, "the Reading Room down its west side"],
			"room_north": [float(s.room_north) - 6.0, "the Reading Room's north end"],
			"stair_door": [float(s.stair) - 6.0, "the door to the stair hall"],
			"stair_hall": [float(s.stair) + 20.0, "the stair hall"],
			"ramp": [float(s.door_out) - 30.0, "the ramp down to the door out"],
			"chute": [float(s.door_out) + 2.0, "the chute down the steps outside"]}
	for name: String in stops:
		await _view(cam, "ride_suzzallo_%s.png" % name, stops[name][1], named, _along(c, stops[name][0], 12.0, 0.7, 0.7, 80.0))
	# The room from high in its south end, looking up it to the vault.
	var mid: Vector3 = Secrets._v(b.probes.room)
	var along: Vector3 = Secrets._v(b.probes.b)
	var high := []
	for back: float in [30.0, 24.0, 18.0]:
		high.append([mid - along * back + Vector3.UP * 6.0, mid + along * 10.0 + Vector3.UP * 8.0, 80.0, "%.0f m south of its middle, 6 m up" % back])
	await _view(cam, "ride_suzzallo_hall.png", "the Reading Room from high in its south end, to the vault", named, high)
	cam.queue_free()
	ride.hud.visible = true
	secrets._find(b.id)
	await _frames(20)
	await _shoot("ride_suzzallo_found.png")
	var run = ride.course_named(b.run)
	if not _check("the find opens the run", run != null):
		return
	ride.start_run(run)
	await _until_riding(ride)
	ride.toggle_autopilot()
	var shot := 0
	var t := 0.0
	var lifted := false
	while ride.state == ride.State.RIDE and t < RIDE_LIMIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if secrets.lifting() and not lifted:
			lifted = true
			await _seconds(1.0)
			await _rider_view(ride, "ride_suzzallo_ride_elevator.png", "the rider in the elevator", named, func(): return secrets.lifting())
		if shot < SUZZALLO_RIDE_SHOTS.size() and ride.s >= SUZZALLO_RIDE_SHOTS[shot]:
			var until := _wait_until(SUZZALLO_RIDE_SHOTS, shot, c.length)
			await _rider_view(ride, "ride_suzzallo_ride_%03dm.png" % roundi(SUZZALLO_RIDE_SHOTS[shot]),
					"the rider %.0f m along the run" % SUZZALLO_RIDE_SHOTS[shot], named,
					func(): return ride.state == ride.State.RIDE and ride.s < until and not secrets.lifting())
			shot += 1
	await _frames(30)
	await _rider_view(ride, "ride_suzzallo_ride_end.png", "the rider at the run's end", named, func(): return false)
	_report["suzzallo"] = {"run": b.run, "time_s": t, "lifted": lifted, "shots": shot, "respawns": ride.respawns, "impacts": ride.rider.impacts.size()}
	_check("the found run is ridden: %s" % _report["suzzallo"], lifted and shot == SUZZALLO_RIDE_SHOTS.size())
	ride.show_menu()
	await _frames(5)


## m along a run that the view of the ride at its shots[i] waits until for a clear frame (_rider_view()): RIDE_VIEW_WAIT_M,
## short of the next shot's mark and the run's end.
func _wait_until(shots: Array, i: int, length: float) -> float:
	return minf(float(shots[i]) + RIDE_VIEW_WAIT_M, float(shots[i + 1]) if i + 1 < shots.size() else length)


## The Seattle Underground: First Avenue's sidewalk with its openings shut and open, the street over the passage from the
## air (it is a mesh in the snow's flat colour, where the terrain's snow is shaded: README, the Seattle Underground), the
## old sidewalk from a camera along the line, then the run a find opens, ridden (E4). Each view of the map is framed
## (_view(), _rider_view(): task G16).
func _underground() -> void:
	var ride: Node = await _city()
	var scene: Node = current_scene
	var secrets: Node3D = scene.get_node_or_null(Secrets.NODE)
	var found: Array = [] if secrets == null else secrets.buildings.filter(func(x): return x.id == "underground")
	if not _check("the Underground is on the map", not found.is_empty()):
		return
	var b: Dictionary = found[0]
	var c = secrets.course_of(b)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	var named := ["underground/"]  # the passage, its openings and the street over it
	ride.hud.visible = false
	var cam := _camera(scene, terrain)
	var door: Vector3 = Secrets._v(b.doors[0].at)
	var back: Vector3 = -c.direction_at(float(b.s.under) - 20.0)
	await _view(cam, "ride_underground_sidewalk_shut.png", "First Avenue's sidewalk to the north opening, shut", named,
			_round(terrain, door + back * 30.0, door, door.y, 1.5, 70.0))
	await _view(cam, "ride_underground_opening_north.png", "the north opening, open", named,
			_round(terrain, door + back * 7.0, door + Vector3.DOWN * 1.0, door.y, 1.0, 70.0))
	var south: Vector3 = Secrets._v(b.doors[1].at)
	await _view(cam, "ride_underground_opening_south.png", "the south opening, open", named,
			_round(terrain, south + c.direction_at(float(b.s.out)) * 8.0, south + Vector3.DOWN * 1.0, south.y, 1.5, 70.0))
	await _view(cam, "ride_underground_from_the_air.png", "the street over the passage, from the air", named, _over_street(b))
	var s: Dictionary = b.s
	var stops := {"ramp_down": [float(s.under) - 8.0, "the ramp down from the north opening"],
			"under_cherry": [float(s.cherry) - 10.0, "the old sidewalk under Cherry Street"],
			"lowman": [float(s.cherry) + 6.0, "the old sidewalk by the Lowman Building's storefronts"],
			"maynard": [float(s.maynard) - 4.0, "the old sidewalk under Doc Maynard's"],
			"pioneer": [float(s.maynard) + 16.0, "the old sidewalk under the Pioneer Building"],
			"ramp_up": [float(s.james) - 8.0, "the ramp up to the south opening on James Street"]}
	for name: String in stops:
		await _view(cam, "ride_underground_%s.png" % name, stops[name][1], named, _along(c, stops[name][0], 12.0, 0.7, 0.4, 80.0))
	cam.queue_free()
	ride.hud.visible = true
	secrets._find(b.id)
	await _frames(20)
	await _shoot("ride_underground_found.png")
	var run = ride.course_named(b.run)
	if not _check("the find opens the run", run != null):
		return
	ride.start_run(run)
	await _until_riding(ride)
	ride.toggle_autopilot()
	var shot := 0
	var t := 0.0
	while ride.state == ride.State.RIDE and t < RIDE_LIMIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if shot < UNDERGROUND_RIDE_SHOTS.size() and ride.s >= UNDERGROUND_RIDE_SHOTS[shot]:
			var until := _wait_until(UNDERGROUND_RIDE_SHOTS, shot, c.length)
			await _rider_view(ride, "ride_underground_ride_%03dm.png" % roundi(UNDERGROUND_RIDE_SHOTS[shot]),
					"the rider %.0f m along the run" % UNDERGROUND_RIDE_SHOTS[shot], named,
					func(): return ride.state == ride.State.RIDE and ride.s < until)
			shot += 1
	await _frames(30)
	await _rider_view(ride, "ride_underground_ride_end.png", "the rider at the run's end", named, func(): return false)
	_report["underground"] = {"run": b.run, "time_s": t, "shots": shot, "respawns": ride.respawns, "impacts": ride.rider.impacts.size()}
	_check("the found run is ridden: %s" % _report["underground"], shot == UNDERGROUND_RIDE_SHOTS.size())
	ride.show_menu()
	await _frames(5)


## Eyes over the street the Underground runs under (its probes' "street" points, secrets.json), for _view(): AIR_M from its
## middle, looking down at it from each of AIR_UP_DEG, first from beyond either end along it, then from either side. The
## first frame, 70 m over the passage and 57 m off it to the south-east, had a tower's roof over three quarters of its
## middle.
func _over_street(b: Dictionary) -> Array:
	var pts: Array = b.probes.street
	var mid := Vector3.ZERO
	for p: Array in pts:
		mid += Secrets._v(p)
	mid /= pts.size()
	var first := Secrets._v(pts[0])
	var last := Secrets._v(pts[-1])
	var along := Vector3(last.x - first.x, 0.0, last.z - first.z).normalized()
	var tries := []
	for up: float in AIR_UP_DEG:
		for round_deg: float in [0.0, 180.0, 90.0, -90.0]:
			var way := -along.rotated(Vector3.UP, deg_to_rad(round_deg))  # -along: beyond its north end
			var eye: Vector3 = mid + way * AIR_M * cos(deg_to_rad(up)) + Vector3.UP * AIR_M * sin(deg_to_rad(up))
			var where := ("beyond its north end" if round_deg == 0.0 else "beyond its south end" if round_deg == 180.0
					else "to its east" if way.x > 0.0 else "to its west")  # Godot's x is east, z south
			tries.append([eye, mid, 60.0, "%.0f m out %s, %.0f° down" % [AIR_M, where, up]])
	return tries


## The Space Needle: the up car at the foot of the core with its landing door shut and open, the top house from across
## Seattle Center (its deck's band is cut out of the shell, and the deck drawn from anywhere, so it must never show the
## sky: README, the Space Needle's deck), the deck and the view out from a camera along the line, then the run a find
## opens, ridden up and down the elevators (E5).
func _needle() -> void:
	var ride: Node = await _city()
	var scene: Node = current_scene
	var secrets: Node3D = scene.get_node_or_null(Secrets.NODE)
	var found: Array = [] if secrets == null else secrets.buildings.filter(func(x): return x.id == "space_needle")
	if not _check("the Space Needle's deck is on the map", not found.is_empty()):
		return
	var b: Dictionary = found[0]
	var c = secrets.course_of(b)
	var terrain: Terrain3D = scene.get_node("Terrain3D")
	ride.hud.visible = false
	var cam := _camera(scene, terrain)
	var door: Vector3 = Secrets._v(b.doors[0].at)
	var axis: Vector3 = Secrets._v(b.probes.center)
	var deck_y: float = b.levels.deck_y
	var back: Vector3 = -c.direction_at(2.0)
	_look(cam, _over(terrain, door + back * 14.0, door.y, 1.2), door, 70.0)
	await _settle()
	await _shoot("ride_needle_door_shut.png")
	_look(cam, door + back * 6.0 + Vector3.UP * 0.6, door, 70.0)
	await _settle()
	await _shoot("ride_needle_door_open.png")
	_look(cam, _over(terrain, axis + Vector3(-220.0, 0.0, 220.0), axis.y, 40.0), Vector3(axis.x, deck_y, axis.z), 30.0)
	await _settle()
	await _shoot("ride_needle_top_house.png")
	var s: Dictionary = b.s
	var stops := {"deck_out": float(s.lift) + 4.0, "deck_ring": float(s.deck_ring) + 4.0, "deck_far": float(s.deck_ring) + 40.0,
			"down_car": float(s.lift_down) - 10.0}
	for name: String in stops:
		var at: float = stops[name]
		_look(cam, c.point_at(at) + Vector3.UP * 0.7, c.point_at(minf(at + 12.0, c.length)) + Vector3.UP * 0.4, 80.0)
		await _settle()
		await _shoot("ride_needle_%s.png" % name)
	var p: Vector3 = c.point_at(float(s.deck_ring) + 20.0)
	var out: Vector3 = (p - axis) * Vector3(1.0, 0.0, 1.0)
	_look(cam, p + Vector3.UP * 0.7, p + out.normalized() * 50.0 + Vector3.DOWN * 25.0, 80.0)
	await _settle()
	await _shoot("ride_needle_view_out.png")
	cam.queue_free()
	ride.hud.visible = true
	secrets._find(b.id)
	await _frames(20)
	await _shoot("ride_needle_found.png")
	var run = ride.course_named(b.run)
	if not _check("the find opens the run", run != null):
		return
	ride.start_run(run)
	await _until_riding(ride)
	ride.toggle_autopilot()
	var shot := 0
	var t := 0.0
	var lifted := 0
	var was := false
	while ride.state == ride.State.RIDE and t < NEEDLE_RIDE_LIMIT_S:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if secrets.lifting() and not was:
			lifted += 1
		was = secrets.lifting()
		if shot < NEEDLE_RIDE_SHOTS.size() and ride.s >= NEEDLE_RIDE_SHOTS[shot]:
			await _shoot("ride_needle_ride_%03dm.png" % roundi(NEEDLE_RIDE_SHOTS[shot]))
			shot += 1
	await _frames(30)
	await _shoot("ride_needle_ride_end.png")
	_report["needle"] = {"run": b.run, "time_s": t, "lifts": lifted, "shots": shot, "respawns": ride.respawns,
			"impacts": ride.rider.impacts.size()}
	_check("the found run is ridden: %s" % _report["needle"], lifted == 2 and shot == NEEDLE_RIDE_SHOTS.size())
	ride.show_menu()
	await _frames(5)


## The change-over and the walk uphill: on skis, and on a splitboard.
func _skins() -> void:
	var ride: Node = await _city()
	var c = ride.course_named(RUN)
	for kind: String in ["ski", "splitboard"]:
		ride._use_profile(kind)
		ride.start_run(c)
		await _until_riding(ride)
		var r: CharacterBody3D = ride.rider
		var up: Vector3 = -c.direction_at(3.0)
		r.place(r.global_position + Vector3.UP * 0.05, up)  # to face up the hill: a place() takes the skins off, so it goes first
		Input.action_press("ride_brake")
		await _seconds(1.5)
		Input.action_release("ride_brake")
		var began: bool = ride.change_over()
		_check("%s: the change-over starts" % kind, began)
		await _seconds(0.4)
		await _shoot("ride_skins_%s_changing.png" % kind)
		await _beside(ride, r, "ride_skins_%s_changing_beside.png" % kind)
		var waited := 0.0
		while not r.on_skins() and waited < 20.0:
			await physics_frame
			waited += 1.0 / Engine.physics_ticks_per_second
		_check("%s: on skins" % kind, r.on_skins())
		await _frames(5)
		await _shoot("ride_skins_%s_on.png" % kind)
		Input.action_press("ride_tuck")
		await _seconds(4.0)
		await _shoot("ride_skins_%s_walking.png" % kind)
		await _beside(ride, r, "ride_skins_%s_walking_beside.png" % kind)
		await _beside(ride, r, "ride_skins_%s_walking_ahead.png" % kind, 4.0, 1.0, 50.0, 0.5)
		Input.action_release("ride_tuck")
		ride.show_menu()
		await _frames(5)
	ride._use_profile("ski")


## On foot: a street, the Blaine Street Stairs and Smith Tower's facade.
func _walk() -> void:
	var ride: Node = await _city()
	var dir := (STREET_B - STREET_A).normalized()
	await _step_out(ride, STREET_A, dir)
	await _shoot("ride_walk_stepping_out.png")
	await _seconds(Walker.BINDINGS_S + 0.2)
	var w: CharacterBody3D = ride.walker
	_check("on foot", ride.on_foot)
	await _shoot("ride_walk_standing.png")
	await _beside(ride, w, "ride_walk_standing_beside.png")
	Input.action_press("ride_tuck")
	await _seconds(3.0)
	await _shoot("ride_walk_street.png")
	await _beside(ride, w, "ride_walk_street_beside.png")
	await _beside(ride, w, "ride_walk_street_behind.png", 4.0, 1.0, 50.0, PI)
	Input.action_release("ride_tuck")

	var f := {}
	for s in w.stairs.flights:
		if s.name == BLAINE and s.steps > 100:
			f = s
	if _check("the Blaine Street Stairs are on the map", not f.is_empty()):
		var places = ride.free_ride_mode.free_places()
		var ends: Array = [Walker.Stairs.at_s(f, 0.0)[0], Walker.Stairs.at_s(f, f.length)[0]]
		var low_first: bool = places.world.height(ends[0].x, ends[0].y) < places.world.height(ends[1].x, ends[1].y)
		var foot: Array = Walker.Stairs.at_s(f, 0.5 if low_first else f.length - 0.5)
		var way := Vector3(foot[1].x, 0.0, foot[1].y) * (1.0 if low_first else -1.0)
		ride.show_menu()
		await _step_out(ride, Vector3(foot[0].x, 0.0, foot[0].y), way)
		await _seconds(Walker.BINDINGS_S + 0.1)
		w = ride.walker
		w.heading = way
		Input.action_press("ride_tuck")
		await _seconds(12.0)
		_check("on the stairs (mode %d)" % w.mode, w.mode == Walker.Mode.STAIRS)
		await _shoot("ride_walk_stairs.png")
		await _beside(ride, w, "ride_walk_stairs_beside.png", 5.0, 1.0)
		Input.action_release("ride_tuck")

	var wall := _smith_tower(ride, w)
	if _check("a way onto Smith Tower's facade", not wall.is_empty()):
		ride.show_menu()
		await _step_out(ride, wall.at, -wall.n)
		await _seconds(Walker.BINDINGS_S + 0.2)
		w = ride.walker
		w.heading = -wall.n
		Input.action_press("ride_tuck")
		await _seconds(1.0)
		Input.action_press("ride_jump")
		await _frames(5)
		_check("on the wall (mode %d)" % w.mode, w.mode == Walker.Mode.CLIMB)
		await _seconds(6.0)
		await _shoot("ride_walk_climb.png")
		await _beside(ride, w, "ride_walk_climb_beside.png", 5.0, 1.0, 50.0, PI / 2.0, [wall.what])
		Input.action_release("ride_jump")
		Input.action_release("ride_tuck")
	ride.show_menu()
	await _frames(5)


## At p, in a free-ride, stopped, and F: out of the bindings.
func _step_out(ride: Node, p: Vector3, dir: Vector3) -> void:
	ride.free_ride_mode.start_free_ride(p, dir)
	await _until_riding(ride)
	var r: CharacterBody3D = ride.rider
	Input.action_press("ride_brake")
	var frames := 0
	while (not r.can_step_out()) and frames < 300:
		await physics_frame
		frames += 1
	Input.action_release("ride_brake")
	ride.free_ride_mode._toggle_foot()
	await _seconds(0.3)


## A place at the foot of Smith Tower's punched facade, as test_walker.gd finds it.
func _smith_tower(ride: Node, w: CharacterBody3D) -> Dictionary:
	var places = ride.free_ride_mode.free_places()
	var facade: MeshInstance3D = current_scene.get_node("Landmarks/smith_tower").find_children("*_facade", "MeshInstance3D", true, false)[0]
	var box: AABB = facade.global_transform * facade.get_aabb()
	var mid: Vector3 = box.get_center()
	var space := w.get_world_3d().direct_space_state
	for i in 32:
		var out: Vector3 = mid + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 32.0) * 60.0
		var g: float = places.world.height(out.x, out.z)
		if is_nan(g):
			continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(out.x, g + 1.2, out.z), Vector3(mid.x, g + 1.2, mid.z))
		q.exclude = [w.get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty() or hit.normal.y > 0.5 or w.facades.style_at(hit) != Walker.Facades.PUNCHED:
			continue
		var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		var at: Vector3 = hit.position + n * 0.6
		var ground: float = places.world.height(at.x, at.z)
		if is_nan(ground) or absf(ground + 1.2 - hit.position.y) > 3.0 or places.world.spot(at.x, ground, at.z) != 0:
			continue
		return {"at": Vector3(at.x, ground, at.z), "n": n, "what": Rider.collider_name(hit.collider)}
	return {}


## The city with its game, shared by the views after survival.
func _city() -> Node:
	if _city_ride == null:
		change_scene_to_file(get_root().get_node("Maps").seattle_scene)
		await _frames(30)
		_city_ride = current_scene.get_node("Ride")
		while _city_ride.courses.is_empty():
			await process_frame
		_city_ride._use_profile("ski")
	return _city_ride


func _event(ride: Node, id: String) -> Dictionary:
	for e: Dictionary in ride.events_data.events:
		if e.id == id:
			return e
	return {}


func _until_riding(ride: Node) -> void:
	while ride.state != ride.State.RIDE:
		await physics_frame
	await physics_frame


func _seconds(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await physics_frame


## Frames of the screen: these go on while the tree is paused, physics frames don't.
func _frames(n: int) -> void:
	for i in n:
		await process_frame


## One view from beside what's moving, around radians round from its heading, without the HUD, then back to the game's
## camera. The game stops from the choice of the eye to the picture (task W2): the eye and the frame are of one tick, and
## the few frames a new camera needs took a swing up to 4 m on, out of the frame. It is framed (_framed()) with all of
## _shown() in view and nothing in the way nearer than the figure, from the first of _beside_eyes() that is clear; when
## none is, nothing is saved. named: as _framed()'s. Returns whether it was shot.
func _beside(ride: Node, body: Node3D, file: String, side_m := 4.0, up_m := 0.6, hfov := 50.0, around := PI / 2.0, named := []) -> bool:
	paused = true
	var back := get_root().get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	cam.far = 300000.0
	current_scene.add_child(cam)
	var at: Vector3 = body.global_position + Vector3.UP * CHEST_M
	var shown := _shown(body)
	var tried := []
	for e: Array in _beside_eyes(ride.terrain, body, at, side_m, up_m, around):
		_look(cam, e[0], at, hfov)
		var f := _framed(cam, at, named, shown, WAY_NEAR_BESIDE)
		var touches := _round_eye(cam)
		if not touches.is_empty():
			f.unseen = "%s stands within %.2f m of the eye" % [touches, EYE_CLEAR_M]
			f.seen = false
			f.clear = false
		f["how"] = e[1]
		tried.append(f)
		if f.clear:
			break
	var clear: bool = tried[-1].clear
	if clear:
		cam.make_current()
		ride.hud.visible = false
		await _settle()
		await _shoot(file)
		ride.hud.visible = true
		back.make_current()
	_note_view(file, "the figure from head to shins%s" % (" and its web" if body.get("rope") != null else ""), tried)
	cam.queue_free()
	paused = false
	return clear


## The eyes _beside() tries, each [eye, how]: side_m out, around radians round from the heading and up_m over the chest (at)
## or the ground under it, then the other side; both swung round by each of SWING_DEG; and all of those again each of
## BESIDE_RISE_M higher.
func _beside_eyes(terrain: Terrain3D, body: Node3D, at: Vector3, side_m: float, up_m: float, around: float) -> Array:
	var way: Vector3 = body.heading
	var flat := Vector3(way.x, 0.0, way.z).normalized()
	var sides := [around] if absf(sin(around)) < 0.01 else [around, -around]  # behind or ahead has no other side
	var eyes := []
	for rise: float in BESIDE_RISE_M:
		for deg: float in SWING_DEG:
			for side: float in sides:
				var a := side + deg_to_rad(deg)
				eyes.append([_over(terrain, at + flat.rotated(Vector3.UP, a) * side_m, at.y, up_m + rise),
						"%s, %.1f m up" % [_side(a), up_m + rise]])
	return eyes


## The points a view from beside a rider, a walker or a ghost must show, by name, each [point, whether a bare crown hides
## it]: its figure's head, chest and shins, and, while it hangs on a web, the web's first WEB_SEEN_M from the hand. A web
## shows through the limbs of a bare crown (winter_trees.gd), as the street trees a swing passes under are drawn.
func _shown(body: Node3D) -> Dictionary:
	var f: Node3D = body.figure
	var shown := {"its head": [f.head_position(), true], "its chest": [body.global_position + Vector3.UP * CHEST_M, true],
			"its shins": [(f.ankle_position(-1.0) + f.ankle_position(1.0)) / 2.0 + Vector3.UP * 0.2, true]}
	var rope: Variant = body.get("rope")
	if rope != null:
		var hand: Vector3 = f.hand_position(f.rope_hand)
		for k in 4:
			var m := WEB_SEEN_M * (k + 1) / 4.0
			shown["its web %.1f m from the hand" % m] = [hand + (rope.anchor - hand).normalized() * m, false]
	return shown


## What has collision within EYE_CLEAR_M of a camera's eye: its name, or "". A ray from inside a trunk doesn't meet it.
func _round_eye(cam: Camera3D) -> String:
	var ball := SphereShape3D.new()
	ball.radius = EYE_CLEAR_M
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis(), cam.global_position)
	q.collision_mask = 1
	var near := cam.get_world_3d().direct_space_state.intersect_shape(q, 1)
	return "" if near.is_empty() else Rider.collider_name(near[0].collider)


## A way round from the heading in words: its left (a quarter turn anticlockwise from above), its right, behind, ahead.
func _side(a: float) -> String:
	var deg := wrapf(rad_to_deg(a), -180.0, 180.0)
	var name := "behind" if absf(deg) > 135.0 else "ahead" if absf(deg) < 45.0 else "its left" if deg > 0.0 else "its right"
	return "%.0f° round (%s)" % [deg, name]


## One camera view of what it names (task G16): the first of tries, each [eye, at, hfov, how], from which _framed() finds
## the frame clear is shot. When none is, nothing is saved, and the report says what was in the way. Returns whether it
## was shot.
func _view(cam: Camera3D, file: String, what: String, named: Array, tries: Array) -> bool:
	var tried := []
	for t: Array in tries:
		_look(cam, t[0], t[1], t[2])
		await _settle()
		var f := _framed(cam, t[1], named)
		f["how"] = t[3]
		tried.append(f)
		if f.clear:
			break
	var clear: bool = tried[-1].clear
	if clear:
		await _shoot(file)
	_note_view(file, what, tried)
	return clear


## The current camera's view of the rider (task G16): shot at the first physics frame from now whose frame _framed() finds
## clear, waiting while more() holds; when none is, nothing is saved. Returns whether it was shot.
func _rider_view(ride: Node, file: String, what: String, named: Array, more: Callable) -> bool:
	var tried := []
	while true:
		var f := _framed(get_root().get_viewport().get_camera_3d(), ride.rider.global_position + Vector3.UP * CHEST_M, named)
		f["how"] = "the chase camera, %.1f m along the run" % ride.s
		if tried.is_empty() or f.clear or not more.call():
			tried.append(f)
		if f.clear or not more.call():
			break
		await physics_frame
	var clear: bool = tried[-1].clear
	if clear:
		await _shoot(file)
	_note_view(file, what, tried)
	return clear


## Eyes for a view of `at` (a door, a stretch of street) from `eye`: that one, then swung round `at` by each of SWING_DEG
## at the same distance, and each of those again RISE_M higher, up_m over the higher of base_y and the ground. Each
## [eye, at, hfov, how].
func _round(terrain: Terrain3D, eye: Vector3, at: Vector3, base_y: float, up_m: float, hfov: float) -> Array:
	var out := Vector3(eye.x - at.x, 0.0, eye.z - at.z)
	var tries := []
	for rise: float in RISE_M:
		for deg: float in SWING_DEG:
			var e := _over(terrain, Vector3(at.x, 0.0, at.z) + out.rotated(Vector3.UP, deg_to_rad(deg)), base_y, up_m + rise)
			tries.append([e, at, hfov, "%.0f m out, swung %.0f°, %.1f m up" % [out.length(), deg, up_m + rise]])
	return tries


## Eyes for a view along course c from s: up_m over its line, looking at the line look_m on (_ahead()), look_up_m over it;
## then from s moved by each of LINE_SHIFT_M; then all of those looking two thirds as far. Each [eye, at, hfov, how].
func _along(c, s: float, look_m: float, up_m: float, look_up_m: float, hfov: float) -> Array:
	var tries := []
	for look: float in [look_m, look_m * 2.0 / 3.0]:
		for shift: float in LINE_SHIFT_M:
			var from := clampf(s + shift, 0.0, c.length)
			tries.append([c.point_at(from) + Vector3.UP * up_m, _ahead(c, from, look) + Vector3.UP * look_up_m, hfov,
					"%.1f m along the line, looking %.0f m on" % [from, look]])
	return tries


## The point of course c look_m on from s, or the foot of an elevator's shaft before it: the course measures its length
## flat (course.gd, _measure()), so a shaft is a segment of no length that rises, and the point a few metres past one is
## a floor up (the first frame of Suzzallo's entrance looked up into the lobby's ceiling at the Reading Room's floor).
func _ahead(c, s: float, look_m: float) -> Vector3:
	var to := minf(s + look_m, c.length)
	for i in c.points.size() - 1:
		if c.s[i] > s and c.s[i] <= to and c.s[i + 1] - c.s[i] < 0.01 and absf(c.points[i + 1].y - c.points[i].y) > 1.0:
			return c.points[i]
	return c.point_at(to)


## Whether cam's frame shows what it names at `at` (task G16), by two tests:
## - seen: a ray from the eye to `at` meets nothing more than SEEN_SLACK_M short of it, and each point of shown (_shown(),
##   by name) is in the frame with nothing at all before it, by a ray each way;
## - nothing in the way: of the frame's rays (_frame_rays()), those meeting anything other than the named thing nearer than
##   `near` of the way to `at` fill at most WAY_MIDDLE of the middle half of its width and height, and WAY_FRAME of all of it.
## named: the starts of the collider names (Rider.collider_name()) that are the thing itself; the ground (Terrain3D) always
## is, and what is only drawn (_drawn_near(): trees, the course's markers) never is. The walls of the corridor a view looks
## along are part of it, the roof beside a view from the air, a tree's crown or a banner's post in front of one are not.
func _framed(cam: Camera3D, at: Vector3, named: Array, shown := {}, near := WAY_NEAR) -> Dictionary:
	var eye := cam.global_position
	var dist := eye.distance_to(at)
	var drawn := _drawn_near(eye, dist)
	var rays := _frame_rays(cam, dist, drawn)
	var short := at + (eye - at).normalized() * minf(SEEN_SLACK_M, dist)
	var space := cam.get_world_3d().direct_space_state
	var met := _before(space, eye, short, drawn)
	var unseen := "" if met.is_empty() else "the ray to it met %s" % met
	var tan_f := _frame_tan(cam)
	for part: String in shown:
		if not unseen.is_empty():
			break
		var to: Vector3 = shown[part][0]
		var p := cam.global_transform.affine_inverse() * to
		if p.z >= 0.0 or absf(p.x) > -p.z * tan_f.x or absf(p.y) > -p.z * tan_f.y:
			unseen = "%s is out of the frame" % part
			break
		met = _before(space, eye, to, drawn if shown[part][1] else drawn.filter(func(d): return not d.name.begins_with(BARE)))
		if met.is_empty():
			met = _before(space, to, eye, [])  # a wall has one side: a ray out of a building meets nothing, one into it does
		if not met.is_empty():
			unseen = "the ray to %s met %s" % [part, met]
	var way := {}
	var middle := 0
	var in_middle := 0
	var frame := 0
	for j in FRAME_ROWS:
		for i in FRAME_COLS:
			var k := j * FRAME_COLS + i
			var mid := absf((i + 0.5) / FRAME_COLS - 0.5) < 0.25 and absf((j + 0.5) / FRAME_ROWS - 0.5) < 0.25
			in_middle += 1 if mid else 0
			if rays.m[k] < dist * near and not _named(rays.what[k], named):
				frame += 1
				middle += 1 if mid else 0
				way[rays.what[k]] = way.get(rays.what[k], 0) + 1
	var f := {"eye": eye, "at": at, "near_m": dist * near, "seen": unseen.is_empty(), "unseen": unseen, "middle": float(middle) / in_middle,
			"frame": float(frame) / (FRAME_COLS * FRAME_ROWS), "in_the_way": way, "rays": rays}
	f["clear"] = f.seen and f.middle <= WAY_MIDDLE and f.frame <= WAY_FRAME
	return f


## What a ray between two points meets first, of the world's collision or what is only drawn (_drawn_near()): its name, or "".
func _before(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, drawn: Array) -> String:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if not hit.is_empty():
		return Rider.collider_name(hit.collider)
	for d: Dictionary in drawn:
		if _drawn_hit(d, from, to) < INF:
			return d.name
	return ""


func _named(what: String, named: Array) -> bool:
	if what == "Terrain3D":
		return true
	for n: String in named:
		if what.begins_with(n):
			return true
	return false


## Prints a view's frame check, with the frame's map when it isn't clear (_frame_map()), and adds it to the report under
## "views": what it names, whether it was clear and from where, and why each try before was not.
func _note_view(file: String, what: String, tried: Array) -> void:
	var f: Dictionary = tried[-1]
	var before := PackedStringArray()
	for x: Dictionary in tried.slice(0, -1):
		before.append("%s: %s" % [x.how, _why(x)])
	if not _report.has("views"):
		_report["views"] = {}
	_report["views"][file] = {"what": what, "clear": f.clear, "how": f.how, "eye": _round_v(f.eye), "at": _round_v(f.at),
			"seen": f.seen, "unseen": f.unseen, "middle": snappedf(f.middle, 0.001), "frame": snappedf(f.frame, 0.001),
			"in_the_way": f.in_the_way, "before": before}
	if f.clear:
		print("  view %s, %s: clear from %s (in the way: %.0f %% of the middle, %.0f %% of the frame)%s" % [file, what, f.how,
				f.middle * 100.0, f.frame * 100.0, "" if before.is_empty() else "; before it %s" % "; ".join(before)])
	else:
		print("  view %s, %s: NOT CLEAR, not saved: %s, %s%s" % [file, what, f.how, _why(f),
				"" if before.is_empty() else "; before it %s" % "; ".join(before)])
		for row in _frame_map(f):
			print("    |%s|" % row)


## A view that had nothing to show: it isn't shot, the run prints why, and the report keeps it under "views".
func _skip_view(file: String, why: String) -> void:
	if not _report.has("views"):
		_report["views"] = {}
	_report["views"][file] = {"clear": false, "skipped": why}
	print("  view %s SKIPPED: %s" % [file, why])


## Why a try wasn't clear, or "clear".
func _why(f: Dictionary) -> String:
	if not f.seen:
		return f.unseen
	if f.clear:
		return "clear"
	var names := PackedStringArray()
	for n: String in f.in_the_way:
		names.append("%s (%d)" % [n, f.in_the_way[n]])
	return "in the way: %.0f %% of the middle, %.0f %% of the frame: %s" % [f.middle * 100.0, f.frame * 100.0, ", ".join(names)]


## A frame's rays as text, a row of characters each: "." for nothing near enough to be in the way, ":" for the named thing or
## the ground that near, and a letter for something in the way, named in a last line.
func _frame_map(f: Dictionary) -> PackedStringArray:
	var letters := {}
	var rows := PackedStringArray()
	for j in FRAME_ROWS:
		var row := ""
		for i in FRAME_COLS:
			var k := j * FRAME_COLS + i
			var what: String = f.rays.what[k]
			if f.rays.m[k] >= f.near_m:
				row += "."
			elif what in f.in_the_way:
				if not letters.has(what):
					letters[what] = String.chr(65 + letters.size() % 26)
				row += letters[what]
			else:
				row += ":"
		rows.append(row)
	var key := PackedStringArray()
	for what: String in letters:
		key.append("%s %s" % [letters[what], what])
	rows.append(", ".join(key))
	return rows


func _round_v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


## What a camera's frame meets (task G16): a FRAME_COLS x FRAME_ROWS grid of rays through its frame at the display's 16:9,
## each out to reach_m, against the world's collision (layer 1: the ground, buildings, the secret buildings' insides,
## trunks and small conifers' boughs) and against what is drawn without any (drawn, from _drawn_near()). Returns {"m":
## PackedFloat32Array of each ray's distance (INF for none), row by row from the top left, "what": PackedStringArray of
## what each met}.
func _frame_rays(cam: Camera3D, reach_m: float, drawn: Array) -> Dictionary:
	var eye := cam.global_position
	var basis := cam.global_transform.basis
	var tan_f := _frame_tan(cam)
	var space := cam.get_world_3d().direct_space_state
	var m := PackedFloat32Array()
	var what := PackedStringArray()
	for j in FRAME_ROWS:
		for i in FRAME_COLS:
			var x := ((i + 0.5) / FRAME_COLS * 2.0 - 1.0) * tan_f.x
			var y := (1.0 - (j + 0.5) / FRAME_ROWS * 2.0) * tan_f.y
			var to := eye + (basis * Vector3(x, y, -1.0)).normalized() * reach_m
			var best := INF
			var name := ""
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 1))
			if not hit.is_empty():
				best = eye.distance_to(hit.position)
				name = Rider.collider_name(hit.collider)
			for d: Dictionary in drawn:
				var at := _drawn_hit(d, eye, to)
				if at < best:
					best = at
					name = d.name
			m.append(best)
			what.append(name)
	return {"m": m, "what": what}


## The tangents of half the angles a camera's frame spans across and up, at the display's 16:9 (a headless window is 64 x 64).
func _frame_tan(cam: Camera3D) -> Vector2:
	var half := tan(deg_to_rad(cam.fov) / 2.0)
	var across := half if cam.keep_aspect == Camera3D.KEEP_WIDTH else half * FRAME_ASPECT
	return Vector2(across, across / FRAME_ASPECT)


## What is drawn without collision within reach_m of eye, for _drawn_hit(): [{"xf", "inv": Transform3D, "box": AABB, "crown":
## PackedFloat32Array (empty for a box), "c": Vector3, "r": float (a ball round it), "name"}]. The trees' crowns, from
## their MultiMesh buffers, and the course's markers: the banners' posts and bars, and the gates' poles where the renderer
## keeps their MultiMesh (headless it keeps no instances of one built at run time, so there they are left out).
func _drawn_near(eye: Vector3, reach_m: float) -> Array:
	var out := []
	var trees: Node = current_scene.get_node_or_null("Trees")
	var tc: Node = current_scene.get_node_or_null("TreeCollision")
	if trees and tc:
		var o: Vector2 = tc.origin_xz
		var t: float = tc.tile_m
		var span := reach_m + TREE_REACH_M
		for mmi: MultiMeshInstance3D in trees.get_children():
			var ij := mmi.name.split("_")  # t_<i>_<j>, d_<i>_<j>: its tile (tools/build_scene.gd)
			if ij.size() != 3:
				continue
			var x0 := o.x + int(ij[1]) * t
			var z0 := o.y + int(ij[2]) * t
			if eye.x + span < x0 or eye.x - span > x0 + t or eye.z + span < z0 or eye.z - span > z0 + t:
				continue
			_instances_near(out, mmi.multimesh, Transform3D.IDENTITY, eye, reach_m,
					"%s (%s)" % [BARE if ij[0] == "d" else "a tree", mmi.name], true)
	var markers: Node = current_scene.find_child("CourseMarkers", true, false)
	if markers:
		for n: Node in markers.find_children("*", "", true, false):
			if n is MultiMeshInstance3D:
				_instances_near(out, n.multimesh, n.global_transform, eye, reach_m, "the course's poles", false)
			elif n is MeshInstance3D and n.is_visible_in_tree() and n.mesh:
				_add_drawn(out, n.global_transform, n.mesh.get_aabb(), PackedFloat32Array(), "a banner", eye, reach_m)
	return out


## The instances of mm (under xf) within reach_m of eye, added to out as _drawn_near() lists them; a tree's with its mesh's
## crown (_crown()).
func _instances_near(out: Array, mm: MultiMesh, xf: Transform3D, eye: Vector3, reach_m: float, name: String, tree: bool) -> void:
	if mm == null or mm.mesh == null:
		return
	var buf := mm.buffer
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	var box := mm.mesh.get_aabb()
	var crown := _crown(mm.mesh) if tree else PackedFloat32Array()
	var local := xf.affine_inverse() * eye
	for k in mini(mm.instance_count, buf.size() / stride):
		var b := k * stride
		var o := Vector3(buf[b + 3], buf[b + 7], buf[b + 11])
		if absf(o.x - local.x) > reach_m + TREE_REACH_M or absf(o.z - local.z) > reach_m + TREE_REACH_M:
			continue
		var at := Transform3D(Basis(Vector3(buf[b], buf[b + 4], buf[b + 8]), Vector3(buf[b + 1], buf[b + 5], buf[b + 9]),
				Vector3(buf[b + 2], buf[b + 6], buf[b + 10])), o)
		_add_drawn(out, xf * at, box, crown, name, eye, reach_m)


func _add_drawn(out: Array, xf: Transform3D, box: AABB, crown: PackedFloat32Array, name: String, eye: Vector3, reach_m: float) -> void:
	var c := xf * box.get_center()
	var scale := xf.basis.get_scale()
	var r := maxf(scale.x, maxf(scale.y, scale.z)) * box.size.length() / 2.0
	if c.distance_to(eye) < reach_m + r:
		out.append({"xf": xf, "inv": xf.affine_inverse(), "box": box, "crown": crown, "c": c, "r": r, "name": name})


## Where the segment eye..to first meets d (_drawn_near()), in m from eye, or INF: its box, or a tree's crown inside it, a
## solid of revolution round the mesh's y axis with _crown()'s radius at each height, tried at CROWN_STEPS points.
func _drawn_hit(d: Dictionary, eye: Vector3, to: Vector3) -> float:
	var c: Vector3 = d.c
	var seg := to - eye
	var near := eye + seg * clampf((c - eye).dot(seg) / seg.length_squared(), 0.0, 1.0)
	if near.distance_to(c) > d.r:
		return INF
	var a: Vector3 = d.inv * eye
	var b: Vector3 = d.inv * to
	var box: AABB = d.box
	var enter: Variant = box.intersects_segment(a, b)
	if enter == null:
		return INF
	if d.crown.is_empty():
		return eye.distance_to(d.xf * (enter as Vector3))
	var leave: Variant = box.intersects_segment(b, a)
	var from: Vector3 = enter
	var until: Vector3 = leave if leave != null else b
	var crown: PackedFloat32Array = d.crown
	for k in CROWN_STEPS + 1:
		var p := from.lerp(until, float(k) / CROWN_STEPS)
		var band := clampi(int((p.y - box.position.y) / box.size.y * crown.size()), 0, crown.size() - 1)
		if Vector2(p.x, p.z).length() <= crown[band]:
			return eye.distance_to(d.xf * p)
	return INF


## A tree mesh's radius round its y axis in CROWN_BANDS bands of its height: the furthest any of its triangles reaches in
## each, where an edge crosses the band's middle or a corner lies in it (tree.glb's tiers of cones, tree_deciduous.glb's
## crown widest two thirds up). Kept per mesh.
func _crown(mesh: Mesh) -> PackedFloat32Array:
	if _crowns.has(mesh):
		return _crowns[mesh]
	var box := mesh.get_aabb()
	var r := PackedFloat32Array()
	r.resize(CROWN_BANDS)
	r.fill(0.0)
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		for p in v:
			var band := clampi(int((p.y - box.position.y) / box.size.y * CROWN_BANDS), 0, CROWN_BANDS - 1)
			r[band] = maxf(r[band], Vector2(p.x, p.z).length())
		for t in idx.size() / 3:
			for e in 3:
				var p: Vector3 = v[idx[3 * t + e]]
				var q: Vector3 = v[idx[3 * t + (e + 1) % 3]]
				for band in CROWN_BANDS:
					var y := box.position.y + (band + 0.5) / CROWN_BANDS * box.size.y
					if (p.y - y) * (q.y - y) < 0.0:
						var x := p.lerp(q, (y - p.y) / (q.y - p.y))
						r[band] = maxf(r[band], Vector2(x.x, x.z).length())
	_crowns[mesh] = r
	return r


## The scene with its game: {scene, ride, event}, or {} when the event isn't on the map.
func _ride_scene(path: String, id: String) -> Dictionary:
	var scene: Node3D = load(path).instantiate()
	get_root().add_child(scene)
	await process_frame
	await process_frame
	var ride: Node = scene.get_node("Ride")
	while ride.courses.is_empty():
		await process_frame
	for e: Dictionary in ride.events_data.events:
		if e.id == id:
			return {"scene": scene, "ride": ride, "event": e}
	_check("the event %s is on %s" % [id, path], false)
	scene.queue_free()
	return {}


func _camera(scene: Node3D, terrain: Terrain3D) -> Camera3D:
	var cam := Camera3D.new()
	cam.far = 300000.0
	scene.add_child(cam)
	cam.make_current()
	terrain.set_camera(cam)
	return cam


func _look(cam: Camera3D, eye: Vector3, at: Vector3, hfov: float) -> void:
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = hfov
	cam.look_at_from_position(eye, at)


## An eye up metres over the higher of y and the ground under it: the map's steep relief would bury it.
func _over(terrain: Terrain3D, eye: Vector3, y: float, up: float) -> Vector3:
	var ground := terrain.data.get_height(eye)
	eye.y = (maxf(y, ground) if not is_nan(ground) else y) + up
	return eye


## Terrain3D loads its regions over the first frames; heights read before that are NaN.
func _terrain_ready(terrain: Terrain3D, at: Vector3) -> void:
	for i in 600:
		await process_frame
		if not is_nan(terrain.data.get_height(at)):
			return


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame


func _shoot(file: String) -> void:
	if DisplayServer.get_name() == "headless":  # nothing is drawn: the view is only placed
		print("placed ", file)
		return
	await RenderingServer.frame_post_draw
	get_root().get_viewport().get_texture().get_image().save_png(OUT + file)
	print("saved ", file)


func _longest(n: Node) -> PackedVector3Array:
	var best := PackedVector3Array()
	for l: PackedVector3Array in n.get_meta("placed", []):
		if _length(l) > _length(best):
			best = l
	return best


func _length(l: PackedVector3Array) -> float:
	var m := 0.0
	for i in l.size() - 1:
		m += l[i].distance_to(l[i + 1])
	return m


func _check(what: String, cond: bool) -> bool:
	print("  %s  %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
	return cond
