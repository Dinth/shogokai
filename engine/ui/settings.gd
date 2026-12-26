class_name Settings
extends RefCounted
## The player's own choices, kept in a file between games.

static var place := "user://settings.cfg" ## tests use their own file
const QUALITY: PackedStringArray = ["Low", "Medium", "High"]
## Every choice with what it starts as.
const FIRST := {
	"sound": 100.0, "effects": 100.0, "music": 70.0, ## loudness in percent
	"mouse": 100.0, "invert": false, "view": 90.0, ## degrees across a 4:3 screen
	"fullscreen": false, "vsync": true, "quality": 2, "bright": 100.0,
	"bugfixes": true, ## faults of the original game put right, see Repairs
}
const BUSES := {"sound": "Master", "effects": "Effects", "music": "Music"}
## What can be put on other keys, in the order the menu lists it.
const ACTIONS := {
	"move_forward": "Forward", "move_back": "Back", "move_left": "Left", "move_right": "Right",
	"jump": "Jump, swim up", "crouch": "Crouch, dive", "walk": "Walk slowly", "objectives": "Read objectives",
	"fire": "Fire", "zoom": "Zoom",
}

static var values: Dictionary = FIRST.duplicate()
static var keys := {} ## action to InputEvent, only for those the player changed
static var _air: Environment

## Settings and progress from before the project was called ShogoKai.
static func _bring_along() -> void:
	var old := OS.get_data_dir().path_join("godot/app_userdata/Meridian")
	for one in ["settings.cfg", "progress.cfg"]:
		if not FileAccess.file_exists("user://" + one) and FileAccess.file_exists(old.path_join(one)):
			DirAccess.copy_absolute(old.path_join(one), ProjectSettings.globalize_path("user://" + one))

static func open() -> void:
	_bring_along()
	values = FIRST.duplicate()
	keys = {}
	var file := ConfigFile.new()
	if file.load(place) == OK:
		for id: String in FIRST:
			var value: Variant = file.get_value("settings", id, FIRST[id])
			if typeof(value) == typeof(FIRST[id]):
				values[id] = value
		values.quality = clampi(values.quality, 0, QUALITY.size() - 1)
		for action: String in ACTIONS:
			var code: Variant = file.get_value("keys", action, 0)
			if code is int and code != 0:
				keys[action] = _event(code)
	for action: String in ACTIONS:
		_bind(action)
	for id: String in BUSES:
		if AudioServer.get_bus_index(BUSES[id]) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, BUSES[id])
		_loudness(id)

static func save() -> void:
	var file := ConfigFile.new()
	for id: String in values:
		file.set_value("settings", id, values[id])
	for action: String in keys:
		file.set_value("keys", action, _code(keys[action]))
	file.save(place)

## Changes one choice. It counts at once.
static func put(id: String, value: Variant) -> void:
	values[id] = value
	if BUSES.has(id):
		_loudness(id)
	elif id in ["fullscreen", "vsync"]:
		show_window()
	elif _air:
		show_picture(_air)

static func _loudness(id: String) -> void:
	var bus := AudioServer.get_bus_index(BUSES[id])
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(values[id] / 100.0, 0.0001)))
	AudioServer.set_bus_mute(bus, values[id] <= 0.0)

## How far the view turns for each step of the mouse, sideways and up.
static func turn() -> Vector2:
	var by: float = Player.LOOK * values.mouse / 100.0
	return Vector2(by, -by if values.invert else by)

## Height of the view in degrees. The slider counts as the original did: across a 4:3 screen.
static func view() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(values.view) * 0.5) * 0.75))

# Keys

## Keys are kept as positive numbers and mouse buttons as negative ones.
static func _event(code: int) -> InputEvent:
	if code < 0:
		var button := InputEventMouseButton.new()
		button.button_index = -code as MouseButton
		return button
	var key := InputEventKey.new()
	key.physical_keycode = code as Key
	return key

static func _code(event: InputEvent) -> int:
	return -event.button_index if event is InputEventMouseButton else event.physical_keycode

static func _bind(action: String) -> void:
	if not InputMap.has_action(action):
		return
	InputMap.action_erase_events(action)
	if keys.has(action):
		InputMap.action_add_event(action, keys[action])
	else:
		for code: int in Player.first_keys(action):
			InputMap.action_add_event(action, _event(code))

## Puts an action on a key or button and takes that key away from any other action.
## Returns false for what the game itself needs.
static func rebind(action: String, event: InputEvent) -> bool:
	var wanted := 0
	if event is InputEventKey:
		wanted = event.physical_keycode
		if wanted in [0, KEY_ESCAPE, KEY_ENTER] or wanted >= KEY_0 and wanted <= KEY_9:
			return false
	elif event is InputEventMouseButton:
		wanted = -event.button_index
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return false
	else:
		return false
	for other: String in ACTIONS:
		if other == action:
			continue
		for had in InputMap.action_get_events(other):
			if _code(had) == wanted:
				InputMap.action_erase_event(other, had)
				if InputMap.action_get_events(other).is_empty(): # swap, so nothing is left without a key
					keys[other] = InputMap.action_get_events(action)[0]
					InputMap.action_add_event(other, keys[other])
				else:
					keys[other] = InputMap.action_get_events(other)[0]
	keys[action] = _event(wanted)
	_bind(action)
	return true

static func reset_keys() -> void:
	keys = {}
	for action: String in ACTIONS:
		_bind(action)

static func key_name(action: String) -> String:
	var names: PackedStringArray = []
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			names.append({1: "Left mouse", 2: "Right mouse", 3: "Middle mouse"}.get(event.button_index, "Mouse %d" % event.button_index))
		else:
			var label := DisplayServer.keyboard_get_label_from_physical(event.physical_keycode) if DisplayServer.get_name() != "headless" else event.physical_keycode as Key
			names.append(OS.get_keycode_string(label if label != 0 else event.physical_keycode))
	return " or ".join(names)

# Picture

static func show_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var now := DisplayServer.window_get_mode()
	var full := now in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if values.fullscreen != full: # leave the window alone when nothing changes
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)

## High is the full picture. Medium leaves out the costly light bounces, Low also
## the haze, mirror images and corner shadows, and draws fewer dots.
static func show_picture(air: Environment) -> void:
	_air = air
	var level: int = values.quality
	air.sdfgi_enabled = level >= 2
	air.ssil_enabled = level >= 2
	air.ssr_enabled = level >= 1
	air.ssao_enabled = level >= 1
	air.volumetric_fog_enabled = level >= 1
	air.adjustment_enabled = values.bright != 100.0
	air.adjustment_brightness = values.bright / 100.0
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][level], true)
	var soft: int = [RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][level]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][level])
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.scaling_3d_scale = [0.75, 1.0, 1.0][level]
		tree.root.positional_shadow_atlas_size = [2048, 4096, 8192][level]
