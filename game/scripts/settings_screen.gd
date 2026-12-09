extends PanelContainer
## The settings screen (scripts/settings.gd), opened from the run picker (scripts/run_picker.gd). Every
## change is applied at once and saved; picking a preset sets the rest, and changing any of them
## shows the preset as Custom. Esc (or Start) goes back to the runs.

signal closed

const VOLUME_LABELS := ["Muted", "10 %", "20 %", "30 %", "40 %", "50 %", "60 %", "70 %", "80 %", "90 %", "100 %"]
## Names for the choices in settings.gd OPTIONS, in the same order.
const LABELS := {
	"window_mode": ["Windowed", "Fullscreen", "Exclusive fullscreen"],
	"resolution": ["1280 × 720", "1600 × 900", "1920 × 1080", "2560 × 1440", "3840 × 2160"],
	"vsync": ["On", "Off"],
	"render_scale": ["50 %", "59 %", "67 %", "77 %", "100 %"],
	"upscaler": ["Bilinear", "AMD FSR 1", "AMD FSR 2", "MetalFX spatial", "MetalFX temporal"],
	"msaa": ["Off", "2×", "4×", "8×"],
	"taa": ["Off", "On"],
	"screen_aa": ["Off", "FXAA", "SMAA"],
	"shadows": ["Low", "Medium", "High", "Ultra"],
	"shadow_distance": ["1 km", "1.5 km", "2 km", "3 km", "5 km"],
	"ao": ["Off", "Low", "Medium", "High"],
	"ssil": ["Off", "On"],
	"sky": ["Procedural", "Physical"],
	"volume_master": VOLUME_LABELS,
	"volume_effects": VOLUME_LABELS,
	"volume_wind": VOLUME_LABELS,
}
const ROWS := [
	["window_mode", "Window"], ["resolution", "Resolution (windowed)"], ["vsync", "Vsync"],
	["render_scale", "Render scale"], ["upscaler", "Upscaler"],
	["msaa", "MSAA"], ["taa", "TAA"], ["screen_aa", "Screen-space AA"],
	["shadows", "Shadow quality"], ["shadow_distance", "Shadow distance"],
	["ao", "Ambient occlusion"], ["ssil", "Indirect light (SSIL)"], ["sky", "Sky"],
	["volume_master", "Master volume"], ["volume_effects", "Effects volume"], ["volume_wind", "Wind volume"],
]
const PRESET_LABELS := ["Low", "Medium (as before)", "High", "Ultra", "Custom"]

var settings: Node
var _preset: OptionButton
var _pickers := {}   # setting key -> OptionButton
var _info: Label
var _back: Button


func _ready() -> void:
	name = "SettingsScreen"
	visible = false
	add_to_group("hud_pages")  # the ride HUD's lines go down while it's up, if it's on one (hud.gd's PAGES, task U7)
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(720, 0)
	offset_left = -360
	offset_right = 360
	offset_top = -420
	var box := VBoxContainer.new()
	add_child(box)
	var title := Label.new()
	title.text = "Settings: graphics and sound"
	title.add_theme_font_size_override("font_size", 34)
	box.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	box.add_child(grid)
	_preset = _row(grid, "Preset", PRESET_LABELS)
	_preset.item_selected.connect(_on_preset)
	for r in ROWS:
		var ob := _row(grid, r[1], LABELS[r[0]])
		ob.name = "Pick_%s" % r[0]
		ob.item_selected.connect(_on_pick.bind(r[0]))
		_pickers[r[0]] = ob
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 16)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_info)
	_back = Button.new()
	_back.text = "Back to the runs (Esc)"
	_back.pressed.connect(close)
	box.add_child(_back)
	settings.changed.connect(_refresh)
	_refresh()


func _row(grid: GridContainer, text: String, items: Array) -> OptionButton:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	grid.add_child(l)
	var ob := OptionButton.new()
	ob.add_theme_font_size_override("font_size", 20)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in items:
		ob.add_item(t)
	grid.add_child(ob)
	return ob


func open() -> void:
	_refresh()
	visible = true
	_preset.grab_focus.call_deferred()


func close() -> void:
	visible = false
	closed.emit()


func _refresh() -> void:
	if _preset == null:
		return
	var p: String = settings.matching_preset(settings.values)
	_preset.select(PRESET_LABELS.size() - 1 if p == "custom" else settings.PRESET_NAMES.find(p))
	for key in _pickers:
		_pickers[key].select(settings.option_index(key, settings.values[key]))
	_show_info()


func _show_info() -> void:
	var s: Dictionary = settings.sun
	var sun_line := ""
	if not s.is_empty():
		sun_line = "Sun (NOAA) on %s, %s: %.1f° up, from %.1f° true (%.1f° on the map grid).\n" % [
				s.map.capitalize(), settings.Sun.LABEL, s.elevation, s.azimuth, s.grid_azimuth]
	var fps := Engine.get_frames_per_second()
	_info.text = "%sFrame %.1f ms (%d fps), drawn at %d × %d. Settings are saved as you change them." % [
			sun_line, 1000.0 / maxf(fps, 1.0), fps, _render_size().x, _render_size().y]


## The 3D image's size in pixels: the window's (the HUD's canvas is stretched, so not its size) times
## the render scale.
func _render_size() -> Vector2i:
	var w := get_tree().root
	return Vector2i(Vector2(w.size) * w.scaling_3d_scale)


func _process(_delta: float) -> void:
	if visible and Engine.get_process_frames() % 30 == 0:
		_show_info()


func _on_preset(i: int) -> void:
	if i < settings.PRESET_NAMES.size():
		settings.use_preset(settings.PRESET_NAMES[i])
	else:
		_refresh()  # Custom is what a change makes, not a choice


func _on_pick(i: int, key: String) -> void:
	settings.set_value(key, settings.OPTIONS[key][i])
	var sound := get_node_or_null("/root/Sound")
	if sound and key in settings.SOUND_DEFAULTS:
		sound.preview(key)


## While open, keys go to the screen, not to the run picker under it (1-9 would start a run).
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or (InputMap.has_action("ride_menu") and event.is_action_pressed("ride_menu")):
		close()
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
