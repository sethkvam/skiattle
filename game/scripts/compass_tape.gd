extends Control
## A heading tape across the top of the ride HUD (task U8): the bearing the camera looks along in the middle, the
## compass points sliding past as it turns, and the map's found place (`MapOverlay.target`) as a gold diamond at its
## bearing, pinned to the nearer end while it is behind. The ride HUD (`hud.gd`) adds it to its riding layer, which
## every page hides, between the run's name and clock and the speed.

const Compass = preload("res://scripts/compass.gd")

## Width in pixels of the tape.
const W := 400.0
## Height in pixels of the tape.
const H := 34.0
## Degrees of bearing across the whole tape.
const SPAN_DEG := 150.0
## Gap in pixels the tape keeps from the HUD's corner labels: the run's name and clock, and the speed.
const GAP_PX := 24.0
## Font size of the compass points; the numbers and the found place's line are smaller.
const POINT_PX := 18
const SMALL_PX := 14
## Pixels from the canvas's top edge to the tape's.
const TOP_PX := 10.0

## The ride HUD (`hud.gd`), whose ride and corner labels the tape reads.
var hud
## The bearing shown, NAN with no camera.
var deg := NAN
## The found place shown: `{name, pos, m, deg}`, or empty.
var aim := {}
var _back: StyleBoxFlat


func _init(the_hud) -> void:
	hud = the_hud
	name = "Compass"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(W, H + SMALL_PX + 8.0)
	_back = StyleBoxFlat.new()
	_back.bg_color = Color(0.04, 0.05, 0.08, 0.72)
	_back.set_corner_radius_all(6)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var cam := get_viewport().get_camera_3d()
	deg = Compass.bearing_deg(Compass.facing(cam)) if cam else NAN
	aim = {}
	var overlay = hud.ride.free_ride_mode.overlay if hud.ride else null
	if overlay and not overlay.target.is_empty() and cam:
		aim = overlay.target_from(cam.global_position)
	place()
	queue_redraw()


## Puts the tape in the middle of the top edge, or as near it as it fits between the corner labels.
func place() -> void:
	var canvas := get_parent_area_size()
	var left := GAP_PX
	var right := canvas.x - GAP_PX
	if hud.top and hud.top.visible and hud.top.text != "":
		var font: Font = hud.top.get_theme_font("font")
		var px: int = hud.top.get_theme_font_size("font_size")
		left = hud.top.position.x + font.get_multiline_string_size(hud.top.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x + GAP_PX
	if hud.speed and hud.speed.visible and hud.speed.text != "":
		var font: Font = hud.speed.get_theme_font("font")
		var px: int = hud.speed.get_theme_font_size("font_size")
		right = canvas.x + hud.speed.offset_right - font.get_string_size(hud.speed.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px).x - GAP_PX
	var x := clampf((canvas.x - W) / 2.0, left, maxf(left, right - W))
	position = Vector2(x, TOP_PX)


## The tape's rect in the HUD's canvas, for the checks that it clears the corner labels.
func tape_rect() -> Rect2:
	return Rect2(position, Vector2(W, H))


func _draw() -> void:
	var font := get_theme_default_font()
	var box := Rect2(Vector2.ZERO, Vector2(W, H))
	draw_style_box(_back, box)
	if is_nan(deg):
		return
	var px_deg := W / SPAN_DEG
	var first := ceili((deg - SPAN_DEG / 2.0) / 15.0) * 15
	var k := first
	while k <= deg + SPAN_DEG / 2.0:
		var x := W / 2.0 + Compass.turn_deg(deg, k) * px_deg
		var b := posmod(k, 360)
		if b % 45 == 0:
			var letter: String = Compass.POINTS[b / 45]
			var lp := POINT_PX if b % 90 == 0 else SMALL_PX
			var s := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, lp)
			var at := Vector2(x - s.x / 2.0, H - 9.0)
			draw_string_outline(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, lp, 4, Color.BLACK)
			draw_string(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, lp, Compass.COLOR_NORTH if b == 0 else Color.WHITE)
			draw_line(Vector2(x, 0.0), Vector2(x, 6.0), Color.WHITE, 2.0)
		else:
			draw_line(Vector2(x, 0.0), Vector2(x, 5.0), Color(1.0, 1.0, 1.0, 0.7), 1.0)
			draw_line(Vector2(x, H - 5.0), Vector2(x, H), Color(1.0, 1.0, 1.0, 0.7), 1.0)
		k += 15
	# The heading itself: a notch at the middle, and its number in a box over the tape's right end.
	draw_colored_polygon(PackedVector2Array([Vector2(W / 2.0 - 7.0, 0.0), Vector2(W / 2.0 + 7.0, 0.0), Vector2(W / 2.0, 9.0)]), Compass.COLOR_TARGET)
	var num := "%03d°" % posmod(roundi(deg), 360)
	var ns := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1.0, SMALL_PX)
	draw_rect(Rect2(W - ns.x - 14.0, 3.0, ns.x + 11.0, H - 6.0), Color(0.04, 0.05, 0.08, 0.95))
	_text(font, Vector2(W - ns.x - 8.5, H - 11.0), num, SMALL_PX, Color.WHITE)
	if aim.is_empty():
		return
	var turn := Compass.turn_deg(deg, aim.deg)
	var ax := clampf(W / 2.0 + turn * px_deg, 8.0, W - 8.0)
	var c := Vector2(ax, H / 2.0)
	var pin := PackedVector2Array([c + Vector2(0.0, -8.0), c + Vector2(8.0, 0.0), c + Vector2(0.0, 8.0), c + Vector2(-8.0, 0.0)])
	draw_colored_polygon(pin, Compass.COLOR_TARGET)
	draw_polyline(pin + PackedVector2Array([pin[0]]), Color.BLACK, 1.5, true)
	var line := "%s  %s  %s" % [aim.name, Compass.distance(aim.m), "ahead" if absf(turn) < 10.0 else "%d° %s" % [roundi(absf(turn)), "right" if turn > 0.0 else "left"]]
	var ls := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, SMALL_PX)
	_text(font, Vector2((W - ls.x) / 2.0, H + SMALL_PX + 2.0), line, SMALL_PX, Compass.COLOR_TARGET)


func _text(font: Font, at: Vector2, text: String, px: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, 4, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, px, color)
