extends Control
## The map over the ride (task R2): the ground from above, north up, with the streets and the runs' lines
## baked into it, and over that the rider, the run starts, the bus stops and the event gates of a
## FreeRide.Places, the named ones with their names placed clear of each other (labels(), task U4). G opens
## it while free-riding and it keeps nothing from the ride. It shades the whole screen, as a page does, so the HUD's lines
## go down while it's up (hud.gd's covered(), task U7), as they are in the heli's pick, and its key line has the bottom
## edge, where the HUD's legend stood, to itself.
##
## pick() asks the player for a place on it, with the mouse, or with the steering keys or stick and Enter or
## A, and hands back {x, z, mark}: the menu's free-ride start uses it, and so does the heli. A pick near a
## mark takes that mark, so a run start or a bus stop is easy to hit.

const BAKE_M := 25.0        # m of the map per pixel of its picture, at least ...
const BAKE_MAX_PX := 1024   # ... and the most pixels along its longer side
const SNAP_PX := 16.0       # px from a mark that a pick takes the mark
const CURSOR_PX_S := 320.0  # px/s the keys or the stick move the pick's cursor
const REDRAW_S := 1.0 / 15.0
const MARGIN_PX := 24.0

const COLOR_OFF := Color(0.04, 0.05, 0.08)
const COLOR_WATER := Color(0.12, 0.26, 0.42)
const COLOR_LOW := Color(0.70, 0.75, 0.76)
const COLOR_HIGH := Color(0.98, 0.98, 0.99)
const COLOR_STREET := Color(0.46, 0.50, 0.55)
const COLOR_LINE := Color(0.32, 0.48, 0.80)
const COLOR_MAJOR := Color(0.80, 0.16, 0.14)
const COLOR_RUN := Color(0.12, 0.62, 0.22)
const COLOR_STOP := Color(0.10, 0.30, 0.85)
const COLOR_GATE := Color(1.0, 0.76, 0.05)
const COLOR_LIFT := Color(0.45, 0.10, 0.60)
const COLOR_RIDER := Color(1.0, 0.25, 0.45)
const COLOR_SHADE := 0.35   # how dark a slope facing away from the light goes, at most
const LABEL_PX := 14        # the named marks' names, px
const LABEL_OUTLINE_PX := 4 # their black outline, px across, half of it each side of the glyphs
const LABEL_GAP_PX := 2.0   # px between a mark's symbol and its name
const RUN_PX := 5.0         # px from a named run start's middle to its dot's edge; an unnamed one's is half that
## px from the rider's point to the you-are-here's tip (rider_polygon()): a named run start's dot and the gap its name keeps
## from it, the least room any name leaves round its own mark, so that standing on a named mark, as a free-ride or the heli
## starts the rider, it reaches no name whichever way it faces (task U7: at 13 px its tip touched the "F" of "First Hill
## to Smith Tower"). Names keep NEAR_PX from every other mark's symbol, which leaves more.
const RIDER_PX := RUN_PX + LABEL_GAP_PX
const MERGE_PX := 10.0      # px between named marks that sit on each other's symbols (a gate's reaches 9): one label names them
const NEAR_PX := 6.0        # px a name keeps from other marks' symbols, three times LABEL_GAP_PX, so that its own is the nearest
const KINDS := ["gate", "stop", "run", "lift"]  # the order names are placed in: the events, the buses, the runs, the lifts' tops
## The sides of its marks a name is tried on, in turn (labels(), _beside()): right, where it always was, and left, centred on
## the mark; then right and left again, ending at its middle and starting at it; then over it and under it. These are the
## eight places round a point that Christensen, Marks and Shieber (1995) try, with the right first, where Imhof (1975) puts
## a point's name.
const SIDES := [Vector2(1, 0), Vector2(-1, 0), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(-1, 1), Vector2(0, -2), Vector2(0, 2)]
const LEADER_PX := 16.0     # px further out a name goes, on a line to its mark, when no side beside the mark is clear

var places                  # FreeRide.Places
var rider: Node3D           # shown when set and visible
var picking := false
var cursor := Vector2.ZERO  # px, the pick's cursor
var bounds := Rect2()       # m: x east, y as z south
var image: Image            # the ground, the streets and the lines
var _terrain: Node
var _texture: ImageTexture
var _on_pick := Callable()
var _on_cancel := Callable()
var _redraw_s := 0.0
var _prompt := ""
var _labels := []                    # labels(), for ...
var _labels_for := Vector2(-1.0, -1.0)  # ... this size


func setup(p, terrain: Node) -> void:
	places = p
	_terrain = terrain
	bounds = bounds_of(terrain)
	name = "MapOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # it's in the tree by now: its offsets go too
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_to_group("hud_pages")  # the HUD's lines go down while it's up (hud.gd's PAGES, task U7)


## The metres the terrain's regions cover.
static func bounds_of(terrain: Node) -> Rect2:
	var size: float = float(terrain.region_size) * terrain.vertex_spacing
	var out := Rect2()
	var first := true
	for l: Vector2i in terrain.data.get_region_locations():
		var r := Rect2(Vector2(l) * size, Vector2(size, size))
		out = r if first else out.merge(r)
		first = false
	return out


## Bakes the picture the first time it's wanted: the ground takes a read a pixel.
func bake() -> void:
	if image != null:
		return
	var m_px := maxf(BAKE_M, maxf(bounds.size.x, bounds.size.y) / BAKE_MAX_PX)
	var w := maxi(int(bounds.size.x / m_px), 1)
	var h := maxi(int(bounds.size.y / m_px), 1)
	image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var sound: float = places.sound_y if places else -INF
	var heights := PackedFloat32Array()
	heights.resize(w * h)
	var low := INF
	var high := -INF
	for y in h:
		for x in w:
			var v: float = _terrain.data.get_height(Vector3(bounds.position.x + (x + 0.5) * m_px, 0.0, bounds.position.y + (y + 0.5) * m_px))
			heights[y * w + x] = v
			if not is_nan(v) and v > sound:
				low = minf(low, v)
				high = maxf(high, v)
	for y in h:
		for x in w:
			var v: float = heights[y * w + x]
			var c := COLOR_OFF
			if not is_nan(v):
				if v <= sound:
					c = COLOR_WATER
				else:
					c = COLOR_LOW.lerp(COLOR_HIGH, clampf((v - low) / maxf(high - low, 1.0), 0.0, 1.0))
					# Lit from the northwest, as maps are. The relief's slope over a pixel, in the map's scale.
					var west: float = heights[y * w + maxi(x - 1, 0)]
					var north: float = heights[maxi(y - 1, 0) * w + x]
					if not is_nan(west) and not is_nan(north):
						var fall := (v - west + v - north) / m_px
						c = c.darkened(clampf(fall, 0.0, 1.0) * COLOR_SHADE)
			image.set_pixel(x, y, c)
	if places:
		for q in places.streets:
			_bake_dot(q, m_px, COLOR_STREET)
		for l in places.lines:
			if not l.major:
				_bake_line(l.xz, m_px, COLOR_LINE)
		for l in places.lines:
			if l.major:
				_bake_line(l.xz, m_px, COLOR_MAJOR)
	_texture = ImageTexture.create_from_image(image) if DisplayServer.get_name() != "headless" else null


func _bake_dot(q: Vector2, m_px: float, c: Color) -> void:
	var x := int((q.x - bounds.position.x) / m_px)
	var y := int((q.y - bounds.position.y) / m_px)
	if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
		image.set_pixel(x, y, c)


func _bake_line(xz: PackedVector2Array, m_px: float, c: Color) -> void:
	for i in xz.size() - 1:
		var n := maxi(ceili(xz[i].distance_to(xz[i + 1]) / m_px), 1)
		for k in n:
			_bake_dot(xz[i].lerp(xz[i + 1], float(k) / n), m_px, c)


## Where the map sits in this control, px: as large as fits, at the map's own shape.
func map_rect() -> Rect2:
	var room := size - Vector2.ONE * 2.0 * MARGIN_PX
	var fit := minf(room.x / bounds.size.x, room.y / bounds.size.y)
	var s := bounds.size * fit
	return Rect2((size - s) / 2.0, s)


## World (x, z) to the control's px, and back.
func to_px(q: Vector3) -> Vector2:
	var r := map_rect()
	return r.position + (Vector2(q.x, q.z) - bounds.position) / bounds.size * r.size


func to_world(px: Vector2) -> Vector2:
	var r := map_rect()
	return bounds.position + (px - r.position) / r.size * bounds.size


## The mark within SNAP_PX of px, or {}.
func mark_at(px: Vector2) -> Dictionary:
	var best := {}
	var low := SNAP_PX
	for m in places.marks:
		var d := px.distance_to(to_px(m.pos))
		if d < low:
			low = d
			best = m
	return best


## Shows the map to look at, with no pick.
func show_map(on := true) -> void:
	if on:
		bake()
	picking = false
	visible = on
	queue_redraw()


## Asks for a place: done gets {x, z, mark ({} if none)}; cancelled gets nothing.
func pick(done: Callable, cancelled := Callable(), prompt := "Pick where to start") -> void:
	bake()
	_prompt = prompt
	_on_pick = done
	_on_cancel = cancelled
	picking = true
	visible = true
	cursor = size / 2.0
	queue_redraw()


## The pick at px, as a click or Enter gives it.
func pick_at(px: Vector2) -> void:
	var m := mark_at(px)
	var at: Vector2 = Vector2(m.pos.x, m.pos.z) if not m.is_empty() else to_world(px)
	picking = false
	visible = false
	if _on_pick.is_valid():
		_on_pick.call({"x": at.x, "z": at.y, "mark": m})


func cancel_pick() -> void:
	picking = false
	visible = false
	if _on_cancel.is_valid():
		_on_cancel.call()


func _input(event: InputEvent) -> void:
	if not picking:
		return
	if event is InputEventMouseMotion:
		cursor = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			pick_at(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_pick()
	elif event.is_action_pressed("ride_menu"):
		cancel_pick()
	elif event.is_action_pressed("ride_jump") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ENTER):
		pick_at(cursor)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	if picking:
		var move := Vector2(Input.get_axis("ride_left", "ride_right"), Input.get_axis("ride_tuck", "ride_brake"))
		if move != Vector2.ZERO:
			cursor = (cursor + move * CURSOR_PX_S * delta).clamp(Vector2.ZERO, size)
			queue_redraw()
	_redraw_s -= delta
	if _redraw_s <= 0.0 and rider and rider.visible:
		_redraw_s = REDRAW_S
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.55))
	var r := map_rect()
	if _texture:
		draw_texture_rect(_texture, r, false, Color(1.0, 1.0, 1.0, 0.95))
	var font := get_theme_default_font()
	for m in places.marks:
		if m.kind == "run":
			_draw_mark(m)
	for m in places.marks:
		if m.kind != "run":
			_draw_mark(m)
	if not picking:
		for l in labels():
			if l.placed:
				_draw_label(font, l)
	if rider and rider.visible:
		var way := Vector2.UP
		if "heading" in rider:
			way = Vector2(rider.heading.x, rider.heading.z).normalized()
		draw_colored_polygon(rider_polygon(to_px(rider.global_position), way), COLOR_RIDER)
	var help := "Run start: green   Bus stop: blue   Event gate: gold   Lift's top: purple"
	if picking:
		draw_line(cursor + Vector2.LEFT * 14.0, cursor + Vector2.RIGHT * 14.0, Color.WHITE, 2.0)
		draw_line(cursor + Vector2.UP * 14.0, cursor + Vector2.DOWN * 14.0, Color.WHITE, 2.0)
		var near := mark_at(cursor)
		if not near.is_empty():
			_label(font, cursor + Vector2(18.0, -10.0), near.name, 20)
		help = _prompt + ": click, or steer and press Enter.   Esc: back.   " + help
	else:
		help = "You: pink   " + help + "   G: close"
	_label(font, Vector2(MARGIN_PX, size.y - 8.0), help, 18)


func _draw_mark(m: Dictionary) -> void:
	var at := to_px(m.pos)
	match m.kind:
		"run":
			draw_circle(at, RUN_PX if m.major else RUN_PX / 2.0, COLOR_RUN)
		"stop":
			draw_rect(Rect2(at - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), COLOR_STOP)
		"gate":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -9.0), at + Vector2(9.0, 0.0), at + Vector2(0.0, 9.0), at + Vector2(-9.0, 0.0)]), COLOR_GATE)
		"lift":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -8.0), at + Vector2(7.0, 5.0), at + Vector2(-7.0, 5.0)]), COLOR_LIFT)


## The you-are-here at px at, pointing way: a triangle RIDER_PX from at to its tip, its back corners nearer, in the shape
## it had before U7 (13 px to the tip, its back corners 8 px back and 8 to each side).
static func rider_polygon(at: Vector2, way: Vector2) -> PackedVector2Array:
	var side := way.orthogonal()
	var back := RIDER_PX * 8.0 / 13.0
	return PackedVector2Array([at + way * RIDER_PX, at - way * back + side * back, at - way * back - side * back])


## The px a mark's symbol covers, as _draw_mark() draws it.
func symbol_rect(m: Dictionary) -> Rect2:
	var at := to_px(m.pos)
	match m.kind:
		"run":
			var h := RUN_PX if m.major else RUN_PX / 2.0
			return Rect2(at - Vector2(h, h), Vector2(2.0 * h, 2.0 * h))
		"stop":
			return Rect2(at - Vector2(6.0, 6.0), Vector2(12.0, 12.0))
		"gate":
			return Rect2(at - Vector2(9.0, 9.0), Vector2(18.0, 18.0))
		"lift":
			return Rect2(at - Vector2(7.0, 8.0), Vector2(14.0, 13.0))
	return Rect2(at, Vector2.ZERO)


## The named marks' names, placed so that none covers another (task U4), for this control's size: [{text, lines,
## rect, align, leader, marks, placed}] in the order they were placed.
##
## One label to a place: named marks within MERGE_PX of each other, chained, share one that lists their names a line
## each, and a name an earlier label lists (an event's gate and its course's start share one) isn't listed again.
## A label's places are SIDES of its marks, then the same LEADER_PX further out on a leader to them, each inside the map
## and NEAR_PX clear of every other mark's symbol but an unnamed run's start (a 2.5 px dot, a ski area has a hundred),
## leader and all. The labels go in KINDS' order, then Places' own, and each takes the first of its places clear of the
## labels placed before it, passing over one that would leave a label still to come with no place at all unless every
## one would; with none clear it's left out. Then, while that leaves some out, they go again with those first, and the go
## that leaves the fewest out stands (the first, of equals). A label left out has placed false, and its names show only
## on hover while picking. Nothing in it is random, so the same map draws the same.
##
## The rect is in this control's px with the outline in it, measured with the theme's default font at LABEL_PX; align
## is how the lines sit in it, 0 left to 1 right; leader is [from, to], or empty beside its marks.
func labels() -> Array:
	if _labels_for == size:
		return _labels
	var font := get_theme_default_font()
	var line_h := font.get_height(LABEL_PX)
	var pad := LABEL_OUTLINE_PX / 2.0
	var r := map_rect()
	var named: Array = []
	for kind in KINDS:
		named.append_array(places.marks.filter(func(m): return m.major and m.kind == kind))
	var symbols: Array = named.map(func(m): return symbol_rect(m))
	var lifts: Array = places.marks.filter(func(m): return not m.major and m.kind != "run").map(func(m): return symbol_rect(m))
	var out := []
	var spots := []  # each label's places, the best first: [{rect, align, leader}]
	var listed := {}
	for g in _groups(named):
		var lines := PackedStringArray()
		var box: Rect2 = symbols[g[0]]
		for k in g:
			box = box.merge(symbols[k])
			if not listed.has(named[k].name):
				listed[named[k].name] = true
				lines.append(named[k].name)
		if lines.is_empty():
			continue
		var w := 0.0
		for line in lines:
			w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_PX).x)
		var s := Vector2(w, lines.size() * line_h) + Vector2.ONE * 2.0 * pad
		var mine := []
		for out_px in [0.0, LEADER_PX]:
			for side: Vector2 in SIDES:
				var c := _beside(side, box.grow(out_px), s)
				var leader := _leader(box, c) if out_px > 0.0 else PackedVector2Array()
				var clear := r.encloses(c)
				for k in symbols.size():
					clear = clear and (g.has(k) or not (c.grow(NEAR_PX).intersects(symbols[k]) or crosses(leader, symbols[k])))
				for q in lifts:
					clear = clear and not (c.grow(NEAR_PX).intersects(q) or crosses(leader, q))
				if clear:
					mine.append({"rect": c, "align": _align(side), "leader": leader})
		spots.append(mine)
		out.append({"text": "\n".join(lines), "lines": lines, "rect": _beside(SIDES[0], box, s), "align": _align(SIDES[0]),
				"leader": PackedVector2Array(), "marks": g.map(func(k): return named[k]), "placed": false})
	# In the order, then again with those left out first, while that leaves fewer out.
	var order: Array = range(out.size())
	var best_order := order
	var best := {}
	for attempt in out.size():
		var picks := _greedy(order, spots)
		if attempt == 0 or picks.size() > best.size():
			best = picks
			best_order = order
		var left := order.filter(func(i): return not picks.has(i) and not spots[i].is_empty())
		var next: Array = left + order.filter(func(i): return not left.has(i))
		if left.is_empty() or next == order:
			break
		order = next
	for i in best:
		out[i].merge(best[i], true)
		out[i].placed = true
	out = best_order.map(func(i): return out[i])
	_labels_for = size
	_labels = out
	return out


## The named marks (as indices into named) in groups, those within MERGE_PX of another in the group together, in named's
## order: each group where its first mark is.
func _groups(named: Array) -> Array:
	var groups: Array = []
	for k in named.size():
		var at := to_px(named[k].pos)
		var into: Array = []  # the first group k is near, with any other it's near merged into it
		var i := 0
		while i < groups.size():
			var g: Array = groups[i]
			if not g.any(func(o): return at.distance_to(to_px(named[o].pos)) <= MERGE_PX):
				i += 1
			elif into.is_empty():
				into = g
				i += 1
			else:
				into.append_array(g)
				groups.remove_at(i)
		if into.is_empty():
			groups.append([k])
		else:
			into.append(k)
	return groups


## The places the labels take, in that order of their indices: each the first of its places still clear that leaves every
## label after it one, else the first still clear, else none. {index: place}.
static func _greedy(order: Array, spots: Array) -> Dictionary:
	var live := spots.duplicate()
	var picks := {}
	for n in order.size():
		var i: int = order[n]
		var pick: Dictionary = {}
		for c in live[i]:
			if not _leaves_none(c, live, order, n):
				pick = c
				break
		if pick.is_empty() and not live[i].is_empty():
			pick = live[i][0]
		if pick.is_empty():
			continue
		picks[i] = pick
		for k in range(n + 1, order.size()):
			live[order[k]] = live[order[k]].filter(func(d): return not _overlap(pick, d))
	return picks


## Whether a label at c leaves one of the labels after the nth in order with none of its places still clear.
static func _leaves_none(c: Dictionary, live: Array, order: Array, n: int) -> bool:
	for k in range(n + 1, order.size()):
		var later: Array = live[order[k]]
		if not later.is_empty() and later.all(func(d): return _overlap(c, d)):
			return true
	return false


## Whether two labels' places, {rect, leader}, get in each other's way: their rects, a leader through the other's rect,
## or their leaders across each other.
static func _overlap(a: Dictionary, b: Dictionary) -> bool:
	if a.rect.intersects(b.rect) or crosses(a.leader, b.rect) or crosses(b.leader, a.rect):
		return true
	return a.leader.size() == 2 and b.leader.size() == 2 and Geometry2D.segment_intersects_segment(a.leader[0], a.leader[1], b.leader[0], b.leader[1]) != null


## A label s px across on one side of box: side.x 1 right of it, -1 left, 0 centred over or under it; side.y 0 centred on
## box's middle, -1 ending at it, 1 starting at it, and -2 or 2 clear over or under box.
static func _beside(side: Vector2, box: Rect2, s: Vector2) -> Rect2:
	var c := box.get_center()
	var x := c.x - s.x / 2.0
	if side.x > 0.0:
		x = box.end.x + LABEL_GAP_PX
	elif side.x < 0.0:
		x = box.position.x - LABEL_GAP_PX - s.x
	var y := c.y - s.y / 2.0
	match int(side.y):
		-1:
			y = c.y - s.y
		1:
			y = c.y
		-2:
			y = box.position.y - LABEL_GAP_PX - s.y
		2:
			y = box.end.y + LABEL_GAP_PX
	return Rect2(Vector2(x, y), s)


## How a label's lines sit in it on that side: 0 left, against a mark on its left; 1 right; 0.5 centred.
static func _align(side: Vector2) -> float:
	return 0.0 if side.x > 0.0 else 1.0 if side.x < 0.0 else 0.5


## The line from a label at c to its marks' box: from the edge of the box to the nearest point of the label.
static func _leader(box: Rect2, c: Rect2) -> PackedVector2Array:
	var to := box.get_center().clamp(c.position, c.end)
	return PackedVector2Array([to.clamp(box.position, box.end), to])


## Whether a leader [from, to] (or none) runs through rect.
static func crosses(leader: PackedVector2Array, rect: Rect2) -> bool:
	if leader.size() != 2:
		return false
	if rect.has_point(leader[0]) or rect.has_point(leader[1]):
		return true
	var c := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(leader[0], leader[1], c[i], c[(i + 1) % 4]) != null:
			return true
	return false


func _draw_label(font: Font, l: Dictionary) -> void:
	if l.leader.size() == 2:
		draw_line(l.leader[0], l.leader[1], Color.BLACK, 3.0)
		draw_line(l.leader[0], l.leader[1], Color.WHITE, 1.0)
	var inner: Rect2 = l.rect.grow(-LABEL_OUTLINE_PX / 2.0)
	var line_h := font.get_height(LABEL_PX)
	for i in l.lines.size():
		var w := font.get_string_size(l.lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_PX).x
		_label(font, inner.position + Vector2((inner.size.x - w) * l.align, i * line_h + font.get_ascent(LABEL_PX)), l.lines[i], LABEL_PX)


func _label(font: Font, at: Vector2, text: String, font_px: int) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px, LABEL_OUTLINE_PX, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px, Color.WHITE)
