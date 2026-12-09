extends PanelContainer
## The run picker (task P3, out of scripts/ride.gd): the panel over the map when nothing is ridden, with the free-ride's
## start, the rider picker, the events by venue over the runs and the buses, and the settings and controls pages. It starts
## what is picked through the ride's own calls (start_run(), start_trick(), start_event(), start_free_ride(),
## pick_rider()) and moves nothing itself, so a change here needs no ride review (docs/OVERNIGHT.md, Review).

const Events = preload("res://scripts/events.gd")
const Biathlon = preload("res://scripts/biathlon.gd")
const Survival = preload("res://scripts/survival.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Bests = preload("res://scripts/bests.gd")
const Hud = preload("res://scripts/hud.gd")
const Net = preload("res://scripts/net.gd")

## Trail-map marks in front of a ski area's runs (course.gd rating).
const RATING_MARK := {"green": "● ", "blue": "■ ", "black": "◆ ", "double": "◆◆ "}
## A line of a row's results under its first line, in from it, so the first line stays the run or the event and a
## result breaks across two lines only when a line of them is wider than the row (task U2): a line for each category,
## clean then assisted, with a run's best, or an event's bests and its medal, in it.
const UNDER := "\n      "
## The results the picker shows of each event format, in the order its button shows them: the keys the picker read
## before U2. The modes keep more (a cross's qualification_s, a race's time_s, a survival's level) that it doesn't show.
const KEPT := {"banked_slalom": ["time_s"], "timed": ["time_s"], "cross": ["place"], "race": ["place"], "slopestyle": ["score"],
		"big_air": ["score"], "freeride": ["score", "time_s"], "biathlon": ["time_s"], "survival": ["survived_s"]}
## Words a row reads as one that hold no figure, kept on one line by whole(): the biathlon's two stances.
const WHOLE := ["prone and standing"]
## A lone space between a figure and the word beside it, which whole() makes a no-break one.
static var _beside_figure := RegEx.create_from_string("(?<=\\d) (?=\\S)|(?<=\\S) (?=\\d)")

var ride                      # scripts/ride.gd
var box: VBoxContainer        # the panel's column: the title, then each row under it
var title: Label
var scroll: ScrollContainer   # the events over the runs and the buses
var event_list: VBoxContainer
var menu_list: VBoxContainer
var _riders: HBoxContainer    # one toggle per profile
var _closed_riders: Label     # in Career, the profiles still closed and the medal that opens each (task Q2)
var _skins_entry: Button      # the free-ride's start on skins
## Each fold's state by key ("races_seattle", "bus_stevens"): true once the player opens it. Kept through a refill
## of the list (a rider pick, back from a run); a new map starts with every fold closed.
var _folds_open := {}


func _init(the_ride) -> void:
	ride = the_ride
	set_anchors_preset(Control.PRESET_CENTER_LEFT)
	offset_left = 40
	offset_top = -380
	offset_bottom = 380


## The panel's rows, under the HUD it was added to: the title with the Career and Free switch, the career's note, the
## free-ride's start, the rider picker, the events over the runs (scrolled together), the help line and the settings.
## ride.gd adds the controls page's button after these (ride_pause.gd's build(), add_controls()). The scroll goes up and
## down only: every row in it wraps its text to the scroll's width (_wraps()), so none is wider than the panel, and nothing
## sits past its edge (task U2).
func build() -> void:
	box = VBoxContainer.new()
	add_child(box)
	var top := HBoxContainer.new()
	top.name = "TitleRow"
	box.add_child(top)
	title = Label.new()
	title.text = "Skiattle: pick a run"
	title.add_theme_font_size_override("font_size", 34)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # a long map's name wraps beside the switch, not past the panel
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_add_mode_switch(top)
	if ride.career.note != "":
		var note := Label.new()
		note.name = "CareerNote"
		note.text = ride.career.note
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 760.0  # the runs' width: a wrapping label has no width of its own
		note.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
		box.add_child(note)
	_add_free_ride_entry()
	_build_riders()
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 640)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var lists := VBoxContainer.new()  # the events over the runs, scrolled together
	lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lists)
	event_list = VBoxContainer.new()
	lists.add_child(event_list)
	menu_list = VBoxContainer.new()
	menu_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lists.add_child(menu_list)
	var help := Label.new()
	help.text = "1-9, 0 or click to ride.   Right mouse looks, WASD/QE flies, Shift is faster."
	box.add_child(help)
	var pages := HBoxContainer.new()
	pages.name = "PagesRow"
	box.add_child(pages)
	_add_settings_entry(pages)
	_add_multiplayer_entry(pages)


## The switch at the end of the title row (task Q2): Career, where the buses and the profiles open by the goals
## (scripts/goals.gd), and Free, where everything is open, as SSX Tricky's World Circuit and Single Event [MAN-T]. Kept
## with the rider pick (ride.gd's set_career_mode()).
func _add_mode_switch(row: HBoxContainer) -> void:
	var group := ButtonGroup.new()
	for career in [true, false]:
		var b := Button.new()
		b.name = "Mode_%s" % ("career" if career else "free")
		b.text = "Career" if career else "Free"
		b.tooltip_text = "Goals open the buses and the riders" if career else "Every bus and rider open"
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = ride.progression.career_mode == career
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(ride.set_career_mode.bind(career))
		row.add_child(b)


## A button over the rider picker: pick a start on the map, then ride; and beside it the same, on skins, for a plank
## with them (shown_rider() keeps it so).
func _add_free_ride_entry() -> void:
	var row := HBoxContainer.new()
	row.name = "FreeRideRow"
	var b := Button.new()
	b.name = "FreeRideButton"
	b.text = "Free-ride: pick a start on the map"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(pick_free_ride_start)
	row.add_child(b)
	_skins_entry = Button.new()
	_skins_entry.name = "FreeRideSkins"
	_skins_entry.text = "On skins"
	_skins_entry.tooltip_text = "Start walking uphill on skins; T changes back to ride"
	_skins_entry.add_theme_font_size_override("font_size", 22)
	_skins_entry.pressed.connect(pick_free_ride_start.bind(true))
	_skins_entry.disabled = ride.profile == null or ride.profile.skins_path == ""
	row.add_child(_skins_entry)
	box.add_child(row)


func pick_free_ride_start(skins := false) -> void:
	visible = false
	if ride.free_cam:
		ride.free_cam.set_process(false)  # its WASD would fly it about under the map's cursor
	ride.free_ride_mode.map_overlay().pick(_free_ride_picked.bind(skins), _free_ride_not_picked)


func _free_ride_picked(p: Dictionary, skins := false) -> void:
	ride.free_ride_mode.start_free_ride(Vector3(p.x, 0.0, p.z), p.mark.get("dir", Vector3.ZERO), skins)


func _free_ride_not_picked() -> void:
	visible = true
	if ride.free_cam:
		ride.free_cam.set_process(true)


## The rider picker over the runs: one toggle per profile (Rider_ski, Rider_snowboard), the one the
## rider is on pressed; under it, in Career, the profiles still closed and the medal that opens each (shown_rider()).
func _build_riders() -> void:
	_riders = HBoxContainer.new()
	_riders.name = "RiderPicker"
	var l := Label.new()
	l.text = "Ride on:  "
	l.add_theme_font_size_override("font_size", 20)
	_riders.add_child(l)
	var group := ButtonGroup.new()
	for p in ride.profiles:
		var b := Button.new()
		b.name = "Rider_%s" % p.kind
		b.text = p.name
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = p == ride.profile
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(ride.pick_rider.bind(p.kind))
		_riders.add_child(b)
	box.add_child(_riders)
	_closed_riders = Label.new()
	_closed_riders.name = "ClosedRiders"
	_closed_riders.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_closed_riders.custom_minimum_size.x = 760.0  # the runs' width, as the career's note
	_closed_riders.add_theme_font_size_override("font_size", 18)
	box.add_child(_closed_riders)
	shown_rider()


## The profile ride.gd's pick_rider() just put the rider on: its toggle pressed, a closed profile's greyed, and the start on
## skins for a plank with them. In Career the line under them names each closed profile and the medal that opens it.
func shown_rider() -> void:
	var closed := []  # [medals it needs, what the line says], the first to open first
	for b in _riders.get_children():
		if b is Button:
			var kind := String(b.name).trim_prefix("Rider_")
			b.set_pressed_no_signal(kind == ride.profile.kind)
			b.disabled = not ride.progression.profile_open(kind)
			if b.disabled:
				closed.append([ride.progression.medals_for(kind), "the %s: %s" % [b.text.to_lower(), ride.progression.profile_goal(kind)]])
	closed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_closed_riders.text = "Closed in Career: %s." % "; ".join(PackedStringArray(closed.map(func(c: Array) -> String: return c[1]))) \
			if not closed.is_empty() else ""
	_closed_riders.visible = not closed.is_empty()
	for b in box.get_node("TitleRow").get_children():
		if b is Button:
			b.set_pressed_no_signal(b.name == "Mode_%s" % ("career" if ride.progression.career_mode else "free"))
	_skins_entry.disabled = ride.profile.skins_path == ""


## A Settings button under the runs, opening the graphics settings (scripts/settings.gd, the Settings
## autoload) in place of the run picker.
func _add_settings_entry(row: HBoxContainer) -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings == null:
		return
	var screen: Control = settings.make_screen()
	ride.hud.add_child(screen)
	var b := Button.new()
	b.name = "SettingsButton"
	b.text = "Settings: graphics and sound"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		page(true)
		screen.open())
	screen.closed.connect(func() -> void:
		page(false)
		b.grab_focus())
	row.add_child(b)


## A Multiplayer button beside the settings, on a map with the multiplayer heat's course (task M1): the lobby
## (scripts/lobby.gd) in the picker's place. On the settings' row, as a row more put the Controls button under a
## 1080-pixel screen's edge.
func _add_multiplayer_entry(row: HBoxContainer) -> void:
	var e: Array = ride.events_data.get("events", []).filter(func(x: Dictionary) -> bool: return x.id == Net.EVENT)
	if e.is_empty() or ride.course_named(e[0].get("course", "")) == null:
		return
	var b := Button.new()
	b.name = "MultiplayerButton"
	b.text = "Multiplayer: the %s" % e[0].name
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void: ride.lobby.open())
	row.add_child(b)


## The button to the controls page (scripts/controls_page.gd), last under the runs. ride.gd's pause opens the same page,
## and its closing goes back to whichever opened it.
func add_controls(controls_page: Control) -> Button:
	var b := Button.new()
	b.name = "ControlsButton"
	b.text = "Controls"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		page(true)
		controls_page.open(ride.hud.trick_keys_text()))
	box.add_child(b)
	return b


## A page over the run picker, the controls or the settings, open or closed: the picker hidden under it, and the free
## camera parked, as the page takes the keys but not the WASD and QE the camera polls (task I6). Closed in MENU, both
## come back.
func page(open: bool) -> void:
	visible = not open and ride.state == ride.State.MENU
	if ride.free_cam:
		ride.free_cam.set_process(not open and ride.state == ride.State.MENU)


## The first row's button takes the focus: a run's, or a bus when the map has no runs.
func focus_first() -> void:
	if menu_list.get_child_count() > 0:
		var first := menu_list.get_child(0)  # a run's row, or a bus when the map has no runs
		(first.get_child(0) if first is HBoxContainer else first).grab_focus.call_deferred()


## The run buttons, with the best time on the rider picked, then the buses, each with the fold of the events it
## goes to (Fold_bus_<key>) under it. The rider picker over them is brought up to date too: a medal since it was last
## shown may have opened a profile (scripts/goals.gd).
func fill_runs() -> void:
	for b in menu_list.get_children():
		menu_list.remove_child(b)  # out of the list now, so the new buttons keep their names
		b.queue_free()
	shown_rider()
	fill_events()
	var courses: Array = ride.courses
	for i in courses.size():
		var c = courses[i]
		var b := _wraps(Button.new())
		var key := "%d  " % ((i + 1) % 10) if i < 10 else "    "
		b.text = whole("%s%s%s   %.0f m drop, %.1f km%s%s" % [key, RATING_MARK.get(c.rating, ""), c.name,
				c.points[0].y - c.points[-1].y, c.length / 1000.0, ride.spot_book.run_text(c), Bests.line(ride.best, ride.timed_ride.best_key(c), _shown_time, UNDER)])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16 if c.kind == "fall line" or c.kind == "" else 22)
		b.pressed.connect(ride.start_run.bind(c))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()  # the timed run, and its Trick variant beside it
		row.add_child(b)
		row.add_child(_trick_button(c))
		menu_list.add_child(row)
	var maps: Node = ride.maps
	if maps:
		var where: String = ride.get_parent().get_meta("title", "Seattle")
		title.text = "Skiattle: %s: pick a run" % where
		var behind := bus_venues()
		for r in maps.departures():
			var b := _wraps(Button.new())
			b.name = "Bus_%s" % r.key
			var closed: String = ride.route_closed(r)  # in Career, the goals that open it (scripts/goals.gd)
			b.text = whole("Bus to %s%s\n    %s%s" % [r.title, "   (closed)" if closed != "" else "", maps.describe(r),
					"\n    " + closed.replace("\n", "\n    ") if closed != "" else ""])
			b.disabled = closed != ""
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 18)
			b.pressed.connect(maps.board.bind(r))
			menu_list.add_child(b)
			if behind.has(r.key):
				_add_bus_fold(r.key, behind[r.key])


## A run's Trick button, with its best scores and their medals, each on a line of its own under "Trick". It doesn't wrap:
## its lines are short, so it keeps the width of the longest and the run's button beside it wraps in the rest.
func _trick_button(c) -> Button:
	var b := Button.new()
	b.name = "Trick"
	b.text = "Trick" + Bests.line(ride.best, Scoring.best_key(ride.timed_ride.best_key(c)), func(top: float, _cat: String) -> String:
		var medal := Events.medal_for_score(top, Scoring.medals_for(c.length))
		return Scoring.comma(int(top)) + (" %s" % medal.capitalize() if medal != "" else ""), "\n")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(ride.timed_ride.start_trick.bind(c))
	return b


## The events over the runs: this map's first, by venue, as buttons Event_<id>, those not built yet greyed with the
## reason. A venue's races (format "race") fold under one heading, closed at first. The other maps' events are
## under the runs, each behind the fold beside its bus (bus_venues); with no buses they stay here, greyed "by bus".
func fill_events() -> void:
	for c in event_list.get_children():
		event_list.remove_child(c)
		c.queue_free()
	if ride.events_data.get("events", []).is_empty():
		return
	var venues := _event_venues()
	var behind: Array = []
	for vs in bus_venues().values():
		behind += vs
	event_list.add_child(_heading("Events"))
	for v in venues:
		if not v in behind:
			_add_venue(event_list, v)
	event_list.add_child(_heading("Runs: timed, or Trick beside each"))


## The venues with events: this map's first, then the others as events.json lists them.
func _event_venues() -> Array:
	var venues: Array = [_map_key()]
	for e in ride.events_data.get("events", []):
		if not e.venue in venues:
			venues.append(e.venue)
	return venues


func _map_key() -> String:
	return String(ride.get_parent().get_meta("map_key", "seattle"))


## Which other maps' events go behind which bus, {route key: [venues]}: a map's behind the bus to it, and on a map
## with only one bus out (a ski area's, back to Seattle) every other map's behind that one, each under its venue's
## name. A map no bus here goes to stays over the runs, and so does every other map's with no Maps autoload.
func bus_venues() -> Dictionary:
	var out := {}
	if ride.maps == null:
		return out
	var keys: Array = ride.maps.departures().map(func(r: Dictionary) -> String: return r.key)
	for v in _event_venues().slice(1):
		var k = v if v in keys else (keys[0] if keys.size() == 1 else null)
		if k != null:
			out[k] = out.get(k, []) + [v]
	return out


## Venue v's events into a_box, under its name if named: a button each (one per rider for an event with riders of its
## own), then its races in one fold. Returns every event button it added, the folded ones too.
func _add_venue(a_box: VBoxContainer, v: String, named := true) -> Array:
	var at: Array = ride.events_data.get("events", []).filter(func(e): return e.venue == v)
	if at.is_empty():
		return []
	if named:
		a_box.add_child(_heading("  %s" % _venue_name(v), 18))
	var shown: Array = []
	var races: Array = []
	for e in at:
		for b in _event_buttons(e, v):
			if e.format == "race":
				races.append(b)
			else:
				a_box.add_child(b)
				shown.append(b)
	if not races.is_empty():
		var items := VBoxContainer.new()
		for b in races:
			items.add_child(b)
		a_box.add_child(_fold("races_%s" % v, "Races", items, races))
	return shown + races


func _venue_name(v: String) -> String:
	return String(ride.events_data.get("venues", {}).get(v, v))


## Event e's buttons at venue v: one, or one per rider of its own ("riders", the default first), each with its own
## results under its format; greyed with the reason it can't be ridden from here.
func _event_buttons(e: Dictionary, v: String) -> Array:
	var why := ""
	if v != _map_key():
		why = "by bus"
	elif e.get("needs", "") != "":
		why = "%s builds it" % e.needs
	elif ride.course_named(e.get("course", "")) == null:
		why = "its run isn't on this map"
	var out: Array = []
	for kind: String in e.get("riders", [""]):
		var id: String = ride.career_id(e, kind)
		var b := _wraps(Button.new())
		b.name = "Event_%s" % id
		var held := why if why != "" or kind == "" or ride.progression.profile_open(kind) else \
				"the %s: %s" % [kind, ride.progression.profile_goal(kind)]  # an event's own rider the goals keep closed
		b.text = whole("    %s   %s%s%s" % [e.name, event_line(e, kind), "   (%s)" % held if held != "" else "", event_results(e, kind)])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = held != ""
		b.pressed.connect(ride.start_event.bind(e, kind))
		b.set_meta("career_id", id)
		out.append(b)
	return out


## Under bus `key`'s button: the events of the venues it goes to, in a fold of their own, so pressing the bus still
## boards it. One venue goes in unnamed (the bus names it); a ski area's one bus holds each under its name.
func _add_bus_fold(key: String, venues: Array) -> void:
	var items := VBoxContainer.new()
	var buttons: Array = []
	for v in venues:
		buttons += _add_venue(items, v, venues.size() > 1)
	if buttons.is_empty():
		return
	var names := PackedStringArray(venues.map(_venue_name))
	var at := names[0] if names.size() == 1 else "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]
	var fold := _fold("bus_%s" % key, "Events at %s, by bus" % at, items, buttons)
	fold.get_node("Toggle").add_theme_font_size_override("font_size", 18)
	menu_list.add_child(fold)


## A fold named Fold_<key>: a toggle over items, closed at first and after that as the player left it. The toggle
## reads "▸ <title>: <buttons>" and the medals held in them, so a closed fold hides no result.
func _fold(key: String, fold_title: String, items: VBoxContainer, buttons: Array) -> VBoxContainer:
	var fold := VBoxContainer.new()
	fold.name = "Fold_%s" % key
	var open: bool = _folds_open.get(key, false)
	var t := _wraps(Button.new())
	t.name = "Toggle"
	t.toggle_mode = true
	t.button_pressed = open
	t.alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.add_theme_font_size_override("font_size", 20)
	var said := "%s: %d%s" % [fold_title, buttons.size(), _medals_held(buttons)]
	t.text = whole("    %s %s" % ["▾" if open else "▸", said])
	fold.add_child(t)
	items.name = "Items"
	items.visible = open
	fold.add_child(items)
	t.toggled.connect(func(on: bool) -> void:
		_folds_open[key] = on
		items.visible = on
		t.text = whole("    %s %s" % ["▾" if on else "▸", said]))
	return fold


## The medals held in these event buttons, the best of each button's clean and assisted ones: "   Gold 1, Bronze 2",
## or "" for none.
func _medals_held(buttons: Array) -> String:
	var order := ["gold", "silver", "bronze"]
	var n := [0, 0, 0]
	for b in buttons:
		var id: String = b.get_meta("career_id")
		var best := order.size()
		for k in [id, Bests.key_in(id, Bests.ASSISTED)]:
			var i := order.find(ride.career.medals.get(k, ""))
			if i >= 0:
				best = mini(best, i)
		if best < order.size():
			n[best] += 1
	var held := PackedStringArray()
	for i in order.size():
		if n[i] > 0:
			held.append("%s %d" % [order[i].capitalize(), n[i]])
	return "   " + ", ".join(held) if not held.is_empty() else ""


func _heading(text: String, size := 22) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	return l


## A button in the scroll: its text wraps at the width the scroll gives it, so the button asks for no width of its own
## and its row can't push the scroll past the panel (task U2). Its text goes through whole() as it is written.
static func _wraps(b: Button) -> Button:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return b


## A wrapping row's text with each count kept on one line (task U7): every lone space between a figure and the word
## beside it, and those in WHOLE's phrases, made no-break spaces, which the text server doesn't wrap at. So "spots 0 of 2",
## "1.2 km" and "16 riders" stay whole at any width and on any map, and a row wraps at the runs of spaces that part what it
## lists, or between words, as before. At 760 px U2's frames parted "spots 0 of / 2" and "prone and / standing"; widening the
## panel (805 px was asked) would only move such wraps to other names.
static func whole(text: String) -> String:
	for phrase: String in WHOLE:
		text = text.replace(phrase, phrase.replace(" ", " "))
	return _beside_figure.sub(text, " ", true)


## An event's format, for the menu: its button's first line. kind: the rider of its own it is ridden on, if any.
func event_line(e: Dictionary, kind := "") -> String:
	match e.format:
		"banked_slalom":
			return "on %s, the faster of 2 runs" % ("skis" if kind == "ski" else "the %s" % kind)
		"timed":
			return "timed, %.2f km" % (event_m(e) / 1000.0)
		"cross":
			return "cross, %d riders, %.2f km" % [int(ride.events_data.get("cross_field", {}).get("riders", 16)), event_m(e) / 1000.0]
		"race":
			return "race, %d rivals, %.2f km" % [ride.events_data.get("race_rivals", []).size(), event_m(e) / 1000.0]
		"slopestyle":
			return "slopestyle, best of 2, %.2f km" % (event_m(e) / 1000.0)
		"big_air":
			return "big air, best 2 of 3 different tricks"
		"freeride":
			return "freeride, gate to arch"
		"biathlon":
			return "biathlon, %d loops of %.2f km, prone and standing" % [Biathlon.LOOPS, _line_m(e.loop) / 1000.0]
		"survival":
			return "survival, %d:00 then the swarm" % int(Survival.TIMER_S / 60.0)
	return e.format


## Event e's results in the career, a line (UNDER) for each category held: its bests in KEPT's order, then its medal,
## "      clean best 3rd   Bronze clean". "" for none.
func event_results(e: Dictionary, kind := "") -> String:
	var id: String = ride.career_id(e, kind)
	var b: Dictionary = ride.career.best.get(id, {})
	var out := ""
	for cat in Bests.CATEGORIES:
		var said: Array = KEPT.get(e.format, []).map(func(key: String) -> String: return Bests.text(b, key, cat, _shown_for(key, b)))
		said.append(ride.career.medal_text(id, cat))
		said = said.filter(func(s: String) -> bool: return s != "")
		if not said.is_empty():
			out += UNDER + "   ".join(PackedStringArray(said))
	return out


## How a best under key reads; a survival's with the kills of the same ride, from book b.
func _shown_for(key: String, b: Dictionary) -> Callable:
	match key:
		"time_s":
			return _shown_time
		"place":
			return _shown_place
		"score":
			return _shown_score
	return func(t: float, cat: String) -> String:
		return "%s, %d kills" % [Hud.time(t), int(Bests.read(b, "kills", cat, 0))]


func _shown_time(t: float, _cat: String) -> String:
	return Hud.time(t)


func _shown_place(place: float, _cat: String) -> String:
	return Events.ordinal(int(place))


func _shown_score(score: float, _cat: String) -> String:
	return "%.2f" % score


func _line_m(xz: Array) -> float:
	var total := 0.0
	for i in xz.size() - 1:
		total += Vector2(xz[i][0], xz[i][1]).distance_to(Vector2(xz[i + 1][0], xz[i + 1][1]))
	return total


## Metres along the line event e rides; its length_m (events.json) when its course isn't on this map.
func event_m(e: Dictionary) -> float:
	var c = ride.course_named(e.get("course", ""))
	return float(e.get("length_m", 0.0)) if c == null else float(e.get("s1_m", c.length)) - float(e.get("s0_m", 0.0))
