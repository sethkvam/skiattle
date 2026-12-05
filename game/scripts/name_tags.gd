extends Control
## The riders' name tags (task U5): each rival on the course with the rider by name (and each other player in a multiplayer
## heat, task M1, as a rival's), and the ghost, drawn on the HUD over
## the point Camera3D.unproject_position() gives for each rider, OVER_M over its soles, and laid out each frame so that no
## two cover each other. Seen from the chase camera behind, riders abreast at a race's start, or a field that has pulled
## ahead, stand in a row on the screen. As Label3Ds over each rider (0.5 m tall in the world, until U5) their tags covered
## each other there, and shrank to a few pixels at 50 m (#72's renders).
##
## lay_out(): the rivals on the screen first, nearest the camera first, then the ghost, which isn't racing. Each tag starts
## centred over its rider's point, its foot on it, or as near centred as keeps it on the screen sideways, and while it
## crosses a tag already placed it moves up to stand GAP_PX over that one. A tag is hidden when its rider's point is behind
## the camera or off the screen, or when moving up would take it over the top of the screen; the first is held under the
## top instead. A rival in or out of the race, or one riding unseen (a qualification's), is hidden by race_ride.gd and has
## no tag. Everything is in whole pixels, so two tags that touch never cross. A tag moves a whole row at once when the one
## under it comes or goes, or when two riders' distances swap.
##
## It reads where the riders are and moves nothing, so a change here needs no ride review (docs/OVERNIGHT.md, Review).

const RiderFigure = preload("res://scripts/rider_figure.gd")

const OVER_M := RiderFigure.H + 0.3   # m over a rider's soles a tag's foot stands: about where its Label3D's bottom edge was
const FONT_PX := 28                   # a rival's name, as the heat's places under the speed (hud.gd's 26) and a little more
const GHOST_FONT_PX := 24             # the ghost's: smaller, slanted and see-through, as its figure is; it isn't racing
const GHOST_SLANT := 0.2              # how far the ghost's letters lean, across their height
const OUTLINE_PX := 5
const PAD_PX := Vector2(4.0, 2.0)     # a tag's margin round its text, so two that touch keep their outlines apart
const GAP_PX := 1.0                   # between a tag and the one it moved up over
const GRUDGE := Color(1.0, 0.45, 0.35)    # a rival who holds a grudge against the rider (scripts/rivals.gd)
const GHOST := Color(0.75, 0.9, 1.0, 0.8)  # the ghost's, as its Label3D was

var ride  # scripts/ride.gd: its others and its ghost
## The last lay_out()'s tags: [{rider, label, at, why}], at the point the tag stands over (world), why "" for shown, else
## "behind", "off screen" or "room".
var rows: Array = []
var _rival_labels: Array[Label] = []
var _ghost_label: Label


func _init(the_ride) -> void:
	ride = the_ride
	name = "NameTags"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Every frame drawn: the riders and the camera moved in the physics frames before it.
func _process(_delta: float) -> void:
	if is_visible_in_tree():
		lay_out()


## Each tag placed for the riders as they stand, from the camera that looks.
func lay_out() -> void:
	rows = []
	var n := 0
	for o in ride.others:
		if not o.rider.visible:
			continue
		var l := _rival_label(n)
		n += 1
		l.text = o.name
		l.modulate = GRUDGE if o.get("grudge", 0) > 0 else Color.WHITE  # race_ride.gd's riders hold one; test_sound.gd's has none
		rows.append({"rider": o.rider, "label": l, "rival": true})
	var drawn: Array = ride.mode.drawn() if ride.get("mode") else []  # a multiplayer heat's other players (net_ride.gd)
	for o in drawn:
		var l := _rival_label(n)
		n += 1
		l.text = o.name
		l.modulate = Color.WHITE
		rows.append({"rider": o.rider, "label": l, "rival": true})
	for i in range(n, _rival_labels.size()):
		_rival_labels[i].visible = false
	var figure = ride.ghosts.figure if ride.ghosts else null
	if figure:
		var l := _ghost()
		l.text = ride.ghosts.tag()
		rows.append({"rider": figure, "label": l, "rival": false})
	elif _ghost_label:
		_ghost_label.visible = false
	var cam := get_viewport().get_camera_3d()
	var screen := get_viewport_rect()
	var order := []
	for row in rows:
		var l: Label = row.label
		l.size = l.get_minimum_size().ceil()
		row.at = row.rider.global_position + Vector3.UP * OVER_M
		row.why = ""
		if cam == null or cam.is_position_behind(row.at):
			row.why = "behind"
			continue
		row.foot = cam.unproject_position(row.at).floor()
		if not screen.has_point(row.foot):
			row.why = "off screen"
			continue
		row.dist = cam.global_position.distance_to(row.at)
		order.append(row)
	order.sort_custom(func(a, b): return a.rival and not b.rival or a.rival == b.rival and a.dist < b.dist)
	var placed: Array[Rect2] = []
	for row in order:
		var size: Vector2 = row.label.size
		var x := clampf(row.foot.x - floorf(size.x / 2.0), 0.0, maxf(screen.size.x - size.x, 0.0))
		var r := Rect2(x, row.foot.y - size.y, size.x, size.y)
		if placed.is_empty():
			r.position.y = maxf(r.position.y, 0.0)  # the first is shown whatever: held under the top edge
		var moved := true
		while moved:
			moved = false
			for p in placed:
				if r.intersects(p.grow(GAP_PX)):
					r.position.y = p.position.y - GAP_PX - size.y
					moved = true
		if r.position.y < 0.0:
			row.why = "room"
			continue
		placed.append(r)
		row.label.position = r.position
	for row in rows:
		row.label.visible = row.why == ""


## The ith rival's label, made the first time.
func _rival_label(i: int) -> Label:
	while _rival_labels.size() <= i:
		_rival_labels.append(_label(FONT_PX))
	return _rival_labels[i]


## The ghost's label, made the first time: its own colour, smaller, and slanted.
func _ghost() -> Label:
	if _ghost_label == null:
		_ghost_label = _label(GHOST_FONT_PX)
		var slant := FontVariation.new()
		slant.base_font = _ghost_label.get_theme_font("font")
		slant.variation_transform = Transform2D(Vector2(1.0, GHOST_SLANT), Vector2(0.0, 1.0), Vector2.ZERO)
		_ghost_label.add_theme_font_override("font", slant)
		_ghost_label.modulate = GHOST
	return _ghost_label


## A tag's label, outlined as the HUD's are (hud.gd's label()), with PAD_PX round its text.
func _label(px: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", OUTLINE_PX)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = PAD_PX.x
	pad.content_margin_right = PAD_PX.x
	pad.content_margin_top = PAD_PX.y
	pad.content_margin_bottom = PAD_PX.y
	l.add_theme_stylebox_override("normal", pad)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	add_child(l)
	return l
