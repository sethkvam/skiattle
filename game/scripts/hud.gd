extends CanvasLayer
## The ride's HUD (task P3, out of scripts/ride.gd): the riding layer's labels and its two stacks, the trick line and its
## toasts, the heat's places (scripts/race_ride.gd writes them), a free-ride's, a survival's and a biathlon's lines, the
## biathlon's sight, the bus prompt at a stop (scripts/maps.gd's prompt(), task U6), and the banner a secret building's
## find puts up (scripts/secrets.gd's found, task U7). It writes labels from what the ride exposes (scripts/ride.gd) and
## what a format hands it (scripts/ride_mode.gd's hud()), and moves nothing, so a change here needs no ride review
## (docs/OVERNIGHT.md, Review).
##
## A page over the screen (PAGES: the controls page, the free-ride's map, the settings, the lobby) takes the HUD's lines down while it is up
## (covered(), task U7), rather than have them read through it.

const Rider = preload("res://scripts/rider.gd")
const Biathlon = preload("res://scripts/biathlon.gd")
const Survival = preload("res://scripts/survival.gd")
const Bests = preload("res://scripts/bests.gd")
const NameTags = preload("res://scripts/name_tags.gd")

const BAR_W := 800.0    # px, the bars' column
const TRICK_W := 1000.0 # px, the trick line, which a long landing wraps to
const FIND_S := 6.0     # s a secret building's find stays up, as it did on secrets.gd's own layer before U7
const MENU_GAP := 24.0  # px from the run picker to the menu's column, and from the column to the screen's edge
## The pages over the HUD (task U7), as a group: a Control in it covers the screen while it shows, and the HUD's lines go
## down under it (covered()), the riding layer's and the menu's. Each joins it in its own script: the controls page, the
## free-ride's map, the settings and the multiplayer lobby.
const PAGES := &"hud_pages"

var ride                          # scripts/ride.gd, whose state the labels show
var riding: Control               # the riding layer, shown or hidden as each State enters (ride.gd's ENTER)
var lines: Control                # all the riding layer holds, down while a page covers the screen (covered(), U7)
var tags: Control                 # the riders' name tags (scripts/name_tags.gd), under the riding layer's lines
var top: Label
var speed: Label
var middle: Label
var progress: ProgressBar
var distance: Label
var top_lines: VBoxContainer     # under the clock, centred: the trick line, then each mode's lines and the toasts (U1)
var bottom_lines: VBoxContainer  # on the bottom edge, growing up: the bars, then the trick keys and the legend
var bars: VBoxContainer          # the bars' column, centred: boost, distance, XP, health
var legend: Label                # the keys every ride has, on the bottom line
var trick_keys: Label
var trick: Label
var bus_line: Label          # the bus prompt at a stop (scripts/maps.gd's prompt()), under the trick line (U6)
var find_line: Label         # a secret building's find, under the bus prompt (U7)
var menu_lines: VBoxContainer  # the menu's column, right of the run picker, where the riding layer is down (_place_menu())
var menu_bus_line: Label     # the bus prompt there
var menu_find_line: Label    # and a find, under it
var trick_text := ""
var trick_until := 0         # physics frame the landing line shows until
var find_text := ""
var find_until := 0          # physics frame the find shows until
var positions: Label
var reticle: Label           # the biathlon's sight on the mat, made the first time
var survival_hud: Control    # a survival's own layer, made the first time
var health_bar: ProgressBar
var pointer: Label
var pointer_box: VBoxContainer  # the pointer over its arrow, in the top column
var arrow: Polygon2D
var choices: Label
var pointer_frame := 0


func _init(the_ride) -> void:
	ride = the_ride
	name = "HUD"
	process_mode = Node.PROCESS_MODE_ALWAYS  # the pause's buttons run while the tree is paused


## The riding layer: the riders' name tags under everything, the clock top left, the speed top right, the count in the
## middle, and the two stacks with the distance and its bar in the bars' column, all in its lines, which a page takes
## down. The run picker and the pause go over it (ride_setup.gd's setup()). A secret building's find is put up here.
func build() -> void:
	riding = Control.new()
	riding.name = "Riding"
	riding.set_anchors_preset(Control.PRESET_FULL_RECT)
	riding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(riding)
	lines = Control.new()
	lines.name = "Lines"
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	riding.add_child(lines)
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
	_build_menu_lines()
	if ride.secrets:
		ride.secrets.found.connect(_on_found)
	distance = label(bars, 22, Vector2.ZERO)
	distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(BAR_W, 16)
	bars.add_child(progress)


## The HUD's two stacks (U1). Each line and bar the ride shows over the snow goes in one of them, not at a pixel
## offset of its own, so a line that gains a row pushes the rest along and nothing prints over anything: the top
## column, centred under the clock and growing down, and the bottom stack, standing on the bottom edge and growing
## up, with the bars' column centred over the key lines. The corners keep their anchors: the clock top left, the
## speed and the places top right, the count and a level-up's choices in the middle.
func _build_stacks(layer: Control) -> void:
	top_lines = VBoxContainer.new()
	top_lines.name = "TopLines"
	top_lines.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_lines.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top_lines.custom_minimum_size.x = TRICK_W  # its lines fill it and wrap, so a long name can't widen it into the corners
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
	var keys := VBoxContainer.new()  # the trick keys over the legend, spaced as one label's lines are
	keys.name = "Keys"
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_lines.add_child(keys)
	legend = label(keys, 16, Vector2.ZERO)
	legend.name = "Legend"
	legend.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	legend.text = "A/D steer or lean on a rail   W tuck/push   S brake   Space jump or leave a rail   Q boost   R checkpoint   P autopilot   Tab free camera   Esc pause"
	keys.add_theme_constant_override("separation", legend.get_theme_constant("line_spacing"))


## The two lines that show at the menu as well as on a ride, each with a home in both, which _process() fills: the bus
## prompt (U6) from the Maps autoload, and a secret building's find (U7). On a ride they are lines of the top column, under
## the trick line (build_trick() moves that first) and over a Trick run's score and the spot line, so they push those along
## rather than print over the trick line, as Maps' own label at y 70 did, or over the spot line, as the find's at a fifth of
## the screen's height did. At the menu the riding layer is down, and they stand in a column of the HUD's own layer at the
## top column's height, right of the run picker (_place_menu()), where the find once printed over the picker's right edge.
## All are TRICK_W wide at most and wrap. The find reads as one line at the bus prompt's size; on secrets.gd's layer it was
## two at 34 px, which in the column would push it down into the middle line with every line in it at its longest.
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


## A secret building found (scripts/secrets.gd's found): its banner for FIND_S, on a ride or at the menu.
func _on_found(id: String) -> void:
	find_text = "You found the %s. It is on the run list now." % ride.secrets.name_of(id)
	find_until = Engine.get_physics_frames() + int(FIND_S * Engine.physics_ticks_per_second)


## Whether a page covers the screen: a Control of PAGES under this HUD that shows. The HUD's lines go down while one does.
func covered() -> bool:
	for page in get_tree().get_nodes_in_group(PAGES):
		if page is CanvasItem and page.visible and is_ancestor_of(page):
			return true
	return false


## The bus prompt, read from the Maps autoload rather than written by it: Maps is kept across a bus ride and this HUD isn't.
## As an autoload it works out the stop each frame before the map's nodes run. In the top column while the riding layer is
## up, else in the menu's column (_build_menu_lines()); and a find the same way. The lines of both go down while a page
## covers the screen (covered()).
func _process(_delta: float) -> void:
	if bus_line == null:
		return
	var up := not covered()
	lines.visible = up
	menu_lines.visible = up and not riding.visible
	var line: String = ride.maps.prompt() if ride.maps else ""
	var find := find_text if Engine.get_physics_frames() < find_until else ""
	for pair: Array in [[bus_line, menu_bus_line, line], [find_line, menu_find_line, find]]:
		for l: Label in pair.slice(0, 2):
			l.text = pair[2]
			l.visible = pair[2] != ""
	if menu_lines.visible:
		_place_menu()


## The menu's column: at the top column's height, centred in the room right of the run picker, MENU_GAP from the picker and
## from the screen's edge, and TRICK_W wide at most. The picker keeps its place while hidden (the free camera's view, a
## heli's flight), so the column does too.
func _place_menu() -> void:
	if ride.picker == null:
		return
	var left: float = ride.picker.get_global_rect().end.x + MENU_GAP
	var right: float = menu_lines.get_viewport_rect().size.x - MENU_GAP
	var w := minf(TRICK_W, right - left)
	menu_lines.position = Vector2((left + right - w) / 2.0, top_lines.offset_top)
	menu_lines.size = Vector2(w, 0.0)


## A HUD label: outlined, at size px, at pos in parent, and letting the mouse through.
static func label(parent: Node, size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## The line under the clock: the tricks while in the air, then for a moment how the landing went. It is TRICK_W wide and
## a longer one wraps; it keeps two lines' room, so what is under it stays put while one comes and goes. The trick keys
## go over the legend.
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
	trick_keys.text = trick_keys_text()


## The heat's places, under the speed.
func build_positions() -> void:
	positions = label(lines, 26, Vector2.ZERO)
	positions.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	positions.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	positions.offset_left = -420
	positions.offset_right = -24
	positions.offset_top = 76


## The trick keys for the profile the rider is on; a deck with no bindings adds its own.
func trick_keys_text() -> String:
	var profile: Resource = ride.profile
	var keys := "In the air: J/L spin   I/K flip   Shift grab (+W %s, +S %s, else %s)   E ride a wall   C web" % [
			profile.grab_tuck.to_lower(), profile.grab_brake.to_lower(), profile.grab_plain.to_lower()]
	if profile.deck_free:
		keys += "\nU kickflip   O heelflip   M pop shove-it   N 360 shove-it (U+N a 360 flip)   On the snow: Shift manual (+W nose)"
	if profile.skins_path != "":
		keys += "\nT skins on or off: W walks uphill"
	if ride.free_ride_mode.session:
		keys += "\nFree-ride: G map   H heli   F out of the bindings: W/S walk, A/D turn, Space mantle or take a wall"
	return keys


## The HUD's trick keys, again whenever the profile or the free-ride they depend on changes.
func show_trick_keys() -> void:
	if trick_keys:
		trick_keys.text = trick_keys_text()


## A line under the clock for a moment, where the tricks' go: 2.5 s, or seconds.
func say(what: String, seconds := 2.5) -> void:
	trick_text = what
	trick_until = Engine.get_physics_frames() + int(seconds * Engine.physics_ticks_per_second)


func update_trick() -> void:
	var rider: CharacterBody3D = ride.rider
	var names: Array = rider.air_tricks()
	# By Rider.mode(). Down and sunk have no line of their own: they show the crash's, or the air's tricks. Before mode() a
	# rider sunk on skins read "On skins" until it was put back, and one that crashed on a web "Web" for that frame.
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


## W held up a rise in a free-ride with the step-up's budget spent: it only holds the rider there.
func _climbed_out() -> bool:
	var rider: CharacterBody3D = ride.rider
	return ride.free_ride_mode.session != null and not ride.on_foot and rider.on_snow and rider.tuck and rider.climb_left <= 0.0 \
			and rider.heading.dot(rider.ground_normal) < -0.05 and rider.velocity.length() < Rider.WALK_V


## How a landing went, with what the judges paid for it (scoring.gd's landed()).
func landed(l: Dictionary, paid: int) -> void:
	if l.result == "clean" and l.tricks.is_empty():
		return
	var what: String = {"clean": "Landed", "hard": "Hard landing", "stumble": "Stumbled", "crash": "Crashed"}[l.result]
	var tricks := ": " + " + ".join(PackedStringArray(l.tricks)) if not l.tricks.is_empty() else ""
	var why: String = {"tilted": ", not upright", "sideways": ", sideways", "deck": ", off the deck", "efh": ", too hard", "edge": " on the wall's edge"}.get(l.why, "")
	say("%s%s   EFH %.1f m%s%s" % [what, tricks, l.efh, why, ride.scoring.paid_line(paid)])


func wall_rode(w: Dictionary, paid: int) -> void:
	say("%s   %.0f m along, %.1f m up%s" % [w.name, w.distance_m, w.height_m, ride.scoring.paid_line(paid)])


func grinded(g: Dictionary, paid: int) -> void:
	var how: String = {"balance": ", lost balance", "slow": ", out of speed", "blocked": ", blocked"}.get(g.end, "")
	say("Grind %d m%s%s" % [roundi(g.length_m), how, ride.scoring.paid_line(paid)])


func manualled(m: Dictionary, paid: int) -> void:
	say("%s %.1f s%s" % [m.name, m.s, ride.scoring.paid_line(paid)])


func swung(w: Dictionary) -> void:
	if w.s < Rider.WALL_RIDE_MIN_S:  # a tap, as for a wall ride
		return
	say("Web %.1f s   top %d km/h" % [w.s, roundi(w.top_v * 3.6)])


func crashed(c: Dictionary) -> void:
	if c.why == "wall":
		say("Crashed into a wall at %d km/h" % roundi(c.into * 3.6))


## A run on a line, or an event's stage on one: its name, or the event's and the stage's, and the clock, or a Trick run's
## name alone; the speed.
func run_line(title: String) -> void:
	top.text = "%s: Trick" % ride.course.name if ride.trick_run else "%s   %s" % [title, time(ride.clock)]
	speed.text = "%d km/h" % roundi(ride.rider.velocity.length() * 3.6)


## How far: through a slalom's gates, or along the line (a freeride's face writes its own, scripts/freeride_ride.gd).
func progress_line() -> void:
	var auto := "   autopilot" if ride.autopilot else ""
	var course = ride.course
	if not course.gates.is_empty():
		progress.value = 100.0 * ride.s / course.length
		distance.text = "gate %d of %d%s%s" % [mini(ride.next_gate + 1, course.gates.size()), course.gates.size(),
				"   missed %d: this run won't count" % ride.missed if ride.missed > 0 else "", auto]
	else:
		progress.value = 100.0 * ride.s / course.length
		distance.text = "%.2f / %.2f km%s" % [ride.s / 1000.0, course.length / 1000.0, auto]


## The bar and the line on the mat: the shots fired of the bout's.
func shots(fired: int) -> void:
	progress.value = 100.0 * fired / Biathlon.SHOTS
	distance.text = "%d of %d shots%s" % [fired, Biathlon.SHOTS, "   autopilot" if ride.autopilot else ""]


## The gap to the ghost of the best run, where there is one to measure.
func ghost_gap() -> void:
	var behind: float = ride.ghosts.gap(ride.s, ride.clock)
	if behind < INF:
		distance.text += "   %+.1f s on your best" % behind


static func time(t: float) -> String:
	if t == INF:
		return "-"
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


## A timed run's result: its time and category, the best of that category it is measured against, and the difference.
static func results_line(t: float, prev: float, missed: int, assists := []) -> String:
	var shown := time(t) + Bests.tag(assists)
	if missed > 0:
		return "%s   missed %d gates: it doesn't count" % [shown, missed]
	if prev == INF:
		return "%s   best!" % shown
	if t < prev:
		return "%s   best by %.2f, was %s" % [shown, prev - t, time(prev)]
	return "%s   best %s   +%.2f" % [shown, time(prev), t - prev]


## A free-ride's lines: the clock, the effort on the bar, how far it has gone or the walker's state, and the heart.
func update_free_ride() -> void:
	var free_ride = ride.free_ride_mode.session
	var rider: CharacterBody3D = ride.rider
	top.text = "Free-ride   %s" % time(ride.clock)
	speed.text = "%d km/h" % roundi(ride.free_ride_mode.free_body().velocity.length() * 3.6)
	progress.value = 100.0 * inverse_lerp(Biathlon.HR_REST, Biathlon.HR_MAX, free_ride.heart.bpm)  # the bar is the effort
	distance.text = "%s   G: map" % ride.walker.status() if ride.on_foot else "%.1f km ridden%s%s   F: step out   G: map%s" % [free_ride.ridden_m / 1000.0,
			"   step-up %.0f m" % maxf(rider.climb_left, 0.0) if rider.climb_left < rider.climb_budget else "",
			"   autopilot" if ride.autopilot else "", "   H: heli" if ride.heli_open else ""]
	positions.text = "%d bpm" % roundi(free_ride.heart.bpm)


## The biathlon's lines once the rest are written: the heart rate and the bout, under the speed, and the shooting keys and
## the sight on the mat.
func update_biathlon(race) -> void:
	var lines := ["%d bpm" % roundi(race.heart.bpm)]
	if race.phase == Biathlon.Race.Phase.SHOOT:
		var marks := ""
		for d in race.bank.down:
			marks += "o" if d else "X"
		lines.append("%s  %s" % [race.stance().capitalize(), marks])
		trick.text = "A/D W/S aim   Shift hold breath   Space fire"
	elif race.penalty_total > 0:
		lines.append("%d penalty lap%s" % [race.penalty_total, "" if race.penalty_total == 1 else "s"])
	positions.text = "\n".join(PackedStringArray(lines))
	if reticle:
		reticle.visible = ride.state == ride.State.SHOOT


## The sight in the middle of the riding layer, made the first time the rider is on the mat.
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


## The health bar under the XP bar, in the bars' column; the pointer to the nearest start and its arrow under the trick
## line; the level-up's choices in the middle.
func _build_survival() -> void:
	survival_hud = Control.new()
	survival_hud.name = "SurvivalHUD"
	survival_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	survival_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(survival_hud)
	health_bar = ProgressBar.new()
	health_bar.name = "HealthBar"
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(BAR_W, 20)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.8, 0.15, 0.15)
	health_bar.add_theme_stylebox_override("fill", fill)
	bars.add_child(health_bar)
	pointer_box = VBoxContainer.new()
	pointer_box.name = "Pointer"
	pointer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_lines.add_child(pointer_box)
	top_lines.move_child(pointer_box, trick.get_index() + 1)  # under the trick line, over the toasts
	pointer = label(pointer_box, 24, Vector2.ZERO)
	pointer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pointer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0.0, -18.0), Vector2(12.0, 12.0), Vector2(0.0, 5.0), Vector2(-12.0, 12.0)])
	arrow.color = Color(1.0, 0.9, 0.3)
	arrow.position = Vector2(20.0, 20.0)  # the middle of its box, which holds it at any turn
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
	choices.grow_horizontal = Control.GROW_DIRECTION_BOTH  # a choice wider than 1000 px stays centred


## The survival's parts of the HUD, shown or hidden together: its own layer, and its bar and pointer in the stacks.
func show_survival(on: bool) -> void:
	if survival_hud:
		survival_hud.visible = on
		health_bar.visible = on
		pointer_box.visible = on


## A survival's lines from its run r (Survival.Run): the clock to the swarm, the level and kills, the health, the weapons,
## the pointer and a level-up's choices.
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
	var lines := []
	for i in r.offer.size():
		var c: Dictionary = r.offer[i]
		lines.append("%d  %s %s: %s" % [i + 1, c.name, "new" if c.level == 1 else "level %d" % c.level, c.text])
	choices.text = "" if lines.is_empty() else "Level up (%.0f s)\n%s" % [ceilf(r.offer_left), "\n".join(PackedStringArray(lines))]


## The HUD's pointer: the nearest start not under way, its name, how far and which way. R2's overlay
## comes later.
func _point_at_start(r) -> void:
	var rider: CharacterBody3D = ride.rider
	var near: Dictionary = r.nearest_start(rider.global_position)
	pointer.visible = not near.is_empty()
	arrow.visible = not near.is_empty()
	if near.is_empty():
		return
	var turn: float = rider.heading.signed_angle_to(near.dir, Vector3.UP)  # + to the left
	arrow.rotation = -turn
	pointer.text = "%s, %.0f m %s" % [near.name, near.m, way_to(turn)]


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


## 7:32, for the run's clock.
static func clock_text(t: float) -> String:
	var whole := maxi(ceili(t), 0)
	return "%d:%02d" % [whole / 60, whole % 60]
