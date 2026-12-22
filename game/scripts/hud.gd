extends CanvasLayer
## In-game HUD layer for all ride modes and menu-level notices.
##
## Owns the riding layer's corner labels, the compass's heading tape between them, top and bottom vertical stacks, rider
## name tags, trick and landing feed, race standings, free-ride and biathlon
## readouts, biathlon reticle, survival health and level-up UI, bus stop prompts,
## and secret building discovery banners. All text and bar elements live in
## anchored stacks so multi-line messages push neighbors aside instead of
## overlapping.
##
## Any visible `CanvasItem` under this HUD belonging to the `PAGES` group
## (controls, map overlay, settings, or multiplayer lobby) suppresses the HUD's
## text layers via `covered()` so labels never show through an overlay page.

## Rider physics script referenced for `Rider.Mode` and trick thresholds.
const Rider = preload("res://scripts/rider.gd")
## Biathlon rules script referenced for heart-rate bounds and shot counts.
const Biathlon = preload("res://scripts/biathlon.gd")
## Survival mode script referenced for timer duration and weapon names.
const Survival = preload("res://scripts/survival.gd")
## Personal best category formatting helpers.
const Bests = preload("res://scripts/bests.gd")
## Screen-space rider name tag overlay script.
const NameTags = preload("res://scripts/name_tags.gd")
## The compass's heading tape (task U8).
const CompassTape = preload("res://scripts/compass_tape.gd")

## Width in pixels of the centered progress, boost, XP, and health bar column.
const BAR_W := 800.0
## Maximum width in pixels of centered top-column lines (tricks, bus prompts, finds).
const TRICK_W := 1000.0
## Duration in seconds that a secret building discovery banner stays visible.
const FIND_S := 6.0
## Which keys `trick_keys` lists: the ones that work in the rider's state (task U9). COUNT is the wait at the start, which
## lists the snow's and the air's; NONE is down, sunk, changing over, on the mat and after the finish.
enum Keys { NONE, COUNT, SNOW, AIR, WALL, RAIL, WEB, SKINS, FOOT, CLIMB }
## Seconds the rider's state has to last before `trick_keys` follows it, so a hop off a curb leaves the line alone.
const KEYS_WAIT_S := 0.25
## Horizontal margin in pixels between the run picker, menu notices column, and screen edge.
const MENU_GAP := 24.0
## Track behind every HUD bar, and the colour of a bar's filled part. The fill stands at least 3:1 off the track, WCAG
## 2.2's minimum for a graphic (1.4.11), over anything from black to white, the most a bright morning's snow can reach.
## The theme's translucent greys stood 2.1 to 2.7:1 over Seattle's snow (task V8).
const BAR_TRACK := Color(0.05, 0.06, 0.08, 0.8)
const BAR_FILL := Color(0.95, 0.97, 1.0, 0.9)
## Fill of the survival health bar.
const HEALTH_FILL := Color(1.0, 0.4, 0.34)
## Width in pixels of the black line round the survival arrow.
const ARROW_OUTLINE_PX := 3.0
## Node group name for full-screen or modal HUD pages that hide HUD text layers while visible.
const PAGES := &"hud_pages"

## Owning ride controller whose state drives HUD updates.
var ride
## Root control for active-ride HUD elements, toggled by ride state transitions.
var riding: Control
## Sub-layer holding all riding HUD text and tags, hidden whenever `covered()` is true.
var lines: Control
## Screen-space name tag overlay for rivals, multiplayer opponents, and ghosts.
var tags: Control
## Top-left label displaying run title and clock (or Trick mode header).
var top: Label
## Top-right label displaying rider speed in km/h.
var speed: Label
## Center-screen label displaying countdowns and finish results.
var middle: Label
## Primary progress bar in `bars` (course distance, shots, effort, or survival XP).
var progress: ProgressBar
## Centered status label immediately above `progress`.
var distance: Label
## Centered top stack below the clock holding the trick line, notices, and mode readouts.
var top_lines: VBoxContainer
## Bottom-anchored stack growing upward, holding `bars`, `trick_keys`, and `legend`.
var bottom_lines: VBoxContainer
## Centered column inside `bottom_lines` holding progress, boost, XP, and health bars.
var bars: VBoxContainer
## Bottom-most keybinding legend: the keys that work in every state.
var legend: Label
## The keys that work in the rider's state now, stacked directly above `legend`. It keeps the room of its longest text.
var trick_keys: Label
## Which keys `trick_keys` lists, which it goes to next, and for how long (s) the rider has been in that state.
var keys_shown := Keys.NONE
var _keys_next := Keys.NONE
var _keys_s := 0.0
## Two-line reserved top-column label for live air tricks and landing feedback.
var trick: Label
## Bus stop prompt shown in `top_lines` during rides.
var bus_line: Label
## Secret building discovery banner shown in `top_lines` during rides.
var find_line: Label
## Top-right-of-picker notice column shown when `riding` is hidden on the menu.
var menu_lines: VBoxContainer
## Bus stop prompt shown in `menu_lines` while on the menu.
var menu_bus_line: Label
## Secret building discovery banner shown in `menu_lines` while on the menu.
var menu_find_line: Label
## Current temporary toast text shown in `trick` until `trick_until`.
var trick_text := ""
## Physics frame index after which `trick_text` expires.
var trick_until := 0
## Current secret building discovery message shown until `find_until`.
var find_text := ""
## Physics frame index after which `find_text` expires.
var find_until := 0
## Top-right label under `speed` showing heat standings, heart rate, or survival status.
var positions: Label
## Centered crosshair label created lazily on the first biathlon shooting bout.
var reticle: Label
## Lazily created container for survival-only overlay controls.
var survival_hud: Control
## Lazily created survival health bar inside `bars`.
var health_bar: ProgressBar
## Lazily created survival waypoint label inside `pointer_box`.
var pointer: Label
## Lazily created top-column container holding `pointer` and its directional `arrow`.
var pointer_box: VBoxContainer
## Directional arrow polygon pointing toward the nearest unstarted survival track.
var arrow: Polygon2D
## Center-screen label displaying timed survival level-up upgrade choices.
var choices: Label
## Frame counter throttling survival pointer updates to every 15 frames.
var pointer_frame := 0
## Heading tape across the top of the riding layer: the way the camera looks, and the map's found place.
var compass: Control


func _init(the_ride) -> void:
	ride = the_ride
	name = "HUD"
	process_mode = Node.PROCESS_MODE_ALWAYS  # Keeps pause menu buttons interactive while the tree is paused.


## Builds the riding layer, corner labels, top and bottom stacks, menu notice
## column, progress bar, and connects secret building discovery notifications.
func build() -> void:
	riding = _layer(self, "Riding")
	lines = _layer(riding, "Lines")
	tags = NameTags.new(ride)
	lines.add_child(tags)
	top = label(lines, 30, Vector2(24, 16))
	speed = label(lines, 44, Vector2(0, 12))
	speed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed.offset_left = -320
	speed.offset_right = -24
	middle = label(lines, 48, Vector2.ZERO)
	middle.set_anchors_preset(Control.PRESET_CENTER)
	middle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.offset_left = -600
	middle.offset_right = 600
	middle.offset_top = -160
	_build_stacks(lines)
	compass = CompassTape.new(self)
	lines.add_child(compass)
	_build_menu_lines()
	if ride.secrets:
		ride.secrets.found.connect(_on_found)
	distance = label(bars, 22, Vector2.ZERO)
	distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(BAR_W, 16)
	paint_bar(progress)
	bars.add_child(progress)


func _layer(parent: Node, node_name: String) -> Control:
	var c := Control.new()
	c.name = node_name
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


## Creates the top centered stack and bottom upward-growing stack so wrapping
## lines push neighboring labels cleanly without overlapping.
func _build_stacks(layer: Control) -> void:
	top_lines = VBoxContainer.new()
	top_lines.name = "TopLines"
	top_lines.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_lines.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top_lines.custom_minimum_size.x = TRICK_W  # Wraps long lines so they cannot widen into corner labels.
	top_lines.offset_top = 64
	top_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(top_lines)
	bottom_lines = VBoxContainer.new()
	bottom_lines.name = "BottomLines"
	bottom_lines.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_lines.offset_left = 24
	bottom_lines.offset_right = -24
	bottom_lines.offset_top = -16
	bottom_lines.offset_bottom = -16
	bottom_lines.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_lines.add_theme_constant_override("separation", 8)
	bottom_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bottom_lines)
	bars = VBoxContainer.new()
	bars.name = "Bars"
	bars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bars.custom_minimum_size.x = BAR_W
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_lines.add_child(bars)
	var keys := VBoxContainer.new()  # Holds trick_keys directly above legend with label line spacing.
	keys.name = "Keys"
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_lines.add_child(keys)
	legend = label(keys, 16, Vector2.ZERO)
	legend.name = "Legend"
	legend.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	legend.text = legend_text()
	keys.add_theme_constant_override("separation", legend.get_theme_constant("line_spacing"))


## Creates paired bus-prompt and secret-find labels for both the active-ride
## top stack and the menu notice column to the right of the run picker.
func _build_menu_lines() -> void:
	bus_line = label(top_lines, 30, Vector2.ZERO)
	bus_line.name = "BusLine"
	find_line = label(top_lines, 30, Vector2.ZERO)
	find_line.name = "FindLine"
	menu_lines = VBoxContainer.new()
	menu_lines.name = "MenuLines"
	menu_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(menu_lines)
	menu_bus_line = label(menu_lines, 30, Vector2.ZERO)
	menu_bus_line.name = "MenuBusLine"
	menu_find_line = label(menu_lines, 30, Vector2.ZERO)
	menu_find_line.name = "MenuFindLine"
	for l: Label in [bus_line, find_line, menu_bus_line, menu_find_line]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.visible = false


## Displays a discovery banner for `FIND_S` seconds when a secret building is found.
func _on_found(id: String) -> void:
	find_text = "You found the %s. It is on the run list now." % ride.secrets.name_of(id)
	find_until = Engine.get_physics_frames() + int(FIND_S * Engine.physics_ticks_per_second)


## Returns true if any visible `CanvasItem` in the `PAGES` group is a descendant
## of this HUD, indicating that HUD text layers should stay hidden underneath.
func covered() -> bool:
	for page in get_tree().get_nodes_in_group(PAGES):
		if page is CanvasItem and page.visible and is_ancestor_of(page):
			return true
	return false


func _process(delta: float) -> void:
	_follow_keys(delta)
	var up := not covered()
	lines.visible = up
	menu_lines.visible = up and not riding.visible
	var line: String = ride.maps.prompt() if ride.maps else ""
	var find := find_text if Engine.get_physics_frames() < find_until else ""
	for entry: Array in [[[bus_line, menu_bus_line], line], [[find_line, menu_find_line], find]]:
		for l: Label in entry[0]:
			l.text = entry[1]
			l.visible = entry[1] != ""
	if menu_lines.visible:
		_place_menu()


## Centers `menu_lines` in the horizontal space to the right of the run picker,
## aligned vertically with `top_lines` and capped at `TRICK_W` pixels wide.
func _place_menu() -> void:
	var left: float = ride.picker.get_global_rect().end.x + MENU_GAP
	var right: float = menu_lines.get_viewport_rect().size.x - MENU_GAP
	var w := minf(TRICK_W, right - left)
	menu_lines.position = Vector2((left + right - w) / 2.0, top_lines.offset_top)
	menu_lines.size = Vector2(w, 0.0)


## Creates an outlined, mouse-ignoring HUD `Label` at `size` px and `pos`, and
## adds it to `parent`.
static func label(parent: Node, size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Creates the two-line reserved `trick` label at the top of `top_lines` and the
## `trick_keys` summary directly above `legend`.
func build_trick() -> void:
	trick = label(top_lines, 28, Vector2.ZERO)
	trick.name = "TrickLine"
	top_lines.move_child(trick, 0)
	trick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trick.text = "Ag\nAg"
	trick.custom_minimum_size.y = trick.get_minimum_size().y
	trick.text = ""
	trick.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trick_keys = label(legend.get_parent(), 16, Vector2.ZERO)
	trick_keys.name = "TrickKeys"
	legend.get_parent().move_child(trick_keys, legend.get_index())
	trick_keys.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	trick_keys.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	show_trick_keys()


## Creates the top-right `positions` label directly below `speed`.
func build_positions() -> void:
	positions = label(lines, 26, Vector2.ZERO)
	positions.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	positions.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	positions.offset_left = -420
	positions.offset_right = -24
	positions.offset_top = 76


## Returns the whole trick, touring, and free-ride key summary for the active rider profile and mode, as the controls
## page lists it. The HUD itself shows only the part that works now (`keys_text()`).
func trick_keys_text() -> String:
	var keys := _air_keys()
	if ride.profile.deck_free:
		keys += "   On the snow: Shift manual (+W nose)"
	if ride.profile.skins_path != "":
		keys += "\nT skins on or off: W walks uphill"
	if ride.free_ride_mode.session:
		keys += "\nFree-ride: G map   H heli   F out of the bindings: W/S walk, A/D turn, Space mantle or take a wall"
	return keys


func _air_keys() -> String:
	var profile: Resource = ride.profile
	return "In the air: J/L spin   I/K flip   Shift grab (+W %s, +S %s, else %s)   E ride a wall   C web%s" % [
			profile.grab_tuck.to_lower(), profile.grab_brake.to_lower(), profile.grab_plain.to_lower(),
			"\nU kickflip   O heelflip   M pop shove-it   N 360 shove-it (U+N a 360 flip)" if profile.deck_free else ""]


## Returns the keys that work in state `which`, for the active rider profile and mode.
func keys_text(which: Keys) -> String:
	var free: bool = ride.free_ride_mode.session != null
	match which:
		Keys.COUNT:
			return "%s\n%s" % [keys_text(Keys.SNOW), _air_keys()]
		Keys.SNOW:
			var keys := "On the snow: A/D steer   W tuck/push   S brake   Space jump (hold it to go higher and see the air keys)   C web"
			if ride.scoring.mode == "race":
				keys += "   Q boost"
			if ride.profile.deck_free:
				keys += "   Shift manual (+W nose)"
			if ride.profile.skins_path != "" and (ride.tour_allowed or ride.active_event.is_empty()):
				keys += "   T skins, stopped"
			return keys + ("   F step out, stopped" if free else "")
		Keys.AIR:
			return _air_keys()
		Keys.WALL:
			return "On the wall: hold E to stay on   Space kick off"
		Keys.RAIL:
			return "On the rail: A/D lean   Space jump off"
		Keys.WEB:
			return "On the web: hold C, let go to fly off   J/L spin   I/K flip   Shift grab"
		Keys.SKINS:
			return "On skins: W walk uphill   A/D turn   S brake   T back to riding, stopped%s" % ("   F step out, stopped" if free else "")
		Keys.FOOT:
			return "On foot: W/S walk   A/D turn   Space mantle or take a wall   F back into the bindings"
		Keys.CLIMB:
			return "Climbing: W/S up and down   A/D along   Space let go"
	return ""


## Returns the keys that work in every state, for the bottom line.
func legend_text() -> String:
	return "%s   P autopilot   Tab free camera   Esc pause" % (
			"G map   H heli   R nearest street or piste" if ride.free_ride_mode and ride.free_ride_mode.session else "R checkpoint")


## The keys that work now. Holding the jump on the snow already lists the air's, so they can be read before the takeoff.
func _keys_now() -> Keys:
	if ride.state == ride.State.COUNT:
		return Keys.COUNT
	if ride.state != ride.State.RIDE:
		return Keys.NONE
	if ride.on_foot:
		return Keys.CLIMB if ride.walker.mode == ride.walker.Mode.CLIMB else Keys.FOOT
	match ride.rider.mode():
		Rider.Mode.SNOW:
			return Keys.AIR if ride.rider.charge > 0.0 else Keys.SNOW
		Rider.Mode.AIR:
			return Keys.AIR
		Rider.Mode.WALL:
			return Keys.WALL
		Rider.Mode.GRIND:
			return Keys.RAIL
		Rider.Mode.ROPE:
			return Keys.WEB
		Rider.Mode.SKINS:
			return Keys.SKINS
	return Keys.NONE


# Moves `trick_keys` to the keys that work now, once they have for KEYS_WAIT_S; the count's show at once.
func _follow_keys(delta: float) -> void:
	if trick_keys == null or ride.rider == null:
		return
	if not riding.visible:  # the menu, the free camera or the heli: the next ride starts afresh
		keys_shown = Keys.NONE
		_keys_next = Keys.NONE
		_keys_s = 0.0
		return
	var now := _keys_now()
	_keys_s = _keys_s + delta if now == _keys_next else 0.0
	_keys_next = now
	if now != keys_shown and (_keys_s >= KEYS_WAIT_S or now == Keys.COUNT):
		keys_shown = now
	trick_keys.text = keys_text(keys_shown)  # each frame: the same state lists other keys in another mode (the boost's)


## Refreshes `trick_keys` and `legend` whenever the rider profile or free-ride state changes, and keeps `trick_keys` as tall
## as its longest text, so the bars over it stay where they are when the keys change.
func show_trick_keys() -> void:
	if trick_keys == null:
		return
	legend.text = legend_text()
	trick_keys.custom_minimum_size.y = 0.0
	var tall := 0.0
	for which: Keys in Keys.values():
		trick_keys.text = keys_text(which)
		tall = maxf(tall, trick_keys.get_minimum_size().y)
	trick_keys.custom_minimum_size.y = tall
	trick_keys.text = keys_text(keys_shown)


## Displays `what` in the trick line for `seconds` physics seconds.
func say(what: String, seconds := 2.5) -> void:
	trick_text = what
	trick_until = Engine.get_physics_frames() + int(seconds * Engine.physics_ticks_per_second)


## Updates `trick` for the current frame based on `Rider.mode()`, active air
## tricks, temporary toast messages, and exhausted free-ride step-up budget.
func update_trick() -> void:
	var rider: CharacterBody3D = ride.rider
	var names: Array = rider.air_tricks()
	# Dispatch by Rider.mode() so crashed and sunk states fall through to landing or air-trick text.
	match rider.mode():
		Rider.Mode.CHANGING:
			trick.text = "Changing over"
		Rider.Mode.SKINS:
			trick.text = trick_text if Engine.get_physics_frames() < trick_until \
					else "On skins   %d m/h up%s" % [roundi(maxf(rider.velocity.y, 0.0) * 3600.0), "   x%d" % ride.free_ride_mode.lapse if ride.free_ride_mode.lapse > 1 else ""]
		Rider.Mode.WALL:
			trick.text = "Wallride"
		Rider.Mode.GRIND:
			var mark := clampi(roundi(rider.grind_lean / Rider.GRIND_FALL * 5.0) + 5, 0, 10)
			trick.text = "Grind %d m   %s|%s" % [roundi(rider.grind_m), "-".repeat(mark), "-".repeat(10 - mark)]
		Rider.Mode.ROPE:
			trick.text = " + ".join(PackedStringArray(["Web %d m" % roundi(rider.rope.length)] + names))
		_:
			if not names.is_empty():
				trick.text = " + ".join(PackedStringArray(names))
			elif Engine.get_physics_frames() < trick_until:
				trick.text = trick_text
			elif _climbed_out():
				trick.text = "No step-up left: %s" % ("T for skins" if rider.can_tour() else "F to walk")
			else:
				trick.text = ""


## Returns true when the rider is holding tuck uphill in a free-ride with no
## remaining step-up climb budget.
func _climbed_out() -> bool:
	var rider: CharacterBody3D = ride.rider
	return ride.free_ride_mode.session != null and not ride.on_foot and rider.on_snow and rider.tuck and rider.climb_left <= 0.0 \
			and rider.heading.dot(rider.ground_normal) < -0.05 and rider.velocity.length() < Rider.WALK_V


## Announces a landing dictionary `l` and its score payout `paid` in `trick`.
func landed(l: Dictionary, paid: int) -> void:
	if l.result == "clean" and l.tricks.is_empty():
		return
	var what: String = {"clean": "Landed", "hard": "Hard landing", "stumble": "Stumbled", "crash": "Crashed"}[l.result]
	var tricks := ": " + " + ".join(PackedStringArray(l.tricks)) if not l.tricks.is_empty() else ""
	var why: String = {"tilted": ", not upright", "sideways": ", sideways", "deck": ", off the deck", "efh": ", too hard", "edge": " on the wall's edge"}.get(l.why, "")
	say("%s%s   EFH %.1f m%s%s" % [what, tricks, l.efh, why, ride.scoring.paid_line(paid)])


## Announces a completed wallride `w` and its score payout `paid`.
func wall_rode(w: Dictionary, paid: int) -> void:
	say("%s   %.0f m along, %.1f m up%s" % [w.name, w.distance_m, w.height_m, ride.scoring.paid_line(paid)])


## Announces a completed rail or ledge grind `g` and its score payout `paid`.
func grinded(g: Dictionary, paid: int) -> void:
	var how: String = {"balance": ", lost balance", "slow": ", out of speed", "blocked": ", blocked"}.get(g.end, "")
	say("Grind %d m%s%s" % [roundi(g.length_m), how, ride.scoring.paid_line(paid)])


## Announces a completed snowskate manual `m` and its score payout `paid`.
func manualled(m: Dictionary, paid: int) -> void:
	say("%s %.1f s%s" % [m.name, m.s, ride.scoring.paid_line(paid)])


## Announces a web swing `w` when held longer than the minimum tap threshold.
func swung(w: Dictionary) -> void:
	if w.s < Rider.WALL_RIDE_MIN_S:  # Ignore brief taps, matching wallride behavior.
		return
	say("Web %.1f s   top %d km/h" % [w.s, roundi(w.top_v * 3.6)])


## Announces wall-impact crashes from crash dictionary `c`.
func crashed(c: Dictionary) -> void:
	if c.why == "wall":
		say("Crashed into a wall at %d km/h" % roundi(c.into * 3.6))


## Updates `top` with `title` and the run clock (or Trick mode header) and
## updates `speed` from the rider's current velocity.
func run_line(title: String) -> void:
	top.text = "%s: Trick" % ride.course.name if ride.trick_run else "%s   %s" % [title, time(ride.clock)]
	speed.text = "%d km/h" % roundi(ride.rider.velocity.length() * 3.6)


## Updates `progress` and `distance` for slalom gates or linear course distance.
func progress_line() -> void:
	var auto := "   autopilot" if ride.autopilot else ""
	var course = ride.course
	progress.value = 100.0 * ride.s / course.length
	if not course.gates.is_empty():
		distance.text = "gate %d of %d%s%s" % [mini(ride.next_gate + 1, course.gates.size()), course.gates.size(),
				"   missed %d: this run won't count" % ride.missed if ride.missed > 0 else "", auto]
	else:
		distance.text = "%.2f / %.2f km%s" % [ride.s / 1000.0, course.length / 1000.0, auto]


## Updates `progress` and `distance` with the number of biathlon shots fired.
func shots(fired: int) -> void:
	progress.value = 100.0 * fired / Biathlon.SHOTS
	distance.text = "%d of %d shots%s" % [fired, Biathlon.SHOTS, "   autopilot" if ride.autopilot else ""]


## Appends the live time split against the player's best ghost to `distance`.
func ghost_gap() -> void:
	var behind: float = ride.ghosts.gap(ride.s, ride.clock)
	if behind < INF:
		distance.text += "   %+.1f s on your best" % behind


## Formats elapsed seconds `t` as `M:SS.cc`, or `"-"` when `t == INF`.
static func time(t: float) -> String:
	if t == INF:
		return "-"
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


## Formats a timed run finish line comparing `t` against previous best `prev`,
## including assist category tags and missed-gate disqualification notices.
static func results_line(t: float, prev: float, missed: int, assists := []) -> String:
	var shown := time(t) + Bests.tag(assists)
	if missed > 0:
		return "%s   missed %d gates: it doesn't count" % [shown, missed]
	if prev == INF:
		return "%s   best!" % shown
	if t < prev:
		return "%s   best by %.2f, was %s" % [shown, prev - t, time(prev)]
	return "%s   best %s   +%.2f" % [shown, time(prev), t - prev]


## Updates top, speed, heart-rate effort bar, distance/walking status, and bpm
## readout for an active free-ride session.
func update_free_ride() -> void:
	var free_ride = ride.free_ride_mode.session
	var rider: CharacterBody3D = ride.rider
	top.text = "Free-ride   %s" % time(ride.clock)
	speed.text = "%d km/h" % roundi(ride.free_ride_mode.free_body().velocity.length() * 3.6)
	progress.value = 100.0 * inverse_lerp(Biathlon.HR_REST, Biathlon.HR_MAX, free_ride.heart.bpm)  # Displays heart-rate effort.
	distance.text = "%s   G: map" % ride.walker.status() if ride.on_foot else "%.1f km ridden%s%s   F: step out   G: map%s" % [free_ride.ridden_m / 1000.0,
			"   step-up %.0f m" % maxf(rider.climb_left, 0.0) if rider.climb_left < rider.climb_budget else "",
			"   autopilot" if ride.autopilot else "", "   H: heli" if ride.heli_open else ""]
	positions.text = "%d bpm" % roundi(free_ride.heart.bpm)


## Updates heart rate, target bank status or penalty laps, shooting controls,
## and reticle visibility for biathlon `race`.
func update_biathlon(race) -> void:
	var out := ["%d bpm" % roundi(race.heart.bpm)]
	if race.phase == Biathlon.Race.Phase.SHOOT:
		var marks := ""
		for d in race.bank.down:
			marks += "o" if d else "X"
		out.append("%s  %s" % [race.stance().capitalize(), marks])
		trick.text = "A/D W/S aim   Shift hold breath   Space fire"
	elif race.penalty_total > 0:
		out.append("%d penalty lap%s" % [race.penalty_total, "" if race.penalty_total == 1 else "s"])
	positions.text = "\n".join(PackedStringArray(out))
	if reticle:
		reticle.visible = ride.state == ride.State.SHOOT


## Gives a HUD bar its track and `fill` colour, readable over snow and street in every light.
static func paint_bar(bar: ProgressBar, fill := BAR_FILL) -> void:
	for part: Array in [["background", BAR_TRACK], ["fill", fill]]:
		var box := StyleBoxFlat.new()
		box.bg_color = part[1]
		box.set_corner_radius_all(6)
		bar.add_theme_stylebox_override(part[0], box)


## Lazily creates the centered shooting crosshair label on the riding layer.
func build_reticle() -> void:
	reticle = label(lines, 40, Vector2.ZERO)
	reticle.text = "+"
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reticle.offset_left = -40
	reticle.offset_right = 40
	reticle.offset_top = -40
	reticle.offset_bottom = 40


## Lazily creates the survival HUD layer, health bar, waypoint pointer, and
## level-up choice overlay.
func _build_survival() -> void:
	survival_hud = _layer(lines, "SurvivalHUD")
	health_bar = ProgressBar.new()
	health_bar.name = "HealthBar"
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(BAR_W, 20)
	paint_bar(health_bar, HEALTH_FILL)
	bars.add_child(health_bar)
	pointer_box = VBoxContainer.new()
	pointer_box.name = "Pointer"
	pointer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_lines.add_child(pointer_box)
	top_lines.move_child(pointer_box, trick.get_index() + 1)  # Placed directly beneath trick, above toasts.
	pointer = label(pointer_box, 24, Vector2.ZERO)
	pointer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pointer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0.0, -18.0), Vector2(12.0, 12.0), Vector2(0.0, 5.0), Vector2(-12.0, 12.0)])
	arrow.color = Color(1.0, 0.9, 0.3)
	arrow.position = Vector2(20.0, 20.0)  # Centered in its 40x40 anchor box so rotation stays centered.
	var outline := Line2D.new()  # Yellow alone is 1.3:1 against a day sky; the labels have the same black line.
	outline.points = arrow.polygon
	outline.closed = true
	outline.width = ARROW_OUTLINE_PX * 2.0  # Half of it lies under the arrow.
	outline.joint_mode = Line2D.LINE_JOINT_ROUND
	outline.default_color = Color.BLACK
	outline.show_behind_parent = true
	arrow.add_child(outline)
	var anchor := Control.new()
	anchor.custom_minimum_size = Vector2(40.0, 40.0)
	anchor.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(arrow)
	pointer_box.add_child(anchor)
	choices = label(survival_hud, 30, Vector2.ZERO)
	choices.set_anchors_preset(Control.PRESET_CENTER)
	choices.offset_left = -500
	choices.offset_right = 500
	choices.offset_top = -40
	choices.grow_horizontal = Control.GROW_DIRECTION_BOTH  # Keeps choices wider than 1000 px centered.


## Toggles visibility of all survival-specific HUD elements together.
func show_survival(on: bool) -> void:
	if survival_hud:
		survival_hud.visible = on
		health_bar.visible = on
		pointer_box.visible = on


## Updates all survival HUD elements from `Survival.Run` instance `r`, creating
## the survival sub-layer on first use.
func update_survival(r) -> void:
	if survival_hud == null:
		_build_survival()
	show_survival(true)
	var when: String = "SWARM +%s" % clock_text(r.swarm_s()) if r.in_swarm() else clock_text(Survival.TIMER_S - r.t)
	top.text = "%s   %s" % [ride.active_event.name, when]
	speed.text = "%d km/h" % roundi(ride.rider.velocity.length() * 3.6)
	progress.value = 100.0 * r.xp / r.xp_needed()
	distance.text = "Level %d   %d kills%s" % [r.level, r.kills, "   autopilot" if ride.autopilot else ""]
	health_bar.max_value = r.max_health
	health_bar.value = r.health
	var held := []
	for id in r.weapons:
		held.append("%s %d" % [Survival.WEAPONS[id].name, r.weapons[id]])
	positions.text = "%d / %d health\n%d bpm\n%s" % [ceili(r.health), roundi(r.max_health), roundi(r.heart.bpm), "\n".join(PackedStringArray(held))]
	pointer_frame += 1
	if pointer_frame % 15 == 1:
		_point_at_start(r)
	var offer_lines := []
	for i in r.offer.size():
		var c: Dictionary = r.offer[i]
		offer_lines.append("%d  %s %s: %s" % [i + 1, c.name, "new" if c.level == 1 else "level %d" % c.level, c.text])
	choices.text = "" if offer_lines.is_empty() else "Level up (%.0f s)\n%s" % [ceilf(r.offer_left), "\n".join(PackedStringArray(offer_lines))]


## Updates the survival waypoint pointer toward the nearest unstarted track.
func _point_at_start(r) -> void:
	var rider: CharacterBody3D = ride.rider
	var near: Dictionary = r.nearest_start(rider.global_position)
	var shown := not near.is_empty()
	pointer.visible = shown
	arrow.visible = shown
	if not shown:
		return
	var turn: float = rider.heading.signed_angle_to(near.dir, Vector3.UP)  # Positive angles turn left.
	arrow.rotation = -turn
	pointer.text = "%s, %.0f m %s" % [near.name, near.m, way_to(turn)]


## Converts a signed horizontal angle `turn` in radians (positive left) into a
## plain-English relative direction phrase.
static func way_to(turn: float) -> String:
	var a := absf(turn)
	if a < PI / 8.0:
		return "ahead"
	if a > 7.0 * PI / 8.0:
		return "behind"
	var hand := "left" if turn > 0.0 else "right"
	if a < 3.0 * PI / 8.0:
		return "ahead on the %s" % hand
	if a > 5.0 * PI / 8.0:
		return "behind on the %s" % hand
	return "to the %s" % hand


## Formats seconds `t` as a whole-second countdown or elapsed clock (`M:SS`).
static func clock_text(t: float) -> String:
	var whole := maxi(ceili(t), 0)
	return "%d:%02d" % [whole / 60, whole % 60]
