extends PanelContainer
## Main menu panel displayed over the map when no ride is active.
##
## Presents the Career/Free mode toggle, free-ride start buttons, rider profile
## picker, scrollable list of events, timed and Trick runs, bus routes to other
## maps, and navigation buttons for Settings, Multiplayer, and Controls. All
## rows inside the scroll container wrap cleanly within the panel width using
## `whole()` so numeric counts and key phrases never break across lines.

## Event definitions and ordinal/medal helpers.
const Events = preload("res://scripts/events.gd")
## Biathlon rules script referenced for loop counts.
const Biathlon = preload("res://scripts/biathlon.gd")
## Survival rules script referenced for timer length.
const Survival = preload("res://scripts/survival.gd")
## Trick scoring helpers for best keys, commas, and medal thresholds.
const Scoring = preload("res://scripts/scoring.gd")
## Personal best category formatting helpers.
const Bests = preload("res://scripts/bests.gd")
## HUD script referenced for `Hud.time()`.
const Hud = preload("res://scripts/hud.gd")
## Multiplayer network script referenced for `Net.EVENT`.
const Net = preload("res://scripts/net.gd")

## Trail-map difficulty prefixes prepended to ski area runs by rating key.
const RATING_MARK := {"green": "● ", "blue": "■ ", "black": "◆ ", "double": "◆◆ "}
## Indented newline prefix placing each best/medal category line beneath a row's title.
const UNDER := "\n      "
## Ordered best-record keys displayed on event buttons, keyed by event format.
const KEPT := {"banked_slalom": ["time_s"], "timed": ["time_s"], "cross": ["place"], "race": ["place"], "slopestyle": ["score"],
		"big_air": ["score"], "freeride": ["score", "time_s"], "biathlon": ["time_s"], "survival": ["survived_s"]}
## Multi-word phrases without digits kept unbroken on one line by `whole()`.
const WHOLE := ["prone and standing"]
static var _beside_figure := RegEx.create_from_string("(?<=\\d) (?=\\S)|(?<=\\S) (?=\\d)")

## Owning ride controller that launches runs, events, free-rides, and profile changes.
var ride
## Root vertical column inside the panel holding the header, controls, scroll list, and footer.
var box: VBoxContainer
## Panel title label updated with the active map's title.
var title: Label
## Vertical-only scroll container holding `event_list` above `menu_list`.
var scroll: ScrollContainer
## Container holding active-map events and headings at the top of `scroll`.
var event_list: VBoxContainer
## Container holding timed/Trick run rows and bus departures below `event_list`.
var menu_list: VBoxContainer
var _riders: HBoxContainer    # Toggle buttons for each rider profile.
var _closed_riders: Label     # Career-mode summary of locked profiles and their unlock goals.
var _skins_entry: Button      # Free-ride start button for touring on skins.
var _folds_open := {}         # Fold open/closed state by key ("races_seattle", "bus_stevens"), preserved across refills.


func _init(the_ride) -> void:
	ride = the_ride
	set_anchors_preset(Control.PRESET_CENTER_LEFT)
	offset_left = 40
	offset_top = -380
	offset_bottom = 380


## Constructs the panel's title row, Career/Free toggle, career note, free-ride
## entry, rider picker, scrollable event and run lists, help line, and page row.
func build() -> void:
	box = VBoxContainer.new()
	add_child(box)
	var top := HBoxContainer.new()
	top.name = "TitleRow"
	box.add_child(top)
	title = Label.new()
	title.text = "Skiattle: pick a run"
	title.add_theme_font_size_override("font_size", 34)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # Wraps long map titles beside the mode toggle.
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_add_mode_switch(top)
	if ride.career.note != "":
		var note := Label.new()
		note.name = "CareerNote"
		note.text = ride.career.note
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 760.0  # Matches scroll width so wrapping labels have an explicit width.
		note.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
		box.add_child(note)
	_add_free_ride_entry()
	_build_riders()
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 640)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var lists := VBoxContainer.new()  # Scrolls events and runs together.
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


## Adds the Career/Free toggle group to `row`. Career gates buses and profiles
## behind goals, while Free unlocks everything immediately.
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


## Adds the free-ride map start button and adjacent touring-skins start button.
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
	row.add_child(_skins_entry)
	box.add_child(row)


## Hides the picker, pauses free-camera movement, and opens the map overlay to
## pick a free-ride starting position (optionally starting on touring skins).
func pick_free_ride_start(skins := false) -> void:
	page(true)
	ride.free_ride_mode.map_overlay().pick(
			func(p: Dictionary) -> void:
				ride.free_ride_mode.start_free_ride(Vector3(p.x, 0.0, p.z), p.mark.get("dir", Vector3.ZERO), skins),
			page.bind(false))


## Builds the rider profile toggle row and the locked-profiles summary label.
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
	_closed_riders.custom_minimum_size.x = 760.0  # Matches scroll width so the label wraps cleanly.
	_closed_riders.add_theme_font_size_override("font_size", 18)
	box.add_child(_closed_riders)
	shown_rider()


## Synchronizes rider profile toggles, locked-profile descriptions, the
## Career/Free toggle state, and the skins start button with current ride state.
func shown_rider() -> void:
	var closed := []  # Pairs of [medals_needed, description], sorted earliest unlock first.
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


## Adds the Settings button and attaches its screen to the HUD when the Settings
## autoload is present.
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


## Adds the Multiplayer button beside Settings when the active map contains the
## multiplayer heat course.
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


## Appends the Controls button at the bottom of the panel, wired to open
## `controls_page` in place of the picker, and returns the created button.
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


## Hides or restores the run picker and free-camera polling when an overlay page
## (controls, settings, lobby, or map pick) opens or closes over the menu.
func page(open: bool) -> void:
	var show_picker: bool = not open and ride.state == ride.State.MENU
	visible = show_picker
	if ride.free_cam:
		ride.free_cam.set_process(show_picker)


## Moves deferred UI focus to the first button in `menu_list`.
func focus_first() -> void:
	if menu_list.get_child_count() > 0:
		var first := menu_list.get_child(0)  # Either a run HBoxContainer or a bus Button when no runs exist.
		(first.get_child(0) if first is HBoxContainer else first).grab_focus.call_deferred()


## Rebuilds the rider picker state, events section, timed and Trick run rows,
## and outgoing bus buttons (with folded remote venue events underneath each bus).
func fill_runs() -> void:
	for b in menu_list.get_children():
		menu_list.remove_child(b)  # Remove immediately so rebuilt buttons keep exact names.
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
		var row := HBoxContainer.new()  # Timed run button paired with its Trick variant button.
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
			var closed: String = ride.route_closed(r)
			b.text = whole("Bus to %s%s\n    %s%s" % [r.title, "   (closed)" if closed != "" else "", maps.describe(r),
					"\n    " + closed.replace("\n", "\n    ") if closed != "" else ""])
			b.disabled = closed != ""
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 18)
			b.pressed.connect(maps.board.bind(r))
			menu_list.add_child(b)
			if behind.has(r.key):
				_add_bus_fold(r.key, behind[r.key])


## Creates the non-wrapping Trick button paired beside course `c`'s timed button,
## listing best scores and earned medals on separate lines beneath "Trick".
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


## Rebuilds `event_list` with this map's events (and any remote venue events not
## grouped under a bus route), folding each venue's race events under one toggle.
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


## Returns all event venue keys with the active map listed first.
func _event_venues() -> Array:
	var venues: Array = [_map_key()]
	for e in ride.events_data.get("events", []):
		if not e.venue in venues:
			venues.append(e.venue)
	return venues


func _map_key() -> String:
	return String(ride.get_parent().get_meta("map_key", "seattle"))


## Maps each outgoing bus route key to the remote event venue keys placed in a
## fold beneath that bus button (`{route_key: [venue_keys]}`). On maps with only
## one bus departure, all remote venues group behind that route.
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


## Appends venue `v`'s events to `a_box`, folding race events under `Fold_races_<v>`,
## and returns every event button added (including folded races).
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


## Builds one button per dedicated rider (or one button when open to any rider)
## for event `e` at venue `v`, disabling it with a reason when unavailable here.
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
				"the %s: %s" % [kind, ride.progression.profile_goal(kind)]
		b.text = whole("    %s   %s%s%s" % [e.name, event_line(e, kind), "   (%s)" % held if held != "" else "", event_results(e, kind)])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = held != ""
		b.pressed.connect(ride.start_event.bind(e, kind))
		b.set_meta("career_id", id)
		out.append(b)
	return out


## Adds a collapsible fold of remote venue events underneath bus route `key`.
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


## Builds a collapsible section `Fold_<key>` whose toggle header displays the
## child button count and a summary of earned medals while collapsed or expanded.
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


## Summarizes the best medal earned (across clean and assisted categories) for
## each event button in `buttons`, formatted as `"   Gold 1, Bronze 2"` or `""`.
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


## Enables smart word wrapping on `b` so scroll rows stay within the panel width.
static func _wraps(b: Button) -> Button:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return b


## Replaces single spaces adjacent to digits and inside `WHOLE` phrases with
## non-breaking spaces so counts and units (such as `"1.2 km"` or `"spots 0 of 2"`)
## stay together when rows wrap.
static func whole(text: String) -> String:
	for phrase: String in WHOLE:
		text = text.replace(phrase, phrase.replace(" ", " "))
	return _beside_figure.sub(text, " ", true)


## Returns the single-line format summary shown beside event `e`'s name on its
## menu button, using rider profile `kind` when the event specifies its own riders.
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


## Formats recorded career results for event `e` (and optional rider `kind`) as
## one `UNDER`-prefixed line per populated category (best records in `KEPT` order
## followed by medal), or `""` when no results exist.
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


## Returns the value formatter callable for best-record `key` in event book `b`.
func _shown_for(key: String, b: Dictionary) -> Callable:
	match key:
		"time_s":
			return _shown_time
		"place":
			return func(place: float, _cat: String) -> String: return Events.ordinal(int(place))
		"score":
			return func(score: float, _cat: String) -> String: return "%.2f" % score
	return func(t: float, cat: String) -> String:
		return "%s, %d kills" % [Hud.time(t), int(Bests.read(b, "kills", cat, 0))]


func _shown_time(t: float, _cat: String) -> String:
	return Hud.time(t)


func _line_m(xz: Array) -> float:
	var total := 0.0
	for i in xz.size() - 1:
		total += Vector2(xz[i][0], xz[i][1]).distance_to(Vector2(xz[i + 1][0], xz[i + 1][1]))
	return total


## Returns the course length in meters for event `e`, falling back to `length_m`
## from event data when its course is not present on the active map.
func event_m(e: Dictionary) -> float:
	var c = ride.course_named(e.get("course", ""))
	return float(e.get("length_m", 0.0)) if c == null else float(e.get("s1_m", c.length)) - float(e.get("s0_m", 0.0))
