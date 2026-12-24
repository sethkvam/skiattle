extends Node3D
## Root script for ski-area maps (Mt. Baker, Stevens Pass, and Crystal Mountain).
##
## Applies the shared vertex-color material to lifts, lodges, and tree multimeshes, configures tree
## draw-distance fading, and assigns the curved-earth backdrop shader to surrounding mountain meshes.
## Then attaches the winter pass (task V16), the render components Seattle wears (`seattle.gd`): on every preset but Low
## the snow's surface (`scripts/snow_surface.gd`) and the streamed winter crowns near the camera
## (`scripts/winter_trees.gd` on `scripts/visual_cells.gd`). `ride_setup.gd` adds the tracks and powder. Low
## keeps the ground and trees as built, and a change of preset switches it live. The light stays the area's own mountain day
## (`CityLight.MAPS`), and Seattle's street kits stay in Seattle.

const SnowSurface = preload("res://scripts/snow_surface.gd")
const CityLight = preload("res://scripts/city_light.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")
const WinterTrees = preload("res://scripts/winter_trees.gd")
const Look = preload("res://scripts/look.gd")
const Lodges = preload("res://scripts/lodges.gd")

## Maximum visibility range in metres for tree multimesh instances before fading out.
const TREE_RANGE := 2600.0
## An area's share of the distances the crowns reach in Seattle (`winter_trees.gd`'s `reach`), 1 where none is given.
## Crystal's woods stand about twice as thick along its runs as Seattle's thickest. At full reach I-5 on High took
## 15.2 ms a frame on an M3 Pro, over the 14 ms aim, and takes 13.7 at this one (README, "The winter pass").
const CROWN_REACH := {"crystal": 0.6}

## What this map changes of `snow_surface.gd`'s `PARAMS`: its trees are drawn out to `TREE_RANGE`, so the paint that stands
## for a wood waits until there, and its steep ground is rock.
var snow_params := {"pr_woods_m": Vector2(2250, 2850), "pr_crags": 1.0}


func _ready() -> void:
	var painted := Look.painted({"snow": 1.0})
	var backdrop := ShaderMaterial.new()
	backdrop.shader = load("res://shaders/backdrop.gdshader")
	var aoi: Array = get_meta("aoi_godot")
	backdrop.set_shader_parameter("aoi", Vector4(aoi[0], aoi[1], aoi[2], aoi[3]))
	backdrop.set_shader_parameter("vscale", 1.0)  # true vertical scale, matching the terrain
	for mi: MeshInstance3D in $Landmarks.find_children("*", "MeshInstance3D", true, false):
		if String(mi.get_path()).contains("backdrop"):
			mi.material_override = backdrop
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 4000.0  # earth curvature drops vertices below the static AABB
		else:
			mi.material_override = painted
			if String(mi.name).begins_with("lodges"):
				var boards := Look.painted({"snow": 1.0, "warm_grain": Look.Grain.SIDING})
				mi.material_override = boards
				Lodges.dress(mi, boards)
			elif mi.name == "lodge_details":
				Lodges.dress_windows(mi, painted)
			elif String(mi.name).begins_with("lift_towers"):
				Lodges.dress_lifts(mi, painted)
	Look.dress_features(self)
	WinterTrees.dress($Trees)
	for mmi: MultiMeshInstance3D in $Trees.get_children():
		mmi.visibility_range_end = TREE_RANGE
		mmi.visibility_range_end_margin = 300.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# The pass goes on as the map loads, so the first frame has it. `Settings.apply_map()` attaches and detaches the
	# surface as the preset changes, and the cells follow the preset by themselves.
	var settings := get_node_or_null("/root/Settings")
	if settings and settings.wants_snow_surface(settings.values):
		SnowSurface.attach(self)
	CityLight.attach(self)  # before the ride is set up, whose powder takes its colour from it
	WinterTrees.attach(VisualCells.attach(self), $Trees, $TreeCollision.origin_xz, CROWN_REACH.get(get_meta("map_key", ""), 1.0))
