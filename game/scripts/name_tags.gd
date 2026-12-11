extends Control
## Screen-space HUD name tags for rivals, multiplayer opponents, and ghost riders.
##
## Each frame, `lay_out()` projects a world anchor point `OVER_M` meters above each
## visible rider's soles using `Camera3D.unproject_position()` and stacks tags in
## whole pixels so no two tags overlap. Rivals are placed before the ghost, nearest
## to the camera first. Each tag begins horizontally centered over its projected
## anchor (clamped inside the screen) with its bottom edge resting on the anchor,
## and shifts upward by `GAP_PX` above any tag it intersects. Tags behind the
## camera, off-screen, or pushed past the top edge are hidden, except that the
## highest-priority tag is clamped under the top edge so it always remains visible.

## Rider figure script referenced for rider height (`RiderFigure.H`).
const RiderFigure = preload("res://scripts/rider_figure.gd")

## Height in meters above a rider's soles where a tag's bottom edge anchors.
const OVER_M := RiderFigure.H + 0.3
## Font size in pixels for rival and multiplayer opponent tags.
const FONT_PX := 28
## Font size in pixels for the ghost rider tag.
const GHOST_FONT_PX := 24
## Horizontal shear factor applied to the ghost tag font for an italic look.
const GHOST_SLANT := 0.2
## Black text outline width in pixels.
const OUTLINE_PX := 5
## Inner padding around tag text in pixels so adjacent tags keep outlines clear.
const PAD_PX := Vector2(4.0, 2.0)
## Vertical gap in pixels between a tag and the tag it stacks above.
const GAP_PX := 1.0
## Tint color for rivals that hold a grudge against the player.
const GRUDGE := Color(1.0, 0.45, 0.35)
## Tint color for the translucent ghost rider tag.
const GHOST := Color(0.75, 0.9, 1.0, 0.8)

## Owning ride controller that supplies `others`, `mode`, and `ghosts`.
var ride
## Diagnostics from the most recent `lay_out()` call: array of dictionaries with
## `{rider, label, rival, at, why}`, where `at` is the world anchor point and `why`
## is `""` when shown or `"behind"`, `"off screen"`, or `"room"` when hidden.
var rows: Array = []
var _rival_labels: Array[Label] = []
var _ghost_label: Label


func _init(the_ride) -> void:
	ride = the_ride
	name = "NameTags"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		lay_out()


## Projects all visible rival, multiplayer, and ghost riders into screen space
## and resolves vertical stacking so shown tags never overlap.
func lay_out() -> void:
	rows = []
	var n := 0
	var rivals: Array = ride.others + (ride.mode.drawn() if ride.get("mode") else [])
	for o in rivals:
		if not o.rider.visible:
			continue
		if n == _rival_labels.size():
			_rival_labels.append(_label(FONT_PX))
		var l := _rival_labels[n]
		n += 1
		l.text = o.name
		l.modulate = GRUDGE if o.get("grudge", 0) > 0 else Color.WHITE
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
		var tag_size: Vector2 = row.label.size
		var x := clampf(row.foot.x - floorf(tag_size.x / 2.0), 0.0, maxf(screen.size.x - tag_size.x, 0.0))
		var r := Rect2(x, row.foot.y - tag_size.y, tag_size.x, tag_size.y)
		if placed.is_empty():
			r.position.y = maxf(r.position.y, 0.0)  # Keep the nearest tag visible under the top edge.
		var moved := true
		while moved:
			moved = false
			for p in placed:
				if r.intersects(p.grow(GAP_PX)):
					r.position.y = p.position.y - GAP_PX - tag_size.y
					moved = true
		if r.position.y < 0.0:
			row.why = "room"
			continue
		placed.append(r)
		row.label.position = r.position
	for row in rows:
		row.label.visible = row.why == ""


## Lazily creates and returns the smaller, slanted, translucent ghost label.
func _ghost() -> Label:
	if _ghost_label == null:
		_ghost_label = _label(GHOST_FONT_PX)
		var slant := FontVariation.new()
		slant.base_font = _ghost_label.get_theme_font("font")
		slant.variation_transform = Transform2D(Vector2(1.0, GHOST_SLANT), Vector2(0.0, 1.0), Vector2.ZERO)
		_ghost_label.add_theme_font_override("font", slant)
		_ghost_label.modulate = GHOST
	return _ghost_label


## Creates a hidden, mouse-ignoring, outlined tag label with `PAD_PX` padding.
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
