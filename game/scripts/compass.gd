extends RefCounted
## Compass bearings on the game's ground plane (task U8), and the dial the map draws them on. The ride HUD's heading
## tape is `compass_tape.gd`.
##
## North is -Z, east +X, south +Z and west -X, as the map draws them, north up. A bearing is in degrees clockwise from
## north: 0 north, 90 east, 180 south, 270 west. The compasses read the way the camera looks, which is what is on the
## screen; the chase camera looks along the rider, and the free camera wherever it is turned.

## The eight compass points, one every 45 degrees from north.
const POINTS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
## Below this horizontal length a direction has no bearing (straight up or down).
const FLAT_EPS := 1e-4
## Colour of the north letter and the north end of the dial's needle.
const COLOR_NORTH := Color(0.95, 0.22, 0.18)
## Colour of the marker for the place the map's find chose (`MapOverlay.target`).
const COLOR_TARGET := Color(1.0, 0.76, 0.05)


## Bearing in degrees, [0, 360), of the horizontal part of `dir`, or NAN when it has none.
static func bearing_deg(dir: Vector3) -> float:
	if Vector2(dir.x, dir.z).length() < FLAT_EPS:
		return NAN
	return fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)


## Bearing in degrees from `from` to `to` over the ground, or NAN when one stands over the other.
static func bearing_to(from: Vector3, to: Vector3) -> float:
	return bearing_deg(to - from)


## The compass point of eight nearest bearing `deg`: N, NE, E, SE, S, SW, W or NW.
static func point(deg: float) -> String:
	return POINTS[posmod(roundi(deg / 45.0), 8)]


## "SW 225°": the point and the bearing rounded to the degree, or "" for NAN.
static func reading(deg: float) -> String:
	if is_nan(deg):
		return ""
	return "%s %d°" % [point(deg), posmod(roundi(deg), 360)]


## The horizontal direction camera `cam` looks. Looking straight down, the top of the screen's.
static func facing(cam: Camera3D) -> Vector3:
	var f := -cam.global_basis.z
	if Vector2(f.x, f.z).length() < 0.05:
		f = cam.global_basis.y
	return Vector3(f.x, 0.0, f.z).normalized()


## Signed degrees from bearing `from` to bearing `to`, in (-180, 180]: positive is clockwise, to the right.
static func turn_deg(from: float, to: float) -> float:
	var d := fposmod(to - from, 360.0)
	return d - 360.0 if d > 180.0 else d


## Metres as the compasses write them: "640 m" under a kilometre, "1.2 km" over.
static func distance(m: float) -> String:
	return "%d m" % roundi(m) if m < 1000.0 else "%.1f km" % (m / 1000.0)


## Draws a dial on `ci` at `center` with radius `r`: a ring with N, E, S and W, north up as the map is, and when `deg`
## isn't NAN a needle from the middle along that bearing, in `needle`. `font` writes the letters at `font_px`.
static func draw_dial(ci: CanvasItem, font: Font, center: Vector2, r: float, deg: float, needle: Color, font_px := 18) -> void:
	ci.draw_circle(center, r, Color(0.04, 0.05, 0.08, 0.82))
	ci.draw_arc(center, r, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.85), 2.0, true)
	for k in 24:
		var a := deg_to_rad(k * 15.0)
		var way := Vector2(sin(a), -cos(a))
		var inner := r - (10.0 if k % 6 == 0 else 6.0 if k % 2 == 0 else 3.0)
		ci.draw_line(center + way * inner, center + way * (r - 1.0), Color(1.0, 1.0, 1.0, 0.8), 2.0 if k % 6 == 0 else 1.0)
	for k in 4:
		var letter: String = POINTS[k * 2]
		var way := Vector2(sin(k * PI / 2.0), -cos(k * PI / 2.0))
		var s := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px)
		var at := center + way * (r - 14.0 - font_px * 0.45) + Vector2(-s.x / 2.0, font.get_ascent(font_px) - s.y / 2.0)
		ci.draw_string_outline(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px, 4, Color.BLACK)
		ci.draw_string(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px, COLOR_NORTH if k == 0 else Color.WHITE)
	if is_nan(deg):
		return
	var a := deg_to_rad(deg)
	var way := Vector2(sin(a), -cos(a))
	var side := way.orthogonal() * 6.0
	var tip := center + way * (r - 18.0)
	ci.draw_colored_polygon(PackedVector2Array([tip, center + side, center - way * 10.0, center - side]), needle)
	ci.draw_polyline(PackedVector2Array([tip, center + side, center - way * 10.0, center - side, tip]), Color.BLACK, 1.5, true)
	ci.draw_circle(center, 3.0, Color.WHITE)
