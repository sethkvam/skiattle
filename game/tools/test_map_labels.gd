# Headless check of the free-ride map's names (task U4, scripts/map_overlay.gd's labels()), on Seattle and each ski area,
# with the root at 1920 x 1080 and 1280 x 720 (canvas_items stretches both to the same 1920 x 1080 canvas) and at 3024 x 1898,
# the Mac's captures, whose canvas is taller:
#   1. each placed label's rect holds its lines in the theme's default font at LABEL_PX;
#   2. no two placed labels' rects intersect, none comes within NEAR_PX of another mark's symbol (all but an unnamed run's start), and
#      a label on a leader has it clear of the other labels, those symbols and the other leaders;
#   3. each lies inside the map's rect;
#   4. no name is placed twice, and every named mark's name is in a placed label;
#   5. the same map places the same labels a second time.
#   godot --headless --fixed-fps 60 --path game --script res://tools/test_map_labels.gd
# The files it writes are in a scratch folder (tools/scratch.gd), never the player's.
extends SceneTree

const Scratch = preload("res://tools/scratch.gd")

const AREAS := ["baker", "stevens", "crystal"]
const ROOTS := [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(3024, 1898)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Scratch.saves()
	var maps: Node = get_root().get_node("Maps")
	var ok := true
	var scenes := [maps.seattle_scene]
	for key in AREAS:
		scenes.append("res://resorts/%s/%s.tscn" % [key, key])
	for path in scenes:
		var ride: Node = await _load(path)
		for root in ROOTS:
			var t1 := Time.get_ticks_msec()
			ok = await _labels(ride, root) and ok
			print("  in %.1fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	print("map labels: %s in %.1fs" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0 if ok else 1)


func _load(path: String) -> Node:
	var t0 := Time.get_ticks_msec()
	change_scene_to_file(path)
	for i in 30:
		await process_frame
	var ride: Node = current_scene.get_node("Ride")
	while ride.courses.is_empty():
		await process_frame
	print("%s loaded in %.1fs" % [path, (Time.get_ticks_msec() - t0) / 1000.0])
	return ride


func _labels(ride: Node, root: Vector2i) -> bool:
	get_root().size = root
	await process_frame
	await process_frame
	var o = ride.free_ride_mode.map_overlay()
	var places = o.places
	var r: Rect2 = o.map_rect()
	var t0 := Time.get_ticks_usec()
	var all: Array = o.labels()
	print("%s, the root at %s: the map %s px at %s in %s, its names placed in %.1f ms" % [places.key, root, r.size, r.position, o.size,
			(Time.get_ticks_usec() - t0) / 1000.0])
	var placed: Array = all.filter(func(l): return l.placed)
	for l in all:
		print("    %s %s%s: %s" % ["at" if l.placed else "left out,", _rect(l.rect), " on a %.0f px leader" % (l.leader[1] - l.leader[0]).length()
				if l.placed and l.leader.size() == 2 else "", " / ".join(l.lines)])
	# 1. Each rect holds its text, so that rects that miss each other are names that miss each other.
	var font: Font = o.get_theme_default_font()
	var short := []
	for l in placed:
		var w := 0.0
		for line in l.lines:
			w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, o.LABEL_PX).x)
		if l.rect.size.x < w or l.rect.size.y < l.lines.size() * font.get_height(o.LABEL_PX):
			short.append(l.text)
	var ok := _check("%d labels placed, %d left out; each rect holds its lines at %d px%s" % [placed.size(), all.size() - placed.size(), o.LABEL_PX,
			"" if short.is_empty() else " but %s" % ", ".join(PackedStringArray(short))], not placed.is_empty() and short.is_empty())
	# 2. Over nothing named but their own marks.
	var over := []
	for i in placed.size():
		for k in range(i + 1, placed.size()):
			if placed[i].rect.intersects(placed[k].rect):
				over.append("\"%s\" over \"%s\"" % [placed[i].text, placed[k].text])
	ok = _check("no two labels' rects intersect%s" % _listed(over), over.is_empty()) and ok
	var hides := []
	for l in placed:
		for m in places.marks:
			if _drawn_large(m) and not l.marks.has(m) and l.rect.grow(o.NEAR_PX).intersects(o.symbol_rect(m)):
				hides.append("\"%s\" by %s %s" % [l.text, m.kind, m.name])
	ok = _check("none within %.0f px of another mark's symbol (all but an unnamed run's start), so that its own is the nearest%s" % [o.NEAR_PX, _listed(hides)],
			hides.is_empty()) and ok
	var through := []
	var led: Array = placed.filter(func(l): return l.leader.size() == 2)
	for l in led:
		for k in placed:
			if k != l and o.crosses(l.leader, k.rect):
				through.append("\"%s\"'s through \"%s\"" % [l.text, k.text])
		for m in places.marks:
			if _drawn_large(m) and not l.marks.has(m) and o.crosses(l.leader, o.symbol_rect(m)):
				through.append("\"%s\"'s through %s %s" % [l.text, m.kind, m.name])
		for k in led:
			if k != l and Geometry2D.segment_intersects_segment(l.leader[0], l.leader[1], k.leader[0], k.leader[1]) != null:
				through.append("\"%s\"'s across \"%s\"'s" % [l.text, k.text])
	ok = _check("%d on leaders, each clear of the other labels, the other marks' symbols and the other leaders%s" % [led.size(), _listed(through)],
			through.is_empty()) and ok
	# 3. On the map.
	var off := placed.filter(func(l): return not r.encloses(l.rect)).map(func(l): return "\"%s\" %s" % [l.text, _rect(l.rect)])
	ok = _check("each inside the map's rect%s" % _listed(off), off.is_empty()) and ok
	# 4. Each name once, and each named mark's name somewhere.
	var seen := {}
	var twice := []
	for l in placed:
		for line in l.lines:
			if seen.has(line):
				twice.append(line)
			seen[line] = true
	ok = _check("no name placed twice%s" % _listed(twice), twice.is_empty()) and ok
	var named: Array = places.marks.filter(func(m): return m.major)
	var unnamed: Array = named.filter(func(m): return not seen.has(m.name)).map(func(m): return "%s %s" % [m.kind, m.name])
	ok = _check("each of the %d named marks named in a label%s" % [named.size(), _listed(unnamed)], unnamed.is_empty()) and ok
	# 5. The same map draws the same: placed afresh, not from what labels() keeps for this size.
	o._labels_for = Vector2(-1.0, -1.0)
	var again: Array = o.labels()
	var same := again.size() == all.size()
	for i in mini(again.size(), all.size()):
		same = same and again[i].text == all[i].text and again[i].rect == all[i].rect and again[i].leader == all[i].leader
	ok = _check("the same labels placed again, afresh", same) and ok
	return ok


## A mark a label mustn't hide: every one but an unnamed run's start, a 2.5 px dot among a ski area's hundred.
static func _drawn_large(m: Dictionary) -> bool:
	return m.major or m.kind != "run"


static func _rect(r: Rect2) -> String:
	return "(%.0f, %.0f) %.0f x %.0f" % [r.position.x, r.position.y, r.size.x, r.size.y]


static func _listed(what: Array) -> String:
	return "" if what.is_empty() else ": %d, %s" % [what.size(), "; ".join(PackedStringArray(what))]


func _check(what: String, cond: bool) -> bool:
	print("  %s %s" % ["PASS" if cond else "FAIL", what])
	return cond
