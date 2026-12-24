extends RefCounted
## Where a building's windows are, and what its walls are made of (task V5).
##
## `shaders/building.gdshader` paints every wall from the same numbers and rules. This script is their
## one home on the game's side: `walker.gd` takes its climbing holds from it, `tools/test_facades.gd`
## checks it, and whatever is placed on a wall takes its opening centres from it. The shader and
## `pipeline/90_preview.py` hold copies, which `tools/check_copies.py` keeps equal, so every number
## here stays a plain literal.
##
## A building's identity is a class and an ID, which `pipeline/building_id.py` writes into each vertex's
## UV. Its openings come from the vertex colour's alpha (blank, punched or curtain wall) and its finish
## from the class, the ID and that alpha. The colour only decides whether brick openings are arched.
##
## The window grid is the world's. Along a wall it counts bays from the point of the wall's line nearest
## the world's origin, and up it counts floors from y = 0, so the parts of one building line up.
##
## [codeblock]
## var wall := FacadeLayout.wall(cls, id, facade_rgba, point_on_wall, FacadeLayout.stored_normal(normal))
## for p in wall.centres(from_m, to_m, y0, y1): # whole openings on that stretch, on the wall's face
## [/codeblock]

## Class codes, as `building_id.py`'s CLASS_CODES. Landmarks have no UV, which reads as class 0.
const CLASS_LANDMARK := 0
const CLASS_BLANK := 1
const CLASS_HOUSE := 2
const CLASS_MIDRISE := 3
const CLASS_CURTAIN := 4
## Bits of V under the ID's high part that hold the class, and bits of the ID that U holds.
const CLASS_BITS := 3
const LOW_BITS := 16

## Vertex alpha at or over which a wall has punched windows, and over which it is a curtain wall.
const WINDOWS_OVER := 0.2
const CURTAIN_OVER := 0.75

## What a wall is made of. A landmark or an unknown class stays neutral: its own colour, untouched.
const FINISH_NEUTRAL := 0
const FINISH_PAINTED := 1
const FINISH_BRICK := 2
const FINISH_STONE := 3
const FINISH_GLASS := 4
## A midrise whose roll is under this is brick with wide industrial bays (23/64, V3's 0.36).
const BRICK_BELOW := 0.359375
## A midrise or a house whose roll is over this has narrow bays in stone surrounds (11/16, V3's 0.69).
const STONE_OVER := 0.6875

## Floor to floor in metres, for masonry and for a curtain wall.
const FLOOR_M := 3.4
const CURTAIN_FLOOR_M := 4.0
## Bay width in metres: plain masonry and landmarks, brick, stone surrounds, curtain wall.
const BAY_M := 3.2
const BRICK_BAY_M := 3.9
const STONE_BAY_M := 2.55
const CURTAIN_BAY_M := 1.6
## Width of an opening as a share of its bay.
const OPEN_W := 0.45
const BRICK_OPEN_W := 0.74
const CURTAIN_OPEN_W := 0.88
## Height of an opening as a share of its floor.
const OPEN_H := 0.5
const STONE_OPEN_H := 0.64
const CURTAIN_OPEN_H := 0.72
## Height of an opening's middle over its floor, as a share of the floor.
const OPEN_MID := 0.55
## Fall of a segmental arch from its crown to its springing, as a share of the floor.
const ARCH_DROP := 0.135
## A brick wall's openings are arched where its facade colour's red is over this many times its blue.
const ARCH_RED := 1.12

## A punched wall's alpha also says which is the last floor whose windows stand whole under its roof, with ROOF_CLEAR_M (m)
## of wall over them: LAST_FLOOR_FROM + 2 * (that floor modulo LAST_FLOORS), of 255. The shader draws no windows over it (V19).
const LAST_FLOOR_FROM := 56
const LAST_FLOORS := 64
const ROOF_CLEAR_M := 0.25

## Multipliers of the 32-bit mixer that turns an ID into a roll (Wellons' "lowbias32").
const MIX_A := 2146121005
const MIX_B := 2221713035
const _U32 := 0xFFFFFFFF


## One wall's window grid and finish. Distances along the wall are metres from [member origin], to the
## right as seen from inside, which is how the shader counts them.
class Wall:
	## The building's class code and ID.
	var cls := 0
	var id := 0
	## The building's own random number in [0, 1), from its ID.
	var roll := 0.0
	## One of the FINISH constants.
	var finish := 0
	## Whether the wall has windows at all, and whether it is a curtain wall.
	var windows := false
	var curtain := false
	## Whether the openings have segmental arches.
	var arched := false
	## Bay width, floor pitch and opening width, in metres.
	var bay_m := 0.0
	var floor_m := 0.0
	var open_w_m := 0.0
	## Bottom and top of an opening over its floor, in metres (the top of an arch is its crown).
	var sill_m := 0.0
	var lintel_m := 0.0
	## The point of the wall's line nearest the world's origin, at y = 0: bay 0 and floor 0 start here.
	var origin := Vector3.ZERO
	## Unit vectors along the wall and out of it, both level.
	var along := Vector3.RIGHT
	var out := Vector3.BACK

	## Metres along the wall from [member origin], and up from y = 0, of a world point.
	func place(p: Vector3) -> Vector2:
		return Vector2(p.x * along.x + p.z * along.z, p.y)

	## The point on the wall's face [param s] metres along it at height [param y].
	func point(s: float, y: float) -> Vector3:
		return origin + along * s + Vector3.UP * y

	## The bay and floor a world point is in.
	func cell(p: Vector3) -> Vector2i:
		var at := place(p)
		return Vector2i(floori(at.x / bay_m), floori(at.y / floor_m))

	## The middle of the opening in a bay and floor, on the wall's face.
	func centre(c: Vector2i) -> Vector3:
		return point((c.x + 0.5) * bay_m, c.y * floor_m + (sill_m + lintel_m) / 2.0)

	## The middles of the openings that fit whole between [param s0] and [param s1] metres along the wall
	## and between heights [param y0] and [param y1]: floor by floor, and along each floor.
	func centres(s0: float, s1: float, y0: float, y1: float) -> PackedVector3Array:
		var found := PackedVector3Array()
		if not windows:
			return found
		var half := open_w_m / 2.0
		for f in range(ceili((y0 - sill_m) / floor_m), floori((y1 - lintel_m) / floor_m) + 1):
			for b in range(ceili((s0 + half) / bay_m - 0.5), floori((s1 - half) / bay_m - 0.5) + 1):
				found.append(centre(Vector2i(b, f)))
		return found

	## The way along the wall from a world point to the middle of its bay.
	func to_bay(p: Vector3) -> Vector3:
		var s := place(p).x
		return along * ((floorf(s / bay_m) + 0.5) * bay_m - s)

	## The height of the next sill or lintel over [param y].
	func hold_over(y: float) -> float:
		var foot := floorf(y / floor_m) * floor_m
		if y < foot + sill_m:
			return foot + sill_m
		if y < foot + lintel_m:
			return foot + lintel_m
		return foot + floor_m + sill_m


## A vertex's class code, from its UV.
static func class_of(uv: Vector2) -> int:
	return roundi(uv.y) & ((1 << CLASS_BITS) - 1)


## A vertex's building ID, from its UV.
static func id_of(uv: Vector2) -> int:
	return (roundi(uv.y) >> CLASS_BITS) << LOW_BITS | roundi(uv.x)


## The UV that carries a building's ID and class, as `building_id.py`'s encode() writes it.
static func uv_of(id: int, cls: int) -> Vector2:
	return Vector2(id & ((1 << LOW_BITS) - 1), ((id >> LOW_BITS) << CLASS_BITS) | cls)


## A building's own random number in [0, 1), with 24 bits, so that a 32-bit float in the shader holds it.
static func roll_of(id: int) -> float:
	var h := id & _U32
	h ^= h >> 16
	h = (h * MIX_A) & _U32
	h ^= h >> 15
	h = (h * MIX_B) & _U32
	h ^= h >> 16
	return (h >> 8) / 16777216.0


## What a building's walls are made of, from its class and its roll (roll_of()).
static func finish_of(cls: int, roll: float) -> int:
	if cls == CLASS_CURTAIN:
		return FINISH_GLASS
	if cls == CLASS_BLANK:
		return FINISH_PAINTED
	if cls == CLASS_HOUSE or cls == CLASS_MIDRISE:
		if roll > STONE_OVER:
			return FINISH_STONE
		return FINISH_BRICK if cls == CLASS_MIDRISE and roll < BRICK_BELOW else FINISH_PAINTED
	return FINISH_NEUTRAL


## The last floor whose openings stand whole under a roof at height [param top], where they end [param lintel_m] over their floor.
static func last_floor(top: float, lintel_m: float) -> int:
	return floori((top - ROOF_CLEAR_M - lintel_m) / FLOOR_M)


## The same as a punched wall's facade colour carries it, modulo LAST_FLOORS.
static func last_floor_of(rgba: Color) -> int:
	return (rgba.a8 - LAST_FLOOR_FROM) / 2


## The normal an imported mesh keeps for a wall whose true normal is [param n]: Godot stores two 16-bit
## octahedral numbers. The grid is counted from the world's origin, so 3 hundred-thousandths of a radian
## move a window 0.3 m on a wall 10 km out. Give wall() the mesh's own normal, or this for one from a file.
static func stored_normal(n: Vector3) -> Vector3:
	# Scaled as a Vector2, so in 32 bits as the engine does it: in 64, 1 normal in 800 lands a step away.
	return Vector3.octahedron_decode((n.octahedron_encode() * 65535.0).floor() / 65535.0)


## The window grid and finish of one wall of a building.
##
## [param rgba] is its facade colour before any tint, with the openings in its alpha; [param point] is
## any point on the wall, and [param normal] the wall's normal as the mesh keeps it (see stored_normal()).
static func wall(cls: int, id: int, rgba: Color, point: Vector3, normal: Vector3) -> Wall:
	var w := Wall.new()
	w.cls = cls
	w.id = id
	w.roll = roll_of(id)
	w.finish = finish_of(cls, w.roll)
	w.windows = rgba.a >= WINDOWS_OVER
	w.curtain = rgba.a > CURTAIN_OVER
	var width := OPEN_W
	var height := OPEN_H
	w.bay_m = BAY_M
	w.floor_m = FLOOR_M
	if w.curtain:
		w.bay_m = CURTAIN_BAY_M
		w.floor_m = CURTAIN_FLOOR_M
		width = CURTAIN_OPEN_W
		height = CURTAIN_OPEN_H
	elif w.finish == FINISH_BRICK:
		w.bay_m = BRICK_BAY_M
		width = BRICK_OPEN_W
		# In whole steps of the 8-bit colour, so that this and the shader agree on a tie.
		w.arched = w.windows and rgba.r8 - rgba.b8 * ARCH_RED > 0.005
	elif w.finish == FINISH_STONE:
		w.bay_m = STONE_BAY_M
		height = STONE_OPEN_H
	w.open_w_m = width * w.bay_m
	w.sill_m = (OPEN_MID - height / 2.0) * w.floor_m
	w.lintel_m = (OPEN_MID + height / 2.0) * w.floor_m
	var level := Vector2(normal.x, normal.z)
	level = level.normalized() if level.length() > 1e-4 else Vector2(0.0, 1.0)
	w.out = Vector3(level.x, 0.0, level.y)
	w.along = Vector3(-level.y, 0.0, level.x)
	w.origin = w.out * (point.x * level.x + point.z * level.y)
	return w
