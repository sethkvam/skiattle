## The run picker's layout (task U2), for test_events.gd on Seattle and test_resort_events.gd on Crystal: at
## 1920 x 1080, 1280 x 720 and 2560 x 1080, with the career at its widest (a clean and an assisted best with every assist
## on the longest-named run and on its Trick variant, and a best and a medal of each category on every event) and every
## fold open, every button in the scroll lies inside the scroll's visible rect, the scroll inside the screen, nothing
## scrolls sideways, each button's text fits it, its wrapped lines too, and no wrap parts a count (task U7, _parted()).
## Headless Godot shapes text as a display does, so the widths are a display's; it draws nothing. What the check changed
## (the career, the bests, the folds, the root's size) goes back as it was before it returns.
extends RefCounted

const Bests = preload("res://scripts/bests.gd")
const Scoring = preload("res://scripts/scoring.gd")

const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1080)]
## Words a row's wrap must not part that hold no figure (_parted()): the biathlon's two stances, which U2's frames showed
## as "prone and / standing".
const PHRASES := ["prone and standing"]
## Every assist a result can use (scoring.gd's assists()): the longest assisted line.
const EVERY_ASSIST: Array[String] = [Bests.BOOST, Bests.WEB]
## The widest values each best can show: a time over a minute, a place, a judged score, survival's time and kills, and
## a Trick score in the hundreds of thousands.
const WIDEST := {"time_s": 86.77, "place": 3.0, "score": 88.25, "survived_s": 301.5, "kills": 1234.0}
const TRICK_SCORE := 123456.0


## The picker on a fresh career: run 1's row inside the scroll's visible rect, unscrolled. Prints what sits above it.
static func first_screen(tree: SceneTree, ride: Node, check: Callable) -> bool:
	var root := tree.get_root()
	var was := root.size
	root.size = SIZES[0]
	await _settle(tree)
	var scroll := _scroll(ride)
	var row: Control = ride.picker.menu_list.get_child(0)
	var view := scroll.get_global_rect()
	var at := row.get_global_rect()
	var above := 0
	for c in ride.picker.event_list.get_children():
		if c.is_visible_in_tree():
			above += 1
	var ok: bool = check.call("a fresh picker shows run 1 unscrolled: its row at %.0f-%.0f px of the scroll's 0-%.0f, under %d rows of events and headings"
			% [at.position.y - view.position.y, at.end.y - view.position.y, view.size.y, above],
			scroll.scroll_vertical == 0 and at.position.y >= view.position.y and at.end.y <= view.end.y)
	root.size = was
	await _settle(tree)
	return ok


## The picker at its widest, at each size: every button and label in the scroll inside its visible rect, the scroll on
## the screen and not scrolling sideways, and every button's text inside the button.
static func widest(tree: SceneTree, ride: Node, check: Callable) -> bool:
	var picker: Control = ride.picker
	var root := tree.get_root()
	var focused := root.gui_get_focus_owner() != null and picker.is_ancestor_of(root.gui_get_focus_owner())
	var was := {"size": root.size, "best": ride.best.duplicate(true), "medals": ride.career.medals.duplicate(true),
			"career_best": ride.career.best.duplicate(true), "folds": picker._folds_open.duplicate()}
	var longest = ride.courses.reduce(func(a, c): return c if c.name.length() > a.name.length() else a)
	_fill_career(ride, longest)
	picker.fill_runs()
	root.size = SIZES[0]
	await _settle(tree)
	var scroll := _scroll(ride)
	var ok: bool = check.call("every best and medal held, the folds closed: run 1's row starts %.0f px down the scroll (it shows %.0f)"
			% [picker.menu_list.get_child(0).get_global_rect().position.y - scroll.get_global_rect().position.y + scroll.scroll_vertical, scroll.size.y], true)
	for f in picker.find_children("Fold_*", "", true, false):
		f.get_node("Toggle").button_pressed = true
	for size in SIZES:
		root.size = size
		await _settle(tree)
		ok = _inside(ride, size, longest, check) and ok
	for pair in [[ride.best, was.best], [ride.career.medals, was.medals], [ride.career.best, was.career_best], [picker._folds_open, was.folds]]:
		pair[0].clear()  # in place: the ride's parts hold these dictionaries
		pair[0].merge(pair[1])
	picker.fill_runs()
	if focused:
		picker.focus_first()  # the refill freed the button that had it
	root.size = was.size
	await _settle(tree)
	return ok


static func _fill_career(ride: Node, longest) -> void:
	var key: String = ride.timed_ride.best_key(longest)
	_both(ride.best, key, WIDEST.time_s)
	_both(ride.best, Scoring.best_key(key), TRICK_SCORE)
	for e in ride.events_data.get("events", []):
		for kind: String in e.get("riders", [""]):
			var id: String = ride.career_id(e, kind)
			var b := {}
			for k: String in WIDEST:
				_both(b, k, WIDEST[k])
			ride.career.best[id] = b
			ride.career.medals[id] = "bronze"
			ride.career.medals[Bests.key_in(id, Bests.ASSISTED)] = "silver"
			ride.career.medals[Bests.HOW_PREFIX + id] = EVERY_ASSIST.duplicate()


## A clean best and an assisted one with every assist, under key.
static func _both(book: Dictionary, key: String, value: float) -> void:
	book[key] = value
	book[Bests.key_in(key, Bests.ASSISTED)] = value
	book[Bests.HOW_PREFIX + key] = EVERY_ASSIST.duplicate()


static func _inside(ride: Node, size: Vector2i, longest, check: Callable) -> bool:
	var scroll := _scroll(ride)
	var screen := scroll.get_viewport_rect()
	var view := scroll.get_global_rect()
	var bar := scroll.get_v_scroll_bar()
	if bar.visible:
		view.size.x -= bar.size.x
	var outside := {}  # each kind of row: [how many past the edge, how many, the widest past it]
	var cut := PackedStringArray()
	var parted := PackedStringArray()
	var buttons := 0
	var lines := 0
	for c: Control in scroll.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or not (c is Button or c is Label):
			continue
		var r := c.get_global_rect()
		var kind := _kind(c)
		var o: Array = outside.get(kind, [0, 0, null])
		o[1] += 1
		if r.position.x < view.position.x - 0.5 or r.end.x > view.end.x + 0.5:
			o[0] += 1
			if o[2] == null or r.end.x > o[2].get_global_rect().end.x:
				o[2] = c
		outside[kind] = o
		if c is Button:
			buttons += 1
			var fit := _fits(c)
			lines += fit.lines
			if not fit.ok:
				cut.append("%s '%s': %s" % [c.name, _first(c.text), fit.why])
			for p in fit.parted:
				parted.append("%s '%s': %s" % [c.name, _first(c.text), p])
	var row: Node = ride.picker.menu_list.get_child(ride.courses.find(longest))
	# With sideways scroll off the scroll widens to its widest row, so a row that doesn't wrap shows here, not as one past it.
	var ok: bool = check.call("%d x %d: the scroll %.0f px wide (%.0f wanted) at x %.0f on a %.0f x %.0f screen, sideways scroll %s"
			% [size.x, size.y, scroll.size.x, scroll.custom_minimum_size.x, view.position.x, screen.size.x, screen.size.y,
			"off" if scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED else "on"],
			screen.encloses(scroll.get_global_rect()) and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
			and scroll.size.x <= scroll.custom_minimum_size.x + 0.5)
	var past := PackedStringArray()
	for kind: String in outside:
		var o: Array = outside[kind]
		if o[0] > 0:
			past.append("%s %d of %d, the widest '%s' to x %.0f" % [kind, o[0], o[1], _first(o[2].text), o[2].get_global_rect().end.x])
	ok = check.call("%d x %d: %d buttons in %d lines, every best and medal held, every fold open: inside the scroll's x %.0f-%.0f (past it: %s)"
			% [size.x, size.y, buttons, lines, view.position.x, view.end.x, "; ".join(past) if not past.is_empty() else "none"], buttons > 0 and past.is_empty()) and ok
	ok = check.call("%d x %d: every button's text fits it (cut: %s)" % [size.x, size.y, ", ".join(cut.slice(0, 6)) + (" and %d more" % (cut.size() - 6) if cut.size() > 6 else "")],
			cut.is_empty()) and ok
	ok = check.call("%d x %d: no wrap parts a count, a figure from the word beside it or %s (parted: %s)" % [size.x, size.y,
			" or ".join(PHRASES.map(func(p): return "\"%s\"" % p)), _some(parted)], parted.is_empty()) and ok
	var run: Button = row.get_child(0)
	var trick: Button = row.get_node("Trick")
	return check.call("%d x %d: the longest-named run's row, %s and its Trick, %s" % [size.x, size.y, _shown(run), _shown(trick)], true) and ok


## Whether button b shows all of its text: shaped as the button shapes it, wrapped to its width if it wraps, every line
## no wider than the button's inside and all of them no taller; and the counts its wraps part (_parted()).
## {ok, lines, why, parted}
static func _fits(b: Button) -> Dictionary:
	var inner := b.size - b.get_theme_stylebox("normal").get_minimum_size()
	var p := TextParagraph.new()
	p.add_string(b.text, b.get_theme_font("font"), b.get_theme_font_size("font_size"))
	var wraps := b.autowrap_mode != TextServer.AUTOWRAP_OFF
	p.break_flags = TextServer.BREAK_MANDATORY | (TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE if wraps else 0)
	if wraps:
		p.width = inner.x
	var w := 0.0
	for i in p.get_line_count():
		w = maxf(w, p.get_line_width(i))
	var h := p.get_size().y
	var ok := w <= inner.x + 0.5 and h <= inner.y + 0.5 and not b.clip_text
	return {"ok": ok, "lines": p.get_line_count(), "why": "%d lines, %.0f x %.0f px of text in %.0f x %.0f" % [p.get_line_count(), w, h, inner.x, inner.y],
			"parted": _parted(b.text, p)}


## The counts that paragraph p's wraps part in text, each as "spots 0 of / 2" (task U7). At each wrap, a line that starts
## where no new line does, on one space between two words, the word that ends the line and the one that starts the next
## must not be a figure and the word beside it; and none of PHRASES may lie across any wrap. A run of spaces parts the
## things a row lists ("ferry   312 m drop"), as on the HUD, so a wrap there parts no count, and a figure that ends a line
## before a comma or a full stop ends its count, as "Gold 1, / Bronze 2" does. The text may hold no-break spaces where it
## reads spaces.
static func _parted(text: String, p: TextParagraph) -> Array:
	var plain := text.replace(" ", " ")
	var out := []
	for i in range(1, p.get_line_count()):
		var from := p.get_line_range(i - 1).x
		var at := p.get_line_range(i).x
		if at <= 0 or at >= plain.length() or plain[at - 1] == "\n":
			continue
		var before := plain.substr(from, at - from).strip_edges(false, true)
		var after := plain.substr(at).strip_edges(true, false)
		var gap := (at - from - before.length()) + (plain.length() - at - after.length())
		var tail := before.get_slice(" ", before.get_slice_count(" ") - 1)
		var head := after.get_slice("\n", 0).get_slice(" ", 0)
		if gap == 1 and ((tail != "" and tail[-1].is_valid_int()) or (head != "" and head[0].is_valid_int())):
			out.append("\"%s / %s\"" % [tail, head])
		for phrase: String in PHRASES:
			var k := plain.find(phrase)
			if k >= 0 and k < at and at < k + phrase.length():
				out.append("\"%s\" across a wrap" % phrase)
	return out


## The first six of what, and how many more.
static func _some(what: PackedStringArray) -> String:
	if what.is_empty():
		return "none"
	return "; ".join(what.slice(0, 6)) + (" and %d more" % (what.size() - 6) if what.size() > 6 else "")


## Which kind of row c is, for the report: a run, its Trick, an event, a bus, a fold's toggle or a heading.
static func _kind(c: Control) -> String:
	if c is Label:
		return "headings"
	var n := String(c.name)
	if n == "Trick":
		return "Tricks"
	for prefix in ["Event_", "Bus_", "Toggle"]:
		if n.begins_with(prefix):
			return {"Event_": "events", "Bus_": "buses", "Toggle": "folds"}[prefix]
	return "runs" if c.get_parent() is HBoxContainer else "other buttons"


static func _shown(b: Button) -> String:
	return "%.0f px wide, %d lines: '%s'" % [b.size.x, _fits(b).lines, b.text.replace("\n", " / ").strip_edges()]


static func _first(text: String) -> String:
	var t := text.get_slice("\n", 0).strip_edges()
	return t if t.length() <= 40 else t.left(37) + "..."


## The scroll the events and runs are in.
static func _scroll(ride: Node) -> ScrollContainer:
	var n: Node = ride.picker.event_list
	while not n is ScrollContainer:
		n = n.get_parent()
	return n


## Three frames: a container sorts its children at the end of one, and a wrapping button takes its height from the width
## the sort gave it, so its row sorts again on the next.
static func _settle(tree: SceneTree) -> void:
	for i in 3:
		await tree.process_frame
