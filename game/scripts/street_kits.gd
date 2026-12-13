extends RefCounted
## What stands on a street site (task V7): shop fronts, entries, fire escapes, balconies, street lamps and roof pieces,
## each a pile of boxes worked out from V14's data alone. No node, mesh, ray or global random number is used here, so a
## worker thread can build a cell, and the same site always gives the same pieces.
##
## `deal()` reads a whole tile once and decides which site gets what, since a shop has to know its neighbours and a house
## has one front door. `dress()` and `crown()` then fill a `Pile` for one site or one roof. `street_detail.gd` calls them.
##
## Bays, openings and floors come from `facade_layout.gd` (V5), so a front covers whole bays and ends between two rows of
## windows, a house's door stands between two windows, and a landing lies under one. Pieces are V3's (`v3/street.gd`),
## in metres: +x along the wall, +y up and +z out of it, from the site's `at`.
##
## The ground is the plane of the site's two slopes, which V14 read from 0.5 to 3 m out from the wall.

const FacadeLayout = preload("res://scripts/facade_layout.gd")

## One draw call each, so a cell has at most six: big shapes, small ones, glass and lamps, snow heaps, sign letters, and
## whatever is on a roof, apart because its middle can be 100 m over the street and visibility ranges go by the middle.
enum Batch { FORM, FINE, GLASS, SNOW, SIGN, ROOF }
const BATCHES := 6
## Floats of one instance in a MultiMesh buffer: 12 of transform and 4 of colour. A sign's has 4 more, its word.
const STRIDE := 16
const SIGN_STRIDE := 20

## What `deal()` gives a site at its foot.
enum Kit { NONE, SHOP, ENTRY }
enum Style { CAFE, BOOKS, HOTEL }
## The words on the signs, by style.
const WORDS := ["CAFE", "BOOKS", "H\nO\nT\nE\nL"]

# A glass box's alpha says what is behind it (shaders/street_glass.gdshader).
const DARK := 0.0
const LAMP := 0.5
const ROOM := 1.0

# V3's paints.
const SNOW := Color("e5efff")
const IRON := Color("263244")
const GOLD := Color("ffca83")
const LETTER := Color("ffe5ad")
const PANE := Color("384553")
const BRICK := Color("884539")
const CONCRETE := Color("9a9ca0")
const PLATE := Color("346272")
const ROOFING := Color("514342")
const STONES: Array[Color] = [Color("c7a47c"), Color("aeb9bd"), Color("a46a4f")]
## Awnings, fascias and shop doors, by style. V3's is the first of each.
const TRIMS: Array = [
	[Color("884539"), Color("2f5a4a"), Color("7a3040")],
	[Color("245459"), Color("3a4668"), Color("5a4630")],
	[Color("514342"), Color("3c4a40"), Color("4a3a52")],
]
## House doors, and what is round them.
const DOORS: Array[Color] = [Color("7a2e2c"), Color("2f5a4a"), Color("2c4668"), Color("c08a3c"), Color("3c3a3e")]
const CASING := Color("d9dad6")

## OSM `building` values with a shop at the street, and those that are homes.
const SHOPS := ["retail", "commercial", "hotel", "office", "restaurant"]
const HOMES := ["house", "detached", "semidetached_house", "terrace", "bungalow", "residential"]
## Streets with shops on them. Three buildings in five are tagged only "yes", and what is left to tell a shop from a
## house is the street's class and the roof's area.
const BUSY := ["primary", "secondary", "tertiary", "trunk", "pedestrian", "living_street"]
const SHOP_M2 := 350.0       # roof of an untagged building with a shop on such a street
const FLATS_SHOP_M2 := 600.0 # roof of an apartment building with one
const HOME_M2 := Vector2(70.0, 350.0)  # roof of an untagged building with a house's door: less is a garage
## Share of the sites that could have a front and do, retail aside, where all do. V3 put one every 30 m or so of side.
const SHOP_SHARE := 0.65

# Front and entry.
const DEPTH_M := 1.6         # what V14 found clear in front of the wall, at the foot: 57_street_sites.py DEPTH_M
const EDGE_M := 0.3          # of wall left bare at each end of a site, under the cornice's overhang
const FRONT_MAX_M := 8.0     # widest front: V3's was 7.4
const FRONT_MIN_M := 2.9     # narrowest: one bay of plain masonry, a door and a window
const PANE_M := 1.4          # about as wide as a shop's pane is
const RISE_MAX_M := 1.7      # the ground may rise along a front
const FOUNDATION_M := 0.3    # every wall, pier and step goes this far under the lowest ground it stands on
const HEAD_M := 2.55         # of headroom over the highest ground in front, under the display's head
const CORNICE_M := 0.5       # tall, with its snow
const CLEAR_M := 0.05        # between a cornice or a landing and the openings
const DISPLAY_M := 0.55      # the windows stand in front of the recessed door
const STEP_M := 0.19         # highest riser
const TREAD_M := 0.29
const PORCH_M := 1.55        # how far an entry's lowest step reaches

# Stairs and balconies.
const ESCAPE_HALF_M := 2.4   # V3's fire escape: its two platforms stand 1.96 m off the middle
const FLOORS_MAX := 6
const RAIL_M := 1.2          # a landing's rail with its snow, over the landing

# Lamps.
const LAMP_KERB_M := 0.6     # a post stands this far behind the kerb
const LAMP_REACH_M := 9.0    # past this the kerb is too far from the wall for the site's ground to mean anything
const LAMP_GAP_M := 24.0     # least distance between two posts
const LAMP_RUN_M := 3.0      # kept clear each side of a run's line: V14 clears 6 m, but only as far out as DEPTH_M
const LAMP_WALK_M := 0.9     # kept clear of a mapped sidewalk's middle: half of PROWAG R302.2's 48 in, and the post
const LAMP_HEAD := Vector3(0.0, 5.68, 1.2)

const PARAPET_MAX_M := 45.0  # tallest wall with a parapet: nobody in the street sees a higher one


## The pieces of one cell: a buffer for each batch, ready for `MultiMesh.buffer`, and what each one covers.
class Pile extends RefCounted:
	## World position the rows are counted from, to keep their floats small.
	var origin := Vector3.ZERO
	## The site's or roof's own axes, from `origin`. Every piece is placed in it.
	var frame := Transform3D.IDENTITY
	var rows: Array[PackedFloat32Array] = []
	var bounds: Array[AABB] = []
	## The lamps: `{"base", "head"` (from `origin`), `"rows": [[batch, from, to], ...]}`, the post's rows in each batch, so that
	## the main thread can stand it on the terrain.
	var lamps: Array[Dictionary] = []

	func _init(at := Vector3.ZERO) -> void:
		origin = at
		for i in BATCHES:
			rows.append(PackedFloat32Array())
			bounds.append(AABB())

	func is_empty() -> bool:
		return rows.all(func(r: PackedFloat32Array) -> bool: return r.is_empty())

	func count(batch: int) -> int:
		return rows[batch].size() / (SIGN_STRIDE if batch == Batch.SIGN else STRIDE)

	func instances() -> int:
		var n := 0
		for i in BATCHES:
			n += count(i)
		return n

	func bytes() -> int:
		var n := 0
		for r in rows:
			n += r.size() * 4
		return n

	## A box `size` across, centred on `at`.
	func box(batch: int, at: Vector3, size: Vector3, paint: Color, turn := Basis.IDENTITY) -> void:
		_add(batch, frame * Transform3D(turn * Basis.from_scale(size), at), paint, AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE))

	## A box from `y0` up to `y1`, centred on `x` and `z`.
	func post(batch: int, x: float, z: float, y0: float, y1: float, width: float, depth: float, paint: Color) -> void:
		if y1 > y0:
			box(batch, Vector3(x, (y0 + y1) / 2.0, z), Vector3(width, y1 - y0, depth), paint)

	## A heap of snow whose foot lies along `along` and `across`, both its whole lengths, and `tall` high.
	func heap(at: Vector3, along: Vector3, across: Vector3, tall: float) -> void:
		_add(Batch.SNOW, frame * Transform3D(Basis(along, Vector3.UP * tall, across), at), SNOW, AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE))

	## The word `word` of WORDS, facing +z of `turn`.
	func letters(at: Vector3, turn: Basis, word: int) -> void:
		var tall := 1.75 if word == Style.HOTEL else 0.5
		_add(Batch.SIGN, frame * Transform3D(turn, at), LETTER, AABB(Vector3(-1.1, -tall, 0.0), Vector3(2.2, tall * 2.0, 0.02)))
		rows[Batch.SIGN].append_array(PackedFloat32Array([word, 0.0, 0.0, 0.0]))

	func _add(batch: int, t: Transform3D, paint: Color, unit: AABB) -> void:
		var b := t.basis
		var o := t.origin
		var fresh := rows[batch].is_empty()
		rows[batch].append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
				paint.r, paint.g, paint.b, paint.a]))
		var covers := t * unit
		bounds[batch] = covers if fresh else bounds[batch].merge(covers)


## A site as the kits use it: its axes, its ground, and V5's window grid on its wall.
class Spot extends RefCounted:
	var at: Vector3
	var out: Vector3
	var across: Vector3       # +x of the kit: along the wall, from the first end of `wall_xz` to the second
	var grid: FacadeLayout.Wall
	var here: float           # the site's middle along the wall, in the grid's own metres, which run the other way
	var half: float           # of the usable width
	var rise: float           # slope of the ground along +x, and along +z
	var fall: float
	var top: float            # height of the wall over `at` that is sure to be there
	var roofed: bool          # whether the roof over it is known, and so how high the whole width goes
	var clear: float          # to the kerb

	func _init(site: Dictionary) -> void:
		at = Vector3(site.at[0], site.at[1], site.at[2])
		out = Vector3(site.normal[0], 0.0, site.normal[1]).normalized()
		across = Vector3.UP.cross(out)
		grid = wall_of(site)
		here = grid.place(at).x
		half = site.width_m / 2.0
		rise = site.slope_along
		fall = site.slope_out
		roofed = site.get("roof_y") != null
		# The wall's top is measured at the site's middle only, where a narrower tier may stand.
		top = (minf(site.wall_top_y, site.roof_y) if roofed else float(site.wall_top_y)) - at.y
		clear = site.clearance_m

	## V5's window grid on a site's wall, as the shader draws it there: from the normal of the mesh's own face, which a site
	## has in `face`. `normal` is the whole wall's, up to 0.1 m of bends straightened, and puts windows up to 1.9 m out.
	static func wall_of(site: Dictionary) -> FacadeLayout.Wall:
		var c: Array = site.facade_rgba
		var face: Array = site.get("face", site.normal)  # sites written before V7 have none
		var normal := Vector3(face[0], 0.0, face[1]).normalized()
		return FacadeLayout.wall(int(site.building_class), int(site.building_id), Color8(int(c[0]), int(c[1]), int(c[2]), int(c[3])),
				Vector3(site.at[0], site.at[1], site.at[2]), FacadeLayout.stored_normal(normal))

	func ground(x: float, z: float) -> float:
		return rise * x + fall * (z - 0.5)

	## The highest or lowest ground of a rectangle. A plane has both at its corners.
	func high(x0: float, x1: float, z0: float, z1: float) -> float:
		return maxf(maxf(ground(x0, z0), ground(x0, z1)), maxf(ground(x1, z0), ground(x1, z1)))

	func low(x0: float, x1: float, z0: float, z1: float) -> float:
		return minf(minf(ground(x0, z0), ground(x0, z1)), minf(ground(x1, z0), ground(x1, z1)))

	## Where a line between two bays is, in the kit's x.
	func line(k: int) -> float:
		return here - k * grid.bay_m

	## The lowest height, `y` or over, where a band `tall` fits between two rows of openings.
	func between_openings(y: float, tall: float) -> float:
		if not grid.windows:
			return y
		var pitch := grid.floor_m
		var world := y + at.y
		for f in range(floori(world / pitch) - 1, floori(world / pitch) + 3):
			var from := maxf(world, f * pitch + grid.lintel_m + CLEAR_M)
			if from <= (f + 1) * pitch + grid.sill_m - CLEAR_M - tall:
				return from - at.y
		return INF


## Decides what every site and roof of one tile gets, in the order of their IDs, so nothing depends on which cells are up.
##
## `cells` is a tile file's own `cells`, whose sites gain `kit`, `style`, `sign`, `lamp`, `home` and `roof_y`, and whose roofs
## gain `facing` (the way out of one of the building's walls, or null) and `home`. `runs` are the courses' lines in plan, which
## lamps keep clear of.
##
## What a site can't know stays undressed: one marked `uncertain` gets nothing at its foot, and an untagged building
## whose roof is in another tile is neither shop nor house. A house with several sites has its door at one.
static func deal(cells: Dictionary, runs: Array = []) -> void:
	var roofs := {}
	var by_id := {}
	for key: String in cells:
		for roof: Dictionary in cells[key].roofs:
			roofs[roof.id] = roof
			roof["facing"] = null
			roof["home"] = false
		for site: Dictionary in cells[key].sites:
			by_id[site.id] = site
	var ids := by_id.keys()
	ids.sort()
	var sites := ids.map(func(id: String) -> Dictionary: return by_id[id])
	var doors := {}  # roof or building -> the site its door is at
	for site: Dictionary in sites:
		var roof: Variant = roofs.get(site.roof)
		site["roof_y"] = roof.at[1] if roof != null else null
		site["style"] = -1
		site["sign"] = false
		site["lamp"] = false
		site["home"] = is_home(site, roof)
		site["kit"] = _kit(site, roof)
		if roof != null and roof.facing == null:
			roof.facing = site.normal
			roof.home = site.home
		if site.kit == Kit.ENTRY:
			var building: Variant = site.roof if site.roof != null else site.building_id
			var other: Variant = doors.get(building)
			if site.roof != null and roof == null:
				site.kit = Kit.NONE  # the tile with the roof has the door
			elif other == null or _better_door(site, other):
				if other != null:
					other.kit = Kit.NONE
				doors[building] = site
			else:
				site.kit = Kit.NONE
	_styles(sites)
	_lamps(sites, _runs_in(cells, runs))


static func _kit(site: Dictionary, roof: Variant) -> Kit:
	var cls := int(site.building_class)
	if site.uncertain or cls == FacadeLayout.CLASS_LANDMARK or cls == FacadeLayout.CLASS_BLANK:
		return Kit.NONE
	var kind: String = site.building if site.building != null else "yes"
	var area: float = roof.area_m2 if roof != null else NAN  # no comparison with it holds
	var busy: bool = site.street in BUSY
	if kind in SHOPS or (kind == "yes" and busy and area >= SHOP_M2) or (kind == "apartments" and busy and area >= FLATS_SHOP_M2):
		return Kit.SHOP if kind == "retail" or _roll(site.id, "shop") < SHOP_SHARE else Kit.NONE
	if kind == "apartments" or site.home:
		return Kit.ENTRY
	return Kit.NONE


## Whether a site's building is somebody's house, as far as its tags and its roof say.
static func is_home(site: Dictionary, roof: Variant) -> bool:
	if site.building in HOMES:
		return true
	return (site.building == null or site.building == "yes") and roof != null and roof.area_m2 >= HOME_M2.x and roof.area_m2 <= HOME_M2.y


# The flatter site, then the wider one, then the first by name.
static func _better_door(a: Dictionary, b: Dictionary) -> bool:
	var steep_a := snappedf(absf(a.slope_along) + absf(a.slope_out), 0.1)
	var steep_b := snappedf(absf(b.slope_along) + absf(b.slope_out), 0.1)
	if steep_a != steep_b:
		return steep_a < steep_b
	if a.width_m != b.width_m:
		return a.width_m > b.width_m
	return a.id < b.id


# A shop differs from the ones beside it, and from the ones round it as far as three styles go. Of a wall's stretches each
# has two beside it, so one style of three is always left.
static func _styles(sites: Array) -> void:
	var near := {}  # 32 m square -> the shops dealt in it
	for site: Dictionary in sites:
		if site.kit != Kit.SHOP:
			continue
		var p := Vector2(site.at[0], site.at[2])
		var square := Vector2i((p / 32.0).floor())
		var cost := [0.0, 0.0, 0.0]
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for other: Dictionary in near.get(square + Vector2i(dx, dz), []):
					var d := p.distance_to(Vector2(other.at[0], other.at[2]))
					if d < 28.0:
						cost[other.style] += 100.0 if other.wall == site.wall and d <= (site.width_m + other.width_m) * 0.51 else 2.0 - d / 28.0
		var first := Style.HOTEL if site.building == "hotel" else (Style.CAFE if _roll(site.id, "style") < 0.55 else Style.BOOKS)
		cost[first] -= 0.5
		site.style = cost.find(cost.min())
		# An office with a hotel's sign on it would be wrong about what it is.
		site.sign = site.style != Style.HOTEL or site.building in [null, "yes", "apartments", "hotel"]
		if not near.has(square):
			near[square] = []
		near[square].append(site)


# Posts LAMP_GAP_M apart, at kerbs the site is sure of.
static func _lamps(sites: Array, runs: Array) -> void:
	var near := {}
	for site: Dictionary in sites:
		if site.uncertain or site.clearance_m > LAMP_REACH_M:
			continue
		var z := lamp_out(site)
		if site.sidewalk_m != null and absf(site.sidewalk_m - z) < LAMP_WALK_M:
			continue
		var p := lamp_xz(site)
		var square := Vector2i((p / LAMP_GAP_M).floor())
		var free := true
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for q: Vector2 in near.get(square + Vector2i(dx, dz), []):
					free = free and p.distance_to(q) >= LAMP_GAP_M
		for run: PackedVector2Array in (runs if free else []):
			for i in range(0, run.size(), 2):
				free = free and p.distance_to(Geometry2D.get_closest_point_to_segment(p, run[i], run[i + 1])) >= LAMP_RUN_M
		if free:
			site.lamp = true
			if not near.has(square):
				near[square] = []
			near[square].append(p)


## How far out from the wall a site's lamp post stands. It is the site's clearance less LAMP_KERB_M from a point of its
## wall, so no road is nearer to it than LAMP_KERB_M.
static func lamp_out(site: Dictionary) -> float:
	return site.clearance_m - LAMP_KERB_M


## Where a site's lamp post stands, in world x and z.
static func lamp_xz(site: Dictionary) -> Vector2:
	var out := Vector2(site.normal[0], site.normal[1]).normalized()
	return Vector2(site.at[0], site.at[2]) + out * lamp_out(site) + Vector2(out.y, -out.x) * _lamp_x(site)


# Beside the front and not before its door, still over the site's own stretch of wall.
static func _lamp_x(site: Dictionary) -> float:
	return site.width_m / 2.0 - 0.6


# The segments of the courses' lines that pass near these cells, as pairs of points.
static func _runs_in(cells: Dictionary, runs: Array) -> Array:
	var keep := []
	var covers := Rect2()
	for key: String in cells:
		for site: Dictionary in cells[key].sites:
			var p := Rect2(site.at[0], site.at[2], 0.0, 0.0)
			covers = p if not covers.has_area() and covers.position == Vector2.ZERO else covers.merge(p)
	covers = covers.grow(DEPTH_M + LAMP_REACH_M + LAMP_RUN_M)
	for line: PackedVector2Array in runs:
		var pairs := PackedVector2Array()
		for i in range(1, line.size()):
			if covers.intersects(Rect2(line[i - 1], Vector2.ZERO).expand(line[i]).grow(0.01)):
				pairs.append(line[i - 1])
				pairs.append(line[i])
		if not pairs.is_empty():
			keep.append(pairs)
	return keep


# A number in [0, 1) of a site's own for each thing decided about it. String.hash() is the same on every machine.
static func _roll(id: String, what: String) -> float:
	return FacadeLayout.roll_of((what + id).hash())


## Puts a dealt site's pieces on `pile`.
static func dress(pile: Pile, site: Dictionary) -> void:
	var spot := Spot.new(site)
	var axes := Basis(spot.across, Vector3.UP, spot.out)
	var rng := RandomNumberGenerator.new()
	rng.seed = String(site.id).hash()
	pile.frame = Transform3D(axes, spot.at - pile.origin)
	if site.lamp:
		_lamp(pile, spot, site)
	var over := 0.0  # height the wall is free from
	if site.kit == Kit.SHOP:
		over = _front(pile, spot, site, rng)
	elif site.kit == Kit.ENTRY:
		over = _entry(pile, spot, site, rng)
	if over > 0.0 and spot.roofed and not site.home:
		_stack(pile, spot, over, site, rng)
	if not site.home and spot.roofed and absf(site.roof_y - site.wall_top_y) < 0.2 and spot.top < PARAPET_MAX_M:
		var width: float = site.width_m
		pile.box(Batch.ROOF, Vector3(0.0, spot.top + 0.28, -0.13), Vector3(width, 0.68, 0.42), IRON)
		pile.box(Batch.ROOF, Vector3(0.0, spot.top + 0.66, -0.11), Vector3(width, 0.18, 0.57), SNOW)


# A shop front over whole bays of the wall. Returns the height its sign ends at, or 0 where none fits.
static func _front(p: Pile, w: Spot, site: Dictionary, rng: RandomNumberGenerator) -> float:
	var bay := w.grid.bay_m
	var room := w.half - EDGE_M
	var first := ceili((w.here - room) / bay)
	var last := floori((w.here + room) / bay)
	var bays := mini(last - first, floori(FRONT_MAX_M / bay))
	while bays > 0 and absf(w.rise) * bays * bay > RISE_MAX_M:
		bays -= 1
	if bays * bay < FRONT_MIN_M:
		return 0.0
	var k := clampi(roundi(w.here / bay - bays / 2.0), first, last - bays)
	var x0 := w.line(k + bays)
	var x1 := w.line(k)
	var panes := bays * maxi(roundi(bay / PANE_M), 1)
	var pitch := (x1 - x0) / panes
	var door := rng.randi_range(0, panes - 1)
	var entry := x0 + (door + 0.5) * pitch

	# Heights over `at`. The door's floor is on its own ground, the head clears the highest, and the cornice goes in the
	# first band of wall between two rows of windows.
	var floor_y := w.high(entry - pitch / 2.0, entry + pitch / 2.0, 0.2, 1.2) + 0.04
	var head := maxf(floor_y + 2.75, w.high(x0, x1, 0.0, DEPTH_M) + HEAD_M)
	var cornice := w.between_openings(head + 0.35, CORNICE_M)
	if cornice + CORNICE_M + CLEAR_M > w.top:
		return 0.0
	head = maxf(head, cornice - 0.75)
	var base := w.low(x0, x1, 0.0, 1.1) - FOUNDATION_M

	var style: int = site.style
	var trim: Color = TRIMS[style][rng.randi_range(0, 2)]
	var stone := STONES[style]
	var mid := (x0 + x1) / 2.0
	var span := x1 - x0
	var facade := p.frame
	p.post(Batch.FORM, mid, 0.09, base, cornice, span, 0.2, IRON)
	p.post(Batch.FORM, mid, 0.46, head, cornice, span + 0.1, 0.9, trim)
	for i in panes:
		var x := x0 + (i + 0.5) * pitch
		var foot := w.low(x - pitch / 2.0, x + pitch / 2.0, 0.0, 1.1) - FOUNDATION_M
		if i == door:
			_door(p, w, x, pitch, floor_y, head, foot, trim, stone)
			continue
		var sill := maxf(floor_y + 0.6, w.high(x - pitch / 2.0, x + pitch / 2.0, 0.0, 1.1) + 0.45)
		p.frame = facade.translated_local(Vector3(0.0, 0.0, DISPLAY_M))
		if head - sill < 0.9:  # the street has climbed past the window
			p.post(Batch.FORM, x, 0.33, foot, head, pitch, 0.26, trim)
			p.frame = facade
			continue
		var lit := rng.randf() >= 0.22
		p.post(Batch.GLASS, x, 0.21, sill - 0.1, head, pitch - 0.18, 0.07, Color(GOLD, ROOM) if lit else Color(PANE, DARK))
		p.box(Batch.FINE, Vector3(x, head - 0.45, 0.27), Vector3(pitch, 0.09, 0.12), trim)
		p.box(Batch.FINE, Vector3(x, head - 0.2, 0.27), Vector3(0.055, 0.47, 0.1), IRON)
		p.post(Batch.FORM, x, 0.33, foot, sill - 0.06, pitch, 0.26, trim)
		p.box(Batch.FORM, Vector3(x, sill - 0.02, 0.39), Vector3(pitch, 0.09, 0.32), SNOW)
		_display(p, x, sill, head, pitch, style, trim, lit)
		p.frame = facade
	for i in panes + 1:
		var x := x0 + i * pitch
		var foot := w.low(x, x, 0.0, 1.1) - FOUNDATION_M
		p.post(Batch.FORM, x, 0.46, foot, head + 0.05, 0.18, 0.96, stone)
		p.box(Batch.FINE, Vector3(x, head + 0.07, 0.55), Vector3(0.32, 0.18, 1.02), stone)
		if style == Style.HOTEL:
			p.post(Batch.FORM, x, 0.56, foot, w.ground(x, 0.5) + 0.97, 0.32, 1.06, stone)

	# A café's striped awning, a bookshop's shallow canopy, or a canopy over the hotel's door alone.
	var reach: float = [1.45, 1.05, 1.2][style]
	var cover := pitch + 0.52 if style == Style.HOTEL else span + 0.35
	p.frame = facade * Transform3D(Basis(Vector3.RIGHT, 0.25 if style == Style.CAFE else 0.0),
			Vector3(entry if style == Style.HOTEL else mid, head + 0.32, 0.1))
	p.box(Batch.FORM, Vector3(0.0, 0.0, reach / 2.0), Vector3(cover, 0.2, reach), trim)
	p.box(Batch.FORM, Vector3(0.0, -0.1, reach), Vector3(cover, 0.3, 0.1), trim)
	p.box(Batch.FORM, Vector3(0.0, 0.14, reach / 2.0), Vector3(cover + 0.06, 0.13, reach + 0.07), SNOW)
	for i in 5:
		p.heap(Vector3(cover * (i - 2) / 5.0, 0.17, reach * 0.6), Vector3.RIGHT * cover * 0.3, Vector3.BACK * reach * 0.75, rng.randf_range(0.07, 0.17))
	if style == Style.CAFE:
		for stripe in 9:
			p.box(Batch.FINE, Vector3((stripe - 4) * cover / 9.0, -0.1, reach + 0.055), Vector3(cover / 18.0, 0.3, 0.025), LETTER)
	p.frame = facade
	p.box(Batch.FORM, Vector3(mid, cornice + 0.165, 0.46), Vector3(span + 0.32, 0.33, 1.04), stone)
	p.box(Batch.FORM, Vector3(mid, cornice + 0.405, 0.53), Vector3(span + 0.55, 0.15, 1.19), SNOW)

	# The sign goes at the end away from the door, where the wall is high enough to hold it.
	var over := cornice + CORNICE_M
	if site.sign:
		over = _blade(p, w, (x0 + 0.34) if entry > mid else (x1 - 0.34), over + 0.25, style, trim, over)
	for side: float in [-1.0, 1.0]:
		var end := x1 if side > 0.0 else x0
		var gap := entry + side * (pitch / 2.0 + 0.22)
		if (end - gap) * side > 0.75:
			_drift(p, w, (end + gap) / 2.0, 1.08, absf(end - gap), 1.0, rng.randf_range(0.35, 0.6))
	return over


# The way in, set back behind the line of the windows, with a step under it and a light in its soffit.
static func _door(p: Pile, w: Spot, x: float, pitch: float, floor_y: float, head: float, foot: float, trim: Color, stone: Color) -> void:
	var top := floor_y + 2.35
	p.post(Batch.GLASS, x, 0.21, top, head, pitch - 0.18, 0.07, Color(GOLD, ROOM))
	p.post(Batch.FORM, x, 0.24, floor_y, top, pitch - 0.23, 0.1, trim)
	p.box(Batch.GLASS, Vector3(x, floor_y + 1.45, 0.31), Vector3(pitch - 0.46, 1.39, 0.05), Color(PANE, DARK))
	p.box(Batch.FINE, Vector3(x + pitch * 0.31, floor_y + 1.05, 0.37), Vector3(0.045, 0.42, 0.055), stone)
	for side: float in [-1.0, 1.0]:
		p.post(Batch.FORM, x + side * (pitch / 2.0 - 0.1), 0.54, floor_y, top + 0.1, 0.16, 0.79, stone)
	p.box(Batch.FORM, Vector3(x, top + 0.09, 0.6), Vector3(pitch, 0.16, 0.88), trim)
	p.box(Batch.GLASS, Vector3(x, top - 0.01, 0.65), Vector3(pitch * 0.52, 0.035, 0.1), Color(GOLD, LAMP))
	p.post(Batch.FORM, x, 0.62, foot, floor_y, pitch, 1.16, stone)
	var drop := floor_y - w.ground(x, 1.35)
	if drop > STEP_M:
		p.post(Batch.FORM, x, 1.36, foot, floor_y - drop / 2.0, pitch, 0.32, stone)


# V3's window displays: silhouettes against the lit back of the window, with no glass to see through. The frame is at the
# window's line.
static func _display(p: Pile, x: float, sill: float, head: float, pitch: float, style: int, trim: Color, lit: bool) -> void:
	var width := pitch - 0.18
	var bar := head - 0.5  # the transom
	if style == Style.BOOKS:
		for row in 3:
			var y := sill + 0.2 + row * 0.38
			if y + 0.35 > bar:
				break
			p.box(Batch.FINE, Vector3(x, y, 0.33), Vector3(width, 0.06, 0.13), IRON)
			for book in 6:
				var h := 0.15 + 0.13 * absf(sin(x * 4.0 + row + book * 2.0))
				p.box(Batch.FINE, Vector3(x + width * (book - 2.5) / 7.0, y + h / 2.0, 0.31), Vector3(width / 10.0, h, 0.09), [BRICK, IRON, trim][(book + row) % 3])
	elif style == Style.CAFE:
		p.box(Batch.FINE, Vector3(x, sill + 0.34, 0.31), Vector3(width, 0.14, 0.12), trim)
		for side: float in [-1.0, 1.0]:
			var at := x + side * width * 0.23
			p.post(Batch.FINE, at, 0.31, bar - 0.42, bar, 0.025, 0.04, IRON)
			p.box(Batch.FINE, Vector3(at, bar - 0.47, 0.32), Vector3(0.33, 0.13, 0.14), IRON)
			p.box(Batch.GLASS, Vector3(at, bar - 0.56, 0.32), Vector3(0.23, 0.08, 0.12), Color(LETTER, LAMP) if lit else Color(PANE, DARK))
			p.box(Batch.FINE, Vector3(at, sill + 0.5, 0.32), Vector3(0.17, 0.2, 0.1), IRON)
	else:
		for side: float in [-1.0, 1.0]:
			p.post(Batch.FINE, x + side * width * 0.34, 0.29, sill, bar, width * 0.24, 0.06, trim)
		p.post(Batch.FINE, x, 0.34, sill, bar, 0.055, 0.1, IRON)


# A sign out over the sidewalk from `low` up. Returns where the wall is free again, `over` where no sign fits.
static func _blade(p: Pile, w: Spot, x: float, low: float, style: int, trim: Color, over: float) -> float:
	var size := Vector3(0.18, 3.35, 0.98) if style == Style.HOTEL else Vector3(0.18, 0.95, 2.15)
	if low + size.y + 0.15 > w.top or 0.56 + size.z > w.clear - 0.5:
		return over
	var wall := p.frame
	var middle := Vector3(x, low + size.y / 2.0, 0.56 + size.z / 2.0)
	for side: float in [-1.0, 1.0]:
		p.box(Batch.FINE, Vector3(x, middle.y + side * size.y * 0.36, 0.31), Vector3(0.1, 0.1, 0.64), IRON)
	p.box(Batch.FORM, middle, size, trim)
	p.box(Batch.FORM, middle + Vector3.UP * (size.y / 2.0 + 0.055), Vector3(0.26, 0.12, size.z + 0.09), SNOW)
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		p.frame = wall * Transform3D(turn, middle)
		p.box(Batch.FINE, Vector3(0.0, 0.0, 0.095), Vector3(size.z - 0.1, size.y - 0.1, 0.025), IRON)
		p.letters(Vector3(0.0, 0.0, 0.112), Basis.IDENTITY, style)
	p.frame = wall
	return low + size.y + 0.3


# Snow against the foot of the wall, lying on the ground's own slope, with its toe just under the surface.
static func _drift(p: Pile, w: Spot, x: float, z: float, length: float, width: float, tall: float) -> void:
	p.heap(Vector3(x, w.ground(x, z) - 0.07, z), Vector3(length, w.rise * length, 0.0), Vector3(0.0, w.fall * width, width), tall)


# A door with steps up to it and a roof over it, between two windows of the wall. Returns the height the wall is free from,
# or 0 where none fits.
static func _entry(p: Pile, w: Spot, site: Dictionary, rng: RandomNumberGenerator) -> float:
	var home: bool = site.building != "apartments"
	var bay := w.grid.bay_m
	var x := w.line(roundi(w.here / bay)) if w.grid.windows else 0.0
	var casing := minf(bay - w.grid.open_w_m - 0.04 if w.grid.windows else 1.3, 1.3)
	var half := 1.0 if home else 1.25
	if casing < 0.95 or absf(x) + half + 0.2 > w.half:
		return 0.0
	# One riser over the highest ground under it, and no more steps than reach PORCH_M.
	var floor_y := w.high(x - half, x + half, 0.0, PORCH_M) + 0.14
	var risers := maxi(ceili((floor_y - w.ground(x, PORCH_M)) / STEP_M), 1)
	if risers > 3 or floor_y + 3.0 > w.top:
		return 0.0
	var landing := PORCH_M - (risers - 1) * TREAD_M
	var foot := w.low(x - half, x + half, 0.0, PORCH_M) - FOUNDATION_M
	var riser := (floor_y - w.ground(x, PORCH_M)) / risers
	p.post(Batch.FORM, x, landing / 2.0 - 0.05, foot, floor_y, half * 2.0, landing + 0.1, CONCRETE)
	for i in risers - 1:
		p.post(Batch.FORM, x, landing + (i + 0.5) * TREAD_M, foot, floor_y - (i + 1) * riser, half * 2.0 - 0.1, TREAD_M, CONCRETE)

	var paint := DOORS[rng.randi_range(0, DOORS.size() - 1)]
	var lit := rng.randf() < 0.6
	p.post(Batch.FORM, x, 0.05, floor_y, floor_y + 2.3, casing, 0.16, CASING)
	p.post(Batch.FORM, x, 0.1, floor_y, floor_y + 2.1, casing - 0.18, 0.12, paint)
	p.box(Batch.GLASS, Vector3(x, floor_y + 1.6, 0.17), Vector3(casing - 0.5, 0.62, 0.03), Color(GOLD, ROOM) if lit else Color(PANE, DARK))
	p.box(Batch.FINE, Vector3(x + casing * 0.3, floor_y + 1.0, 0.19), Vector3(0.05, 0.14, 0.07), STONES[0])

	var roof := floor_y + 2.55
	var trim: Color = CASING if home else IRON
	p.box(Batch.FORM, Vector3(x, roof, landing / 2.0 + 0.05), Vector3(half * 2.0 + 0.3, 0.16, landing + 0.2), trim)
	p.box(Batch.FORM, Vector3(x, roof + 0.13, landing / 2.0 + 0.05), Vector3(half * 2.0 + 0.36, 0.12, landing + 0.26), SNOW)
	p.heap(Vector3(x, roof + 0.17, landing / 2.0), Vector3.RIGHT * half * 1.9, Vector3.BACK * landing, rng.randf_range(0.1, 0.22))
	p.box(Batch.GLASS, Vector3(x, roof - 0.14, landing * 0.55), Vector3(0.2, 0.14, 0.2), Color(GOLD, LAMP))
	for side: float in [-1.0, 1.0]:
		var at := x + side * (half - 0.09)
		if home:
			p.post(Batch.FORM, at, landing - 0.1, floor_y, roof, 0.13, 0.13, trim)
		else:  # a canopy on two braces, with nothing standing on the sidewalk
			p.box(Batch.FINE, Vector3(at, roof + 0.4, landing * 0.4), Vector3(0.05, 0.05, landing * 0.95), IRON, Basis(Vector3.RIGHT, 0.55))
		p.box(Batch.FINE, Vector3(at, floor_y + 0.92, landing / 2.0), Vector3(0.08, 0.07, landing - 0.1), trim)
		p.box(Batch.FINE, Vector3(at, floor_y + 0.97, landing / 2.0), Vector3(0.1, 0.06, landing - 0.1), SNOW)
		for bar in 4:
			p.post(Batch.FINE, at, landing * (bar + 0.5) / 4.0 - 0.05, floor_y, floor_y + 0.9, 0.045, 0.045, trim)
		if absf(x + side * (half + 1.0)) < w.half:
			_drift(p, w, x + side * (half + 0.75), 0.5, 1.5, 0.95, rng.randf_range(0.25, 0.45))
	return roof + 0.6


# Landings under whole openings of the wall, each floor from `over` up: a fire escape with open stairs on a brick wall of two
# floors or more, a balcony otherwise.
static func _stack(p: Pile, w: Spot, over: float, site: Dictionary, rng: RandomNumberGenerator) -> void:
	var lot := rng.randf()
	if not w.grid.windows or w.grid.curtain or lot > 0.7:
		return
	var pitch := w.grid.floor_m
	var first := ceili((maxf(over, w.high(-w.half, w.half, 0.0, DEPTH_M) + 3.6) + w.at.y + 0.12 - w.grid.sill_m) / pitch)
	var floors := mini(floori((w.top + w.at.y - 0.35 - w.grid.lintel_m) / pitch) - first + 1, FLOORS_MAX)
	if floors < 1:
		return
	var escape: bool = w.grid.finish == FacadeLayout.FINISH_BRICK and floors > 1 and lot < 0.45
	# An escape's two platforms each lie under a window, so its middle is on the line between two bays.
	var half := ESCAPE_HALF_M if escape else minf(w.grid.bay_m / 2.0 - 0.06, 1.84)
	var x := w.line(roundi(w.here / w.grid.bay_m)) if escape else w.line(floori(w.here / w.grid.bay_m)) - w.grid.bay_m / 2.0
	if absf(x) + half + 0.1 > w.half:
		return
	var wall := p.frame
	for i in floors:
		p.frame = wall.translated_local(Vector3(x, (first + i) * pitch + w.grid.sill_m - 0.12 - w.at.y, 0.0))
		_landing(p, half, escape)
		if escape and i > 0:
			_stairs(p, 1.0 if i % 2 else -1.0, pitch)
	p.frame = wall


static func _landing(p: Pile, half: float, escape: bool) -> void:
	var paint := IRON if escape else STONES[1]
	var depth := 1.64 if escape else 1.32
	for side: float in [-1.0, 1.0]:
		if escape:  # two platforms, with the stairwell between them
			p.box(Batch.FORM, Vector3(side * 1.96, 0.0, depth / 2.0), Vector3(0.9, 0.15, depth), IRON)
		else:
			p.box(Batch.FORM, Vector3(side * half / 2.0, 0.0, depth / 2.0), Vector3(half, 0.23, depth), paint)
			p.box(Batch.FORM, Vector3(side * half / 2.0, 0.15, depth / 2.0), Vector3(half, 0.12, depth), SNOW)
		for bar in 5:
			p.box(Batch.FINE, Vector3(side * half, 0.56, depth * bar / 5.0), Vector3(0.07, 1.08, 0.055), IRON)
		p.box(Batch.FORM, Vector3(side * half, 1.06, depth / 2.0), Vector3(0.1, 0.11, depth), IRON)
		p.box(Batch.FINE, Vector3(side * (half - 0.23), -0.46, 0.56), Vector3(0.11, 0.13, 1.42), IRON, Basis(Vector3.RIGHT, -0.54))
		p.box(Batch.FORM, Vector3(side * half, 1.16, depth / 2.0), Vector3(0.13, 0.12, depth), SNOW)
	p.box(Batch.FORM, Vector3(0.0, 0.04, depth), Vector3(half * 2.0, 0.19, 0.12), paint)
	p.box(Batch.FORM, Vector3(0.0, 1.04, depth), Vector3(half * 2.0, 0.09, 0.1), IRON)
	p.box(Batch.FORM, Vector3(0.0, 1.13, depth), Vector3(half * 2.0, 0.1, 0.13), SNOW)
	for i in 13:
		p.box(Batch.FINE, Vector3(half * (i / 6.0 - 1.0), 0.54, depth), Vector3(0.055, 1.04, 0.065), IRON)


# An open flight down to the landing below.
static func _stairs(p: Pile, way: float, pitch: float) -> void:
	for step in 16:
		var t := step / 16.0
		p.box(Batch.FINE, Vector3(way * (1.54 - 3.08 * t), -pitch * t, 0.78), Vector3(0.24, 0.085, 1.02), IRON)
	for z: float in [0.29, 1.27]:
		p.box(Batch.FORM, Vector3(0.0, -pitch / 2.0 - 0.08, z), Vector3(Vector2(pitch, 3.08).length(), 0.15, 0.09), IRON,
				Basis(Vector3.BACK, way * atan2(pitch, 3.08)))


# V3's street lamp, its arm out over the kerb.
static func _lamp(p: Pile, w: Spot, site: Dictionary) -> void:
	var wall := p.frame
	var foot := Vector3(_lamp_x(site), 0.0, lamp_out(site))
	foot.y = w.ground(foot.x, foot.z)
	p.frame = wall.translated_local(foot)
	var from := [p.count(Batch.FORM), p.count(Batch.FINE), p.count(Batch.GLASS)]
	p.post(Batch.FORM, 0.0, 0.0, -0.6, 6.0, 0.12, 0.12, IRON)
	p.box(Batch.FORM, Vector3(0.0, 5.85, 0.6), Vector3(0.12, 0.12, 1.3), IRON)
	p.box(Batch.GLASS, LAMP_HEAD, Vector3(0.45, 0.24, 0.65), Color(GOLD, LAMP))
	p.box(Batch.FORM, LAMP_HEAD + Vector3(0.0, 0.17, 0.0), Vector3(0.52, 0.1, 0.72), SNOW)
	p.box(Batch.FINE, Vector3(0.0, 2.7, 0.1), Vector3(0.68, 0.87, 0.06), PLATE)
	p.box(Batch.FINE, Vector3(0.0, 2.8, 0.14), Vector3(0.49, 0.1, 0.03), SNOW)
	p.lamps.append({"base": p.frame.origin, "head": p.frame * LAMP_HEAD, "rows": [
		[Batch.FORM, from[0], p.count(Batch.FORM)], [Batch.FINE, from[1], p.count(Batch.FINE)], [Batch.GLASS, from[2], p.count(Batch.GLASS)]]})
	p.frame = wall


## Puts a dealt roof's pieces on `pile`, inside its free circle: a chimney and a vent on a house, and on the rest paired
## chimneys or a plant room, with its louvres and perhaps an aerial.
static func crown(pile: Pile, roof: Dictionary) -> void:
	if roof.facing == null:  # nothing to line the pieces up with
		return
	var out := Vector3(roof.facing[0], 0.0, roof.facing[1]).normalized()
	var r: float = roof.radius_m
	var lot := _roll(roof.id, "roof")
	pile.frame = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), Vector3(roof.at[0], roof.at[1], roof.at[2]) - pile.origin)
	if roof.home:
		if r < 1.0:
			return
		var x := (0.5 if lot < 0.5 else -0.5) * minf(r, 3.0) * 0.8
		_chimney(pile, x, 0.0, 1.35, 0.66)
		if r > 1.6:
			pile.post(Batch.ROOF, -x, 0.3, -0.1, 0.62, 0.13, 0.13, IRON)
			pile.post(Batch.ROOF, -x, 0.3, 0.62, 0.72, 0.24, 0.24, SNOW)
		if r > 2.4 and lot * 10.0 - floorf(lot * 10.0) < 0.3:
			_aerial(pile, x * 0.2, -0.9, 2.6, 1.0)
		return
	if r < 1.9:
		return
	if lot < 0.34:
		for x: float in [-1.05, 1.05]:
			_chimney(pile, x, 0.0, 2.3, 0.92)
		return
	var k := clampf(r / 2.6, 0.75, 1.6)
	var h := 2.85 if lot < 0.67 else 1.45
	pile.post(Batch.ROOF, 0.0, 0.0, -0.1, h, 3.6 * k, 2.7 * k, ROOFING)
	pile.post(Batch.ROOF, 0.0, 0.0, h, h + 0.21, 3.86 * k, 2.89 * k, SNOW)
	for i in 5:
		pile.box(Batch.ROOF, Vector3(0.0, 0.47 + i * 0.17, 1.39 * k), Vector3(2.69 * k, 0.09, 0.16), IRON)
	if lot < 0.67:
		_aerial(pile, 1.2 * k, 0.0, h + 3.0, 1.6)


static func _chimney(p: Pile, x: float, z: float, tall: float, width: float) -> void:
	p.post(Batch.ROOF, x, z, -0.1, tall, width, width, BRICK)
	p.post(Batch.ROOF, x, z, tall - 0.05, tall + 0.13, width + 0.2, width + 0.2, IRON)
	p.post(Batch.ROOF, x, z, tall + 0.13, tall + 0.28, width + 0.24, width + 0.26, SNOW)


static func _aerial(p: Pile, x: float, z: float, top: float, width: float) -> void:
	p.post(Batch.ROOF, x, z, 0.0, top, 0.09, 0.09, IRON)
	for i in 3:
		p.box(Batch.ROOF, Vector3(x, top - 0.32 - i * 0.36, z), Vector3(width * (0.6 + i * 0.2), 0.06, 0.06), IRON)
